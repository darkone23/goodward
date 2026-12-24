{-# LANGUAGE DataKinds #-}
{-# LANGUAGE TypeOperators #-}

-- | Routes, the session, and the rule that one evaluation runs at a time.
module Web.Server (
    App (..),
    Session (..),
    mkApp,
    application,
    guarded,
    evalLocked,
    evalScript,
    evalPreview,
    Outcome (..),
) where

import Array.Error
import Array.Lang
import Array.Puzzles
import Array.Script (statements)
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Control.Concurrent (forkIO, killThread, threadDelay)
import Control.Concurrent.MVar
import Control.Exception (AsyncException (..), Exception (fromException), SomeException, bracket, displayException, evaluate, throwIO, try)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock (NominalDiffTime, addUTCTime, diffUTCTime, getCurrentTime)
import Data.Version (showVersion)
import Lucid (Html, renderBS)
import Network.HTTP.Media ((//), (/:))
import Network.HTTP.Types (methodPost, status403)
import Network.Wai (Middleware, mapResponseHeaders, modifyResponse, requestHeaders, requestMethod, responseLBS)
import Paths_goodward (version)
import Servant
import System.Timeout (timeout)
import Web.Assets (appCss, appJs, themeCss)
import Web.FormUrlEncoded (Form, lookupMaybe)
import Web.Pages
import Web.Render

data Session = Session
    { sEnv :: Env
    , sHistory :: [Text]
    -- ^ newest first, at most 50
    }

data App = App
    { appStore :: StoreApi
    , appHandle :: StoreHandle
    , appSession :: MVar Session
    , appTimeout :: NominalDiffTime
    }

-- | A fresh session over a store, with the 10-second limit.
mkApp :: StoreHandle -> IO App
mkApp h = do
    session <- newMVar (Session baseEnv [])
    pure (App (duckStore h) h session 10)

{- | Evaluate text in the session. The session is held for the whole
evaluation, so requests run one at a time; it changes only on success.
Returns the result and the milliseconds taken.
-}

{- | Run something under the time limit. The evaluator checks its deadline
between primitives; this stops one long primitive too, and a watchdog
interrupts a statement still running inside DuckDB.
-}
limited :: App -> IO a -> IO (Maybe a)
limited app = limitedFor app (appTimeout app)

{- | The same, under a clock of one's own: a live preview runs on a shorter
one than a run, so typing is never held up for long.
-}
limitedFor :: App -> NominalDiffTime -> IO a -> IO (Maybe a)
limitedFor app secs act =
    bracket
        (forkIO (threadDelay micros >> interruptStore (appHandle app)))
        killThread
        (\_ -> timeout micros act)
  where
    micros = ceiling (realToFrac secs * 1000000 :: Double) :: Int

{- | Run an action and report an unexpected exception instead of raising it.
A thread being stopped — Ctrl-C at the prompt, warp closing a request
thread — is rethrown, so the caller's own interrupt handling keeps
working; anything else (a stack overflow from runaway recursion, say)
comes back as a value.
-}
guarded :: IO a -> IO (Either SomeException a)
guarded act = try act >>= either rethrow (pure . Right)
  where
    rethrow e
        | stops e = throwIO e
        | otherwise = pure (Left e)
    stops e = maybe False stopping (fromException e)
    stopping ae = ae == ThreadKilled || ae == UserInterrupt

-- | How long the console may take to answer while it is being typed.
previewSeconds :: NominalDiffTime
previewSeconds = 2

saySeconds :: NominalDiffTime -> Text
saySeconds s = T.pack (show (round (realToFrac s :: Double) :: Int)) <> " seconds"

-- | What running the console's input came to.
data Outcome = Outcome
    { oResult :: Either (Text, EvalError) Value
    -- ^ the last statement's value, or the statement that failed and why
    , oSteps :: [(Text, Value)]
    -- ^ the steps of the last statement
    , oMillis :: Double
    }

evalLocked :: App -> Text -> IO (Either EvalError Value, Double)
evalLocked app src = (\o -> (either (Left . snd) Right (oResult o), oMillis o)) <$> evalScript app src

{- | Run the input as a script: one statement a line, in order, in the
session. The session is held throughout, so requests run one at a time. It
is all or nothing: if any statement fails, the session stays as it was.
-}
evalScript :: App -> Text -> IO Outcome
evalScript = evalRun True

{- | The console answering as it types: the same script, on a shorter clock,
against a session it never changes and a history it never joins.
-}
evalPreview :: App -> Text -> IO Outcome
evalPreview = evalRun False

{- | Run the input as a script: one statement a line, in order. When
committing, the session is held throughout, so requests run one at a time;
it changes only on success, and the source joins the history. A preview
leaves both exactly as they were.
-}
evalRun :: Bool -> App -> Text -> IO Outcome
evalRun commit app src = modifyMVar (appSession app) $ \session -> do
    t0 <- getCurrentTime
    let secs = if commit then appTimeout app else previewSeconds
        deadline = Deadline (addUTCTime secs t0)
        tooSlow = Left ("", err LimitErr ("took longer than " <> saySeconds secs))
        go env [] = pure (Left ("", err ParseErr "nothing to run"), env)
        go env [(_, stmt)] =
            runTextSteps (appStore app) deadline env stmt >>= \case
                Left e -> pure (Left (stmt, e), env)
                Right (v, env', steps) -> forced v >> pure (Right (v, steps), env')
        go env ((_, stmt) : rest) =
            runText (appStore app) deadline env stmt >>= \case
                Left e -> pure (Left (stmt, e), env)
                Right (_, env') -> go env' rest
    -- An unexpected exception — a stack overflow from runaway recursion,
    -- say — is reported as a statement failure; the session stays as it was.
    outcome <- guarded (limitedFor app secs (go (sEnv session) (statements src)))
    let r = case outcome of
            Right mr -> fromMaybe (tooSlow, sEnv session) mr
            Left e -> (Left ("", err SysErr (T.pack (displayException e))), sEnv session)
    t1 <- getCurrentTime
    let ms = realToFrac (diffUTCTime t1 t0) * 1000
        history = take 50 (src : filter (/= src) (sHistory session))
        late = diffUTCTime t1 t0 > secs
        failed stmt e = (if commit then session{sHistory = history} else session, Outcome (Left (stmt, e)) [] ms)
    pure $ case r of
        (Left (stmt, e), _)
            | late && errKind e == StoreErr -> failed stmt (err LimitErr ("took longer than " <> saySeconds secs))
            | otherwise -> failed stmt e
        (Right (v, steps), env)
            | commit -> (Session env history, Outcome (Right v) steps ms)
            | otherwise -> (session, Outcome (Right v) steps ms)
  where
    -- finish the work here, inside the time limit, not later while rendering
    forced v = evaluate (T.length (renderValue (summary v)))
    summary v = case v of
        VTable t -> VInt (fromIntegral (tableRows t))
        _ | countValue v > 1000 -> VInt (fromIntegral (countValue v))
        _ -> v

-- Content types -------------------------------------------------------------

data HTML

instance Accept HTML where
    contentType _ = "text" // "html" /: ("charset", "utf-8")

instance MimeRender HTML (Html ()) where
    mimeRender _ = renderBS

data CSS

instance Accept CSS where
    contentType _ = "text" // "css" /: ("charset", "utf-8")

instance MimeRender CSS ByteString where
    mimeRender _ = BL.fromStrict

data JS

instance Accept JS where
    contentType _ = "text" // "javascript" /: ("charset", "utf-8")

instance MimeRender JS ByteString where
    mimeRender _ = BL.fromStrict

-- Routes --------------------------------------------------------------------

type View = Header "HX-Request" Text :> Get '[HTML] (Html ())

type API =
    Get '[HTML] (Html ())
        :<|> "console" :> QueryParam "expr" Text :> View
        :<|> "eval" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "preview" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "start" :> View
        :<|> "books" :> View
        :<|> "tables" :> View
        :<|> "learn" :> View
        :<|> "learn" :> Capture "id" Int :> View
        :<|> "learn" :> Capture "id" Int :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "learn" :> Capture "id" Int :> "hint" :> Post '[HTML] (Html ())
        :<|> "assets" :> "theme.css" :> Get '[CSS] ByteString
        :<|> "assets" :> "app.css" :> Get '[CSS] ByteString
        :<|> "assets" :> "app.js" :> Get '[JS] ByteString

-- | A whole page on a direct visit; only the view when htmx asks.
viewOr :: Text -> Maybe Text -> Html () -> Html ()
viewOr path fromHtmx view
    | isJust fromHtmx = view
    | otherwise = page (T.pack (showVersion version)) path view

server :: App -> Server API
server app = home :<|> console :<|> evalRoute :<|> previewRoute :<|> start :<|> books :<|> tables :<|> learn :<|> puzzlePage :<|> check :<|> hint :<|> pure themeCss :<|> pure appCss :<|> pure appJs
  where
    home = throwError err302{errHeaders = [("Location", "/console")]}
    console prefill fromHtmx = do
        session <- liftIO (readMVar (appSession app))
        pure (viewOr "/console" fromHtmx (consoleView (fromMaybe "" prefill) (sHistory session)))
    start fromHtmx = pure (viewOr "/start" fromHtmx quickStartView)
    books fromHtmx = pure (viewOr "/books" fromHtmx booksView)
    evalRoute form = do
        let src = either (const "") (fromMaybe "") (lookupMaybe "expr" form)
        if T.null (T.strip src)
            then pure mempty
            else do
                o <- liftIO (evalScript app src)
                session <- liftIO (readMVar (appSession app))
                let shown = case oResult o of
                        Left (stmt, e) -> renderErrorCard stmt e
                        Right v -> renderResult v (oMillis o) (oSteps o)
                    scrubs = case oResult o of
                        Left (_, e) | errKind e == ParseErr -> mempty
                        _ -> scrubRow src
                pure (shown <> scrubs <> historyPanel True (sHistory session))

    -- the console answering as it types: half-typed lines say nothing, and
    -- nothing here is kept
    previewRoute form = do
        let src = either (const "") (fromMaybe "") (lookupMaybe "expr" form)
        if T.null (T.strip src)
            then pure mempty
            else do
                o <- liftIO (evalPreview app src)
                pure $ case oResult o of
                    Left (_, e)
                        | errKind e == ParseErr -> mempty
                        | otherwise -> renderPreviewCard src e
                    Right v -> previewNote <> renderResult v (oMillis o) (oSteps o) <> scrubRow src

    -- the store has one connection, so every use of it holds the session
    locked :: IO a -> Handler a
    locked act = liftIO (withMVar (appSession app) (const act))
    store = appStore app
    tables fromHtmx = do
        cards <- locked $ do
            names <- storeTables store
            mapM (\n -> TableCard n <$> storeCount store n [] <*> (fromMaybe [] <$> storeSchema store n)) names
        pure (viewOr "/tables" fromHtmx (tablesView cards))
    learn fromHtmx = do
        (progress, stored) <- locked ((,) <$> loadProgress (appHandle app) <*> storeTables store)
        pure (viewOr "/learn" fromHtmx (learnView progress stored))
    toLearn :: Handler a
    toLearn = throwError err303{errHeaders = [("Location", "/learn")]}
    -- a puzzle that exists, is open, and whose tables are present
    playable :: Int -> Handler (Puzzle, Progress)
    playable i = case findPuzzle i of
        Nothing -> throwError err404
        Just p -> do
            (progress, stored) <- locked ((,) <$> loadProgress (appHandle app) <*> storeTables store)
            if isOpen progress p && all (`elem` stored) (chapterNeeds (pzChapter p))
                then pure (p, fromMaybe (Progress 0 False) (M.lookup i progress))
                else toLearn
    puzzlePage i fromHtmx = do
        (p, progress) <- playable i
        target <- locked (fromMaybe tooSlow <$> limited app (targetOf store p))
        pure (viewOr "/learn" fromHtmx (puzzleView p progress target))
    check i form = do
        (p, _) <- playable i
        let src = either (const "") (fromMaybe "") (lookupMaybe "expr" form)
        if T.null (T.strip src)
            then pure mempty
            else do
                (result, progress) <- locked $ do
                    result <- fromMaybe (Failed (err LimitErr "took longer than 10 seconds")) <$> limited app (checkAnswer store p src)
                    recordTry (appHandle app) i (case result of Solved _ -> True; _ -> False)
                    progress <- loadProgress (appHandle app)
                    pure (result, fromMaybe (Progress 0 False) (M.lookup i progress))
                pure (checkCard p progress src result)
    tooSlow = Left (err LimitErr "took longer than 10 seconds")
    hint i = maybe (throwError err404) (pure . hintCard) (findPuzzle i)

-- | The lite design system's security headers, on every response.
securityHeaders :: Middleware
securityHeaders = modifyResponse (mapResponseHeaders (<> extra))
  where
    extra =
        [ ("Content-Security-Policy", csp)
        , ("X-Content-Type-Options", "nosniff")
        , ("Referrer-Policy", "no-referrer")
        , ("X-Frame-Options", "DENY")
        , ("Cache-Control", "no-store")
        ]
    csp =
        "default-src 'none'; script-src 'self' cdn.jsdelivr.net 'unsafe-inline' 'unsafe-eval'; \
        \style-src 'self' cdn.html-first.com 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; \
        \frame-ancestors 'none'; base-uri 'self'; form-action 'self'"

application :: App -> Application
application app = securityHeaders (ownPageOnly (serve (Proxy :: Proxy API) (server app)))

{- | Answer only this machine's own page.

Listening on the loopback address does not stop another site, open in
the same browser, from sending a form here. So: a request must be
addressed to this machine by name, and anything that changes state must
carry the header htmx adds, which another site cannot send without
permission this server never gives.
-}
ownPageOnly :: Middleware
ownPageOnly inner req reply
    | not hostIsLocal = refuse "this console answers only as 127.0.0.1 or localhost"
    | requestMethod req == methodPost && lookup "HX-Request" headers /= Just "true" = refuse "this request did not come from the console page"
    | otherwise = inner req' reply
  where
    headers = requestHeaders req
    hostIsLocal = case lookup "Host" headers of
        Nothing -> True -- not a browser; browsers always say which host they mean
        Just h -> BC.takeWhile (/= ':') h `elem` ["127.0.0.1", "localhost"] || "[::1]" `BC.isPrefixOf` h
    refuse msg = reply (responseLBS status403 [("Content-Type", "text/plain; charset=utf-8")] msg)
    -- when the browser restores a page from history it needs the whole page
    req'
        | isJust (lookup "HX-History-Restore-Request" headers) = req{requestHeaders = filter ((/= "HX-Request") . fst) headers}
        | otherwise = req
