{-# LANGUAGE DataKinds #-}
{-# LANGUAGE TypeOperators #-}

-- | Routes, the session, and the rule that one evaluation runs at a time.
module Web.Server (
    App (..),
    Session (..),
    mkApp,
    application,
    guarded,
    usableToken,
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
import Control.Monad (forM, join)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAsciiLower, isAsciiUpper, isControl, isDigit)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isJust, listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Time.Clock (NominalDiffTime, addUTCTime, diffUTCTime, getCurrentTime)
import Data.Version (showVersion)
import Lucid (Html, div_, renderBS)
import Network.HTTP.Media ((//), (/:))
import Network.HTTP.Types (methodPost, status303, status401, status403, status413)
import Network.Wai (Middleware, mapResponseHeaders, modifyResponse, queryString, rawPathInfo, requestHeaders, requestMethod, responseLBS)
import Paths_goodward (version)
import Servant
import System.Timeout (timeout)
import Text.Read (readMaybe)
import Web.Assets (appCss, appJs, themeCss)
import Web.Explore
import Web.FormUrlEncoded (Form, lookupMaybe)
import Web.Guide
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

{- | Run a whole script — one statement a line — in a fresh session built
on the prelude, and give the last statement's value, its steps, and the
time it took. Nothing is kept: the console's session is untouched, which is
what a Guide frame, a worksheet cell and an experiment knob all need. The
caller holds the session lock while the store is read.
-}
freshRun :: App -> Text -> IO (Either EvalError (Value, Double, [(Text, Value)]))
freshRun app src = case reverse (map snd (statements src)) of
    [] -> pure (Left (err ParseErr "nothing to run"))
    (last_ : rest) -> do
        t0 <- getCurrentTime
        let secs = appTimeout app
            deadline = Deadline (addUTCTime secs t0)
            slow = Left (err LimitErr ("took longer than " <> saySeconds secs))
            go env [] = pure (Right env)
            go env (s : ss) =
                runText (appStore app) deadline env s >>= \case
                    Left e -> pure (Left e)
                    Right (_, env') -> go env' ss
            act = do
                setupR <- go baseEnv (reverse rest)
                case setupR of
                    Left e -> pure (Left e)
                    Right env ->
                        runTextSteps (appStore app) deadline env last_ >>= \case
                            Left e -> pure (Left e)
                            Right (v, _, steps) -> do
                                let summary = case v of
                                        VTable t -> VInt (fromIntegral (tableRows t))
                                        _ | countValue v > 1000 -> VInt (fromIntegral (countValue v))
                                        _ -> v
                                -- finish the work inside the time limit, not later while rendering
                                _ <- evaluate (T.length (renderValue summary))
                                t1 <- getCurrentTime
                                pure (Right (v, realToFrac (diffUTCTime t1 t0) * 1000, steps))
        outcome <- guarded (limitedFor app secs act)
        pure $ case outcome of
            Right (Just r) -> r
            Right Nothing -> slow
            Left e -> Left (err SysErr (T.pack (displayException e)))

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
        :<|> "explore" :> View
        :<|> "explore" :> "run" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> View
        :<|> "guide" :> "preview" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> Capture "lesson" Int :> Capture "frame" Int :> View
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
server app = home :<|> console :<|> evalRoute :<|> previewRoute :<|> start :<|> explore :<|> exploreRun :<|> guide :<|> guidePreview :<|> guideCheck :<|> guideFrame :<|> books :<|> tables :<|> learn :<|> puzzlePage :<|> check :<|> hint :<|> pure themeCss :<|> pure appCss :<|> pure appJs
  where
    home = throwError err302{errHeaders = [("Location", "/console")]}
    console prefill fromHtmx = do
        session <- liftIO (readMVar (appSession app))
        pure (viewOr "/console" fromHtmx (consoleView (fromMaybe "" prefill) (sHistory session)))
    start fromHtmx = pure (viewOr "/start" fromHtmx quickStartView)
    -- the microworld page: the experiments are run at their defaults before
    -- the page is sent, so a card shows its picture at once. The store is
    -- read under the session lock, like every use of it.
    explore fromHtmx = do
        cards <- locked (forM experiments $ \x -> (,) x <$> freshRun app (fillKnobs x))
        pure (viewOr "/explore" fromHtmx (exploreView cards))
    -- one worksheet cell or one knob move: run in a fresh session, keep
    -- nothing, answer only the asking cell. The scope is a word the client
    -- made up for its own element ids, and only a plain word is believed.
    exploreRun form = do
        let field k = either (const "") (fromMaybe "") (lookupMaybe k form) :: Text
            src = field "expr"
            scope = T.take 32 (T.filter (\c -> isAsciiLower c || isAsciiUpper c || isDigit c || c == '-' || c == '_') (field "scope"))
        if T.null (T.strip src)
            then pure mempty
            else do
                r <- locked (freshRun app src)
                pure $ case r of
                    Left e -> renderErrorCard src e
                    Right (v, ms, steps) -> renderResultScoped scope v ms steps
    guide fromHtmx = case firstFrame of
        Just (l, f) -> pure (viewOr "/guide" fromHtmx (guideView l f))
        Nothing -> throwError err404
    guideFrame ln fn fromHtmx = case findFrame ln fn of
        Just (l, f) -> pure (viewOr "/guide" fromHtmx (guideView l f))
        Nothing -> throwError err404
    guideFields :: Form -> Handler (Maybe (Int, Int), Text)
    guideFields form = do
        let field k = either (const "") (fromMaybe "") (lookupMaybe k form) :: Text
        pure ((,) <$> (readMaybe (T.unpack (field "lesson")) :: Maybe Int) <*> (readMaybe (T.unpack (field "frame")) :: Maybe Int), field "expr")
    guidePreview form = do
        (whereFrame, src) <- guideFields form
        case whereFrame of
            Just (ln, fn) -> case findFrame ln fn of
                Nothing -> throwError err404
                Just (_, f) ->
                    if T.null (T.strip src)
                        then pure mempty
                        else do
                            outcome <- locked (runInFresh store (frSetup f) src)
                            pure $ case outcome of
                                Left e | errKind e == ParseErr -> mempty
                                Left e -> renderPreviewCard src e
                                Right (v, ms, steps) -> div_ [attr "data-guide-verdict" "preview"] (previewNote <> renderResult v ms steps)
            Nothing -> throwError err404
    -- a frame is evaluated in a fresh session: its Given lines, then the
    -- expression the learner wrote. Nothing here changes the console session.
    runInFresh :: StoreApi -> [Text] -> Text -> IO (Either EvalError (Value, Double, [(Text, Value)]))
    runInFresh _st setup expr = freshRun app (T.intercalate "\n" (setup <> [expr]))
    guideCheck form = do
        (whereFrame, src) <- guideFields form
        case whereFrame of
            Just (ln, fn) -> case findFrame ln fn of
                Nothing -> throwError err404
                Just (_, f) ->
                    if T.null (T.strip src)
                        then pure mempty
                        else do
                            (outcome, target) <- locked $ do
                                o <- runInFresh store (frSetup f) src
                                case (frExpected f, o) of
                                    (Just want, Right _) ->
                                        runInFresh store (frSetup f) want >>= \case
                                            Right (v, _, _) -> pure (o, Just v)
                                            Left _ -> pure (o, Nothing)
                                    _ -> pure (o, Nothing)
                            pure (guideResult src f (nextFrame ln fn) outcome target)
            Nothing -> throwError err404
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

{- | A token worth having: not empty (an empty gate is a gate anyone
walks through), and made only of characters a cookie value can carry.
-}
usableToken :: Text -> Bool
usableToken t = not (T.null t) && T.all ok t
  where
    ok c = c `notElem` (";,\"' \t\\" :: String) && not (isControl c)

{- | When a token is set, every request carries it: the cookie the console
page keeps after one visit, or the Authorization header, for curl. A
matching @?token=@ sets the cookie and moves along; anything else is
refused. The comparison is not constant-time — a personal tailnet's
secret, not a bank's.
-}
tokenAuth :: Maybe Text -> Middleware
tokenAuth Nothing inner req reply = inner req reply
tokenAuth (Just want) inner req reply
    | queryToken == Just encoded = reply (responseLBS status303 [("Location", rawPathInfo req), ("Set-Cookie", cookie)] "")
    | cookieToken == Just encoded || bearerToken == Just want = inner req reply
    | otherwise =
        reply
            ( responseLBS
                status401
                [("Content-Type", "text/plain; charset=utf-8")]
                "this console needs a token: visit it once as /?token=YOURTOKEN, or send Authorization: Bearer YOURTOKEN"
            )
  where
    headers = requestHeaders req
    encoded = TE.encodeUtf8 want
    queryToken = join (lookup "token" (queryString req))
    bearerToken = case lookup "Authorization" headers of
        Nothing -> Nothing
        Just raw -> case TE.decodeUtf8' raw of
            Left _ -> Nothing
            Right h ->
                let (scheme, rest) = T.break (== ' ') h
                 in if T.toLower scheme == "bearer" then Just (T.strip rest) else Nothing
    cookieToken = case lookup "Cookie" headers of
        Nothing -> Nothing
        Just c -> listToMaybe [v | pair <- BC.split ';' c, let (k, rest) = BC.break (== '=') pair, BC.strip k == "goodward_token", let v = BC.drop 1 rest]
    cookie = "goodward_token=" <> encoded <> "; Path=/; HttpOnly; SameSite=Strict"

{- | Refuse a body that declares itself bigger than a mebibyte before the
console reads it: the console's forms are a few hundred bytes. A body that
arrives without a Content-Length (a chunked one) is not capped here; the
evaluator's own limits still apply.
-}
bodyCap :: Middleware
bodyCap inner req reply = case lookup "Content-Length" (requestHeaders req) >>= BC.readInteger of
    Just (n, rest) | BC.null rest && n > maxBody -> reply (responseLBS status413 [("Content-Type", "text/plain; charset=utf-8")] "this request is too large")
    _ -> inner req reply
  where
    maxBody = 1048576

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

application :: Maybe Text -> App -> Application
application mtoken app = securityHeaders (tokenAuth mtoken (bodyCap (ownPageOnly (serve (Proxy :: Proxy API) (server app)))))

{- | Answer only this machine's own page.

Listening on one address does not stop another site, open in
the same browser, from sending a form here. So: a request must be
addressed to this machine by name — its loopback names, its Tailscale
address or name — and anything that changes state must carry the header
htmx adds, which another site cannot send without permission this server
never gives.
-}
ownPageOnly :: Middleware
ownPageOnly inner req reply
    | not hostAllowed = refuse "this console answers only to this machine's own names"
    | requestMethod req == methodPost && lookup "HX-Request" headers /= Just "true" = refuse "this request did not come from the console page"
    | otherwise = inner req' reply
  where
    headers = requestHeaders req
    hostAllowed = case lookup "Host" headers of
        Nothing -> True -- not a browser; browsers always say which host they mean
        Just h -> hostAllowedName (hostName h)
    refuse msg = reply (responseLBS status403 [("Content-Type", "text/plain; charset=utf-8")] msg)
    -- when the browser restores a page from history it needs the whole page
    req'
        | isJust (lookup "HX-History-Restore-Request" headers) = req{requestHeaders = filter ((/= "HX-Request") . fst) headers}
        | otherwise = req

{- | The host of a Host header, without its port: the text between the
brackets of a literal, or everything before the first colon.
-}
hostName :: ByteString -> ByteString
hostName h
    | Just r <- BC.stripPrefix "[" h = BC.takeWhile (/= ']') r
    | otherwise = BC.takeWhile (/= ':') h

{- | The names this console answers as: the loopback names, an address in
Tailscale's own ranges (100.64.0.0/10, and its IPv6 fd7a:115c:a1e0::/48),
and the machine's name under ts.net. Those can only mean this machine's
own network, so a request addressed to one of them is no stranger's.
-}
hostAllowedName :: ByteString -> Bool
hostAllowedName h
    | h `elem` ["127.0.0.1", "localhost", "::1"] = True
    | Just bare <- BC.stripSuffix "." h = hostAllowedName bare
    | ".ts.net" `BC.isSuffixOf` h = True
    | isTailscaleIp4 h = True
    | isTailscaleIp6 h = True
    | otherwise = False

-- | Four numbers separated by dots, the first 100 and the second 64 to 127.
isTailscaleIp4 :: ByteString -> Bool
isTailscaleIp4 h = case BC.split '.' h of
    [a, b, c, d] -> case mapM BC.readInt [a, b, c, d] of
        Just [(o1, ""), (o2, ""), (o3, ""), (o4, "")] ->
            o1 == 100 && 64 <= o2 && o2 <= 127 && inByte o3 && inByte o4
        _ -> False
    _ -> False
  where
    inByte n = 0 <= n && n <= 255

-- | The ULA prefix Tailscale assigns, then a colon or the end of the text.
isTailscaleIp6 :: ByteString -> Bool
isTailscaleIp6 h = case TE.decodeUtf8' h of
    Right t ->
        let lower = T.toLower t
            prefix = "fd7a:115c:a1e0"
         in lower == prefix || T.isPrefixOf (prefix <> ":") lower
    Left _ -> False -- not text a browser would send as a host name
