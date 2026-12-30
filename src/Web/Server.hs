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
import Array.Practice
import Array.Puzzles
import Array.Script (statements)
import Array.Store.Api
import Array.Store.DuckDB
import Array.Syntax (Step)
import Array.Value
import Control.Concurrent (forkIO, killThread, threadDelay)
import Control.Concurrent.MVar
import Control.Exception (AsyncException (..), Exception (fromException), SomeException, bracket, displayException, evaluate, throwIO, try)
import Control.Monad (forM_, join)
import Control.Monad.IO.Class (liftIO)
import Data.Aeson qualified as A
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
import Web.Assets (alpine, appCss, appJs, assetBytes, echarts, htmx, litewind, mathjax, themeCss)
import Web.Companion
import Web.Explore
import Web.FormUrlEncoded (Form, lookupMaybe)
import Web.Guide
import Web.Pages
import Web.Primer (primerView)
import Web.Print (printCompanionView, printGuideView, printReferenceView)
import Web.Recursion (recursionView)
import Web.Render
import Web.Teach (teachView)
import Web.Textbook (textbookView)

data Session = Session
    { sEnv :: Env
    , sHistory :: [Text]
    -- ^ newest first, at most 50
    , sSheets :: [(Text, Env)]
    {- ^ each visit's worksheet session — one shared session per sheet, the
    way the script it saves is one session — newest first, at most
    'maxSheets' kept. They live in this record so the one MVar stays the
    one lock: the store has one connection, and every evaluation holds
    it whole.
    -}
    , sSheet :: Text
    -- ^ this session's stable worksheet identity; a reload resumes its cells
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
    sheet <- mintSheetId
    session <- newMVar (Session baseEnv [] [] sheet)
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
    , oSteps :: [Step]
    -- ^ the steps of the last statement
    , oNotes :: [Text]
    -- ^ the quiet teaching notes the last statement left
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
    -- An unexpected exception — a stack overflow from runaway recursion,
    -- say — is reported as a statement failure; the session stays as it was.
    outcome <- guarded (limitedFor app secs (runStatements (appStore app) deadline (sEnv session) (statements src)))
    let (r, env) = case outcome of
            Right mr -> fromMaybe (tooSlow, sEnv session) mr
            Left e -> (Left ("", err SysErr (T.pack (displayException e))), sEnv session)
    t1 <- getCurrentTime
    let ms = realToFrac (diffUTCTime t1 t0) * 1000
        history = take 50 (src : filter (/= src) (sHistory session))
        late = diffUTCTime t1 t0 > secs
        failed stmt e = (if commit then session{sHistory = history} else session, Outcome (Left (stmt, e)) [] [] ms)
    pure $ case r of
        Left (stmt, e)
            | late && errKind e == StoreErr -> failed stmt (err LimitErr ("took longer than " <> saySeconds secs))
            | otherwise -> failed stmt e
        Right (v, steps, notes)
            | commit -> (session{sEnv = env, sHistory = history}, Outcome (Right v) steps notes ms)
            | otherwise -> (session, Outcome (Right v) steps notes ms)

{- | Run statements in order, one a line, in an environment: every
statement but the last plainly, the last one with its steps. The answer is
the last statement's value with the steps it took, and the environment the
statements leave; the first failure stops it and names the statement. The
work of showing a value — rendering it — is finished inside the deadline,
not later while the page renders. One loop serves the console's session, a
worksheet's sheet, and a fresh run, which is why they answer alike.
-}
runStatements :: StoreApi -> Deadline -> Env -> [(Int, Text)] -> IO (Either (Text, EvalError) (Value, [Step], [Text]), Env)
runStatements store deadline = go
  where
    go env [] = pure (Left ("", err ParseErr "nothing to run"), env)
    go env [(_, stmt)] =
        runTextTraced store deadline env stmt >>= \case
            Left e -> pure (Left (stmt, e), env)
            Right (v, env', steps, notes) -> forced v >> pure (Right (v, steps, notes), env')
    go env ((_, stmt) : rest) =
        runText store deadline env stmt >>= \case
            Left e -> pure (Left (stmt, e), env)
            Right (_, env') -> go env' rest
    -- finish the work here, inside the time limit, not later while rendering
    forced v = evaluate (T.length (renderValue (summary v)))
    summary v = case v of
        VTable t -> VInt (fromIntegral (tableRows t))
        _ | countValue v > 1000 -> VInt (fromIntegral (countValue v))
        _ -> v

{- | Run a whole script — one statement a line — in a fresh session built
on the prelude, and give the last statement's value, its steps, and the
time it took. Nothing is kept: the console's session is untouched, which
is what a Guide frame, an experiment knob and a puzzle target all need.
The caller holds the session lock while the store is read.
-}
freshRun :: App -> Text -> IO (Either EvalError (Value, Double, [Step], [Text]))
freshRun app src = do
    t0 <- getCurrentTime
    let secs = appTimeout app
        deadline = Deadline (addUTCTime secs t0)
        slow = Left (err LimitErr ("took longer than " <> saySeconds secs))
    outcome <- guarded (limitedFor app secs (runStatements (appStore app) deadline baseEnv (statements src)))
    t1 <- getCurrentTime
    let ms = realToFrac (diffUTCTime t1 t0) * 1000
    pure $ case outcome of
        Right (Just (Right (v, steps, notes), _)) -> Right (v, ms, steps, notes)
        Right (Just (Left (_, e), _)) -> Left e
        Right Nothing -> slow
        Left e -> Left (err SysErr (T.pack (displayException e)))

{- | How many worksheet sessions a server keeps. A sheet holds names and
what they name, so the bound is what keeps a long afternoon from growing
without end; the newest sheets survive, an idle one yields its place.
-}
maxSheets :: Int
maxSheets = maxSheetCount

{- | Run one worksheet cell in its sheet's session. A sheet is the page's
one shared session, like the script the sheet saves: it starts from the
prelude, a name one cell defines every later run can use, and it is all or
nothing — a cell that fails leaves the sheet as it was. The console's own
session is never touched. The sheet joins the session record, newest
first, 'maxSheets' kept — the session MVar is held throughout, so this is
also the one lock the store asks for. Cells that arrive with a run are
saved only when the run succeeds, under the same lock.
-}
evalSheet :: App -> Text -> Text -> Maybe [Text] -> IO Outcome
evalSheet app sheet src cells = modifyMVar (appSession app) $ \session -> do
    t0 <- getCurrentTime
    let secs = appTimeout app
        deadline = Deadline (addUTCTime secs t0)
        env0 = fromMaybe baseEnv (lookup sheet (sSheets session))
        tooSlow = Left ("", err LimitErr ("took longer than " <> saySeconds secs))
    -- An unexpected exception — a stack overflow from runaway recursion,
    -- say — is reported as a statement failure; the sheet stays as it was.
    outcome <- guarded (limitedFor app secs (runStatements (appStore app) deadline env0 (statements src)))
    let (r, env) = case outcome of
            Right mr -> fromMaybe (tooSlow, env0) mr
            Left e -> (Left ("", err SysErr (T.pack (displayException e))), env0)
    t1 <- getCurrentTime
    let ms = realToFrac (diffUTCTime t1 t0) * 1000
        kept = take maxSheets ((sheet, env) : filter ((/= sheet) . fst) (sSheets session))
        late = diffUTCTime t1 t0 > secs
        failed stmt e = (session, Outcome (Left (stmt, e)) [] [] ms)
    case r of
        Left (stmt, e)
            | late && errKind e == StoreErr -> pure (failed stmt (err LimitErr ("took longer than " <> saySeconds secs)))
            | otherwise -> pure (failed stmt e)
        Right (v, steps, notes) -> do
            forM_ cells (saveSheetCells (appHandle app) sheet)
            pure (session{sSheets = kept}, Outcome (Right v) steps notes ms)

{- | A sheet id for a page being served: the digits of the moment it was
served, minted once per session and kept stable across reloads.
-}
mintSheetId :: IO Text
mintSheetId = ("sheet" <>) . T.filter isDigit . T.pack . show <$> getCurrentTime

{- | A word the client made up for its own element ids — a cell's scope, a
page's sheet. Only a plain word is believed, and not a long one.
-}
plainWord :: Text -> Text
plainWord = T.take 32 . T.filter (\c -> isAsciiLower c || isAsciiUpper c || isDigit c || c == '-' || c == '_')

-- | A form field, empty when it is absent.
fieldOf :: Form -> Text -> Text
fieldOf form k = either (const "") (fromMaybe "") (lookupMaybe k form)

{- | Whether the Learn page should hold answers back. Teacher mode rides in
@?teacher=1@ on links and in a hidden field on the check form; anything
other than a truthy value means ordinary learner mode.
-}
teacherOn :: Maybe Text -> Bool
teacherOn = maybe False (\t -> T.toLower (T.strip t) `elem` ["1", "true", "on", "yes"])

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
        :<|> "textbook" :> View
        :<|> "textbook" :> "run" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "primer" :> View
        :<|> "recursion" :> View
        :<|> "companion" :> Capture "file" Text :> View
        :<|> "companion" :> Capture "file" Text :> Capture "section" Int :> View
        :<|> "companion" :> Capture "file" Text :> Capture "section" Int :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "explore" :> View
        :<|> "explore" :> "experiment" :> Capture "id" Text :> Get '[HTML] (Html ())
        :<|> "explore" :> "run" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "explore" :> "cell" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "explore" :> "sheet" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "explore" :> "reset" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> View
        :<|> "guide" :> "preview" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> "reset" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "guide" :> Capture "lesson" Int :> Capture "frame" Int :> View
        :<|> "teach" :> View
        :<|> "teach" :> "reset" :> "puzzles" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "teach" :> "reset" :> "guide" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "teach" :> "reset" :> "sheets" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "print" :> "guide" :> Capture "lesson" Int :> View
        :<|> "print" :> "guide" :> Capture "lesson" Int :> "answers" :> View
        :<|> "print" :> "companion" :> Capture "file" Text :> Capture "section" Int :> View
        :<|> "print" :> "companion" :> Capture "file" Text :> Capture "section" Int :> "answers" :> View
        :<|> "print" :> "primer" :> View
        :<|> "print" :> "recursion" :> View
        :<|> "books" :> View
        :<|> "tables" :> View
        :<|> "learn" :> "practice" :> QueryParam "concept" Text :> QueryParam "seed" Text :> QueryParam "teacher" Text :> View
        :<|> "learn" :> "practice" :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "learn" :> QueryParam "teacher" Text :> View
        :<|> "learn" :> "reset" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "learn" :> Capture "id" Int :> QueryParam "teacher" Text :> View
        :<|> "learn" :> Capture "id" Int :> "check" :> ReqBody '[FormUrlEncoded] Form :> Post '[HTML] (Html ())
        :<|> "learn" :> Capture "id" Int :> "hint" :> Post '[HTML] (Html ())
        :<|> "learn" :> Capture "id" Int :> "reveal" :> Post '[HTML] (Html ())
        :<|> "assets" :> "theme.css" :> Get '[CSS] ByteString
        :<|> "assets" :> "app.css" :> Get '[CSS] ByteString
        :<|> "assets" :> "app.js" :> Get '[JS] ByteString
        :<|> "assets" :> "vendor" :> "litewind-2.0.1.css" :> Get '[CSS] ByteString
        :<|> "assets" :> "vendor" :> "htmx-2.0.4.min.js" :> Get '[JS] ByteString
        :<|> "assets" :> "vendor" :> "alpine-3.14.9.min.js" :> Get '[JS] ByteString
        :<|> "assets" :> "vendor" :> "echarts-6.1.0.min.js" :> Get '[JS] ByteString
        :<|> "assets" :> "vendor" :> "mathjax-4.1.3-tex-svg.js" :> Get '[JS] ByteString

-- | A whole page on a direct visit; only the view when htmx asks.
viewOr :: Text -> Maybe Text -> Html () -> Html ()
viewOr path fromHtmx view
    | isJust fromHtmx = view
    | otherwise = page (T.pack (showVersion version)) path view

server :: App -> Server API
server app = home :<|> console :<|> evalRoute :<|> previewRoute :<|> start :<|> textbook :<|> textbookRun :<|> primer :<|> recursion :<|> companionIndex :<|> companionSection :<|> companionCheck :<|> explore :<|> experimentDefault :<|> exploreRun :<|> exploreCell :<|> exploreSheet :<|> exploreReset :<|> guide :<|> guidePreview :<|> guideCheck :<|> guideReset :<|> guideFrame :<|> teach :<|> teachResetPuzzles :<|> teachResetGuide :<|> teachResetSheets :<|> printGuide :<|> printGuideKey :<|> printCompanion :<|> printCompanionKey :<|> printPrimer :<|> printRecursion :<|> books :<|> tables :<|> practicePage :<|> practiceCheck :<|> learn :<|> learnReset :<|> puzzlePage :<|> check :<|> hint :<|> reveal :<|> pure themeCss :<|> pure appCss :<|> pure appJs :<|> pure (assetBytes litewind) :<|> pure (assetBytes htmx) :<|> pure (assetBytes alpine) :<|> pure (assetBytes echarts) :<|> pure (assetBytes mathjax)
  where
    home = throwError err302{errHeaders = [("Location", "/console")]}
    console prefill fromHtmx = do
        (history, guideProgress, progress, stored) <- lockedS $ \session -> do
            g <- loadGuideProgress (appHandle app)
            p <- loadProgress (appHandle app)
            stored <- storeTables store
            pure (sHistory session, g, p, stored)
        pure (viewOr "/console" fromHtmx (consoleView (fromMaybe "" prefill) history guideProgress progress stored))
    start fromHtmx = do
        (guideProgress, progress, stored) <- locked $ do
            g <- loadGuideProgress (appHandle app)
            p <- loadProgress (appHandle app)
            stored <- storeTables store
            pure (g, p, stored)
        pure (viewOr "/start" fromHtmx (quickStartView guideProgress progress stored))
    primer fromHtmx = pure (viewOr "/primer" fromHtmx primerView)
    recursion fromHtmx = pure (viewOr "/recursion" fromHtmx recursionView)
    textbook fromHtmx = pure (viewOr "/textbook" fromHtmx textbookView)
    textbookRun form = do
        let src = fieldOf form "expr"
            scope = plainWord (fieldOf form "scope")
        if T.null (T.strip src)
            then pure mempty
            else do
                r <- locked (freshRun app src)
                pure $ case r of
                    Left e -> renderErrorCard src e
                    Right (v, ms, steps, notes) -> renderResultScopedWithNotes scope src v ms steps notes
    companionReady cf = case cfNeedsTable cf of
        Nothing -> pure True
        Just tbl -> locked ((tbl `elem`) <$> storeTables store)
    companionIndex fileSlug fromHtmx = case findCompanionDoc fileSlug of
        Nothing -> throwError err404
        Just cf -> do
            ready <- companionReady cf
            pure (viewOr ("/companion/" <> fileSlug) fromHtmx (companionIndexView ready cf))
    companionSection fileSlug secNo fromHtmx = case findCompanionSection fileSlug secNo of
        Nothing -> throwError err404
        Just (cf, sec) -> do
            ready <- companionReady cf
            pure (viewOr (companionHref fileSlug secNo) fromHtmx (companionView ready cf sec))
    companionCheck fileSlug secNo form = case findCompanionSection fileSlug secNo of
        Nothing -> throwError err404
        Just (cf, sec) ->
            case (readMaybe (T.unpack (fieldOf form "cell")) :: Maybe Int) >>= findCompanionCell sec of
                Nothing -> throwError err404
                Just cc ->
                    let src = fieldOf form "expr"
                     in if T.null (T.strip src)
                            then pure mempty
                            else do
                                ready <- companionReady cf
                                if not ready
                                    then pure (companionFetchNote cf)
                                    else do
                                        (outcome, target) <- locked $ do
                                            let runWithSetup expr =
                                                    freshRun app (T.intercalate "\n" (ccSetup cc <> [expr]))
                                            o <- runWithSetup src
                                            mt <- case o of
                                                Right _ ->
                                                    runWithSetup (ccWant cc) >>= \case
                                                        Right (v, _, _, _) -> pure (Just v)
                                                        Left _ -> pure Nothing
                                                Left _ -> pure Nothing
                                            pure (o, mt)
                                        pure (companionResult (T.pack (show (csNo sec)) <> "-" <> T.pack (show (ccNo cc))) src (ccWant cc) outcome target)
    -- the microworld page: the experiment cards are shells whose defaults
    -- each load in their own /explore/experiment/<id> request, so serving
    -- the page only reads the session's sheet. The session's stable sheet
    -- id is kept, and its saved cells resume on a reload.
    explore fromHtmx = do
        (sheetId, cells) <- lockedS $ \session -> do
            cells <- loadSheetCells (appHandle app) (sSheet session)
            pure (sSheet session, cells)
        pure (viewOr "/explore" fromHtmx (exploreView sheetId cells))
    -- one experiment's default: a fresh session, under the one lock, with
    -- the answer scoped to the card that asked for it.
    experimentDefault eid = case findExperiment eid of
        Nothing -> throwError err404
        Just x -> do
            let src = fillKnobs x
            r <- locked (freshRun app src)
            pure $ case r of
                Left e -> renderErrorCard src e
                Right (v, ms, steps, notes) -> renderResultScopedWithNotes (xId x) src v ms steps notes
    -- one experiment knob move: run in a fresh session, keep nothing,
    -- answer only the asking card. The scope is a word the client made up
    -- for its own element ids, and only a plain word is believed.
    exploreRun form = do
        let src = fieldOf form "expr"
            scope = plainWord (fieldOf form "scope")
        if T.null (T.strip src)
            then pure mempty
            else do
                r <- locked (freshRun app src)
                pure $ case r of
                    Left e -> renderErrorCard src e
                    Right (v, ms, steps, notes) -> renderResultScopedWithNotes scope src v ms steps notes
    -- one worksheet cell: it runs in the sheet's own session — the page's
    -- one shared session, so a name one cell defines, a later cell can use,
    -- and a cell that fails leaves the sheet as it was. The sheet id is the
    -- page's own; a fresh page mints a fresh sheet, and one sheet never
    -- reaches another.
    exploreCell form = do
        let src = fieldOf form "expr"
            scope = plainWord (fieldOf form "scope")
            sheet = plainWord (fieldOf form "sheet")
            cells = parseCells (fieldOf form "cells")
        if T.null (T.strip src) || T.null sheet
            then pure mempty
            else do
                outcome <- liftIO (evalSheet app sheet src cells)
                pure $ case oResult outcome of
                    Left (stmt, e) -> renderErrorCard stmt e
                    Right v -> renderResultScopedWithNotes scope src v (oMillis outcome) (oSteps outcome) (oNotes outcome)
    -- the sheet's edits: the worksheet saves its cells and order, under the
    -- one lock; a reload resumes them.
    exploreSheet form = do
        let sheet = plainWord (fieldOf form "sheet")
        case (sheet, parseCells (fieldOf form "cells")) of
            (s, Just cells) | not (T.null s) ->
                lockedS $ \_ -> saveSheetCells (appHandle app) s cells
            _ -> pure ()
        pure mempty
    -- Forget this sheet: clear only that sheet's saved cells and names.
    exploreReset form = do
        let sheet = plainWord (fieldOf form "sheet")
        liftIO $ modifyMVar_ (appSession app) $ \session -> do
            forgetSheet (appHandle app) sheet
            pure session{sSheets = filter ((/= sheet) . fst) (sSheets session)}
        throwError err303{errHeaders = [("Location", "/explore")]}
    -- the guide's ticks come from the store, under the same lock as
    -- everything else that reads it
    guide fromHtmx = case firstFrame of
        Just (l, f) -> do
            solved <- locked (loadGuideProgress (appHandle app))
            pure (viewOr "/guide" fromHtmx (guideView solved l f))
        Nothing -> throwError err404
    guideFrame ln fn fromHtmx = case findFrame ln fn of
        Just (l, f) -> do
            solved <- locked (loadGuideProgress (appHandle app))
            pure (viewOr "/guide" fromHtmx (guideView solved l f))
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
                                Right (v, ms, steps, notes) -> div_ [attr "data-guide-verdict" "preview"] (previewNote <> renderResultWithNotes src v ms steps notes)
            Nothing -> throwError err404
    -- a frame is evaluated in a fresh session: its Given lines, then the
    -- expression the learner wrote. Nothing here changes the console session.
    runInFresh :: StoreApi -> [Text] -> Text -> IO (Either EvalError (Value, Double, [Step], [Text]))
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
                                mt <- case (frExpected f, o) of
                                    (Just want, Right _) ->
                                        runInFresh store (frSetup f) want >>= \case
                                            Right (v, _, _, _) -> pure (Just v)
                                            Left _ -> pure Nothing
                                    _ -> pure Nothing
                                -- a check that says yes is remembered, so the
                                -- frame carries its tick from here on
                                case (o, mt) of
                                    (Right (v, _, _, _), Just t) | matchValue v t -> liftIO (recordGuideFrame (appHandle app) ln fn True)
                                    _ -> pure ()
                                pure (o, mt)
                            pure (guideResult src f (nextFrame ln fn) outcome target)
            Nothing -> throwError err404
    -- the reset button: forget the guide's ticks, leave everything else
    -- alone, and come back to the first frame. The redirect serves the
    -- refreshed view to the htmx request that posted it.
    guideReset _form = do
        _ <- locked (resetGuideProgress (appHandle app))
        throwError err303{errHeaders = [("Location", "/guide")]}
    teach fromHtmx = do
        (progress, guideProgress, sheets, sheetId, history) <- lockedS $ \session -> do
            p <- loadProgress (appHandle app)
            g <- loadGuideProgress (appHandle app)
            s <- loadSheetSummaries (appHandle app)
            pure (p, g, s, sSheet session, sHistory session)
        pure (viewOr "/teach" fromHtmx (teachView progress guideProgress sheets sheetId history))
    teachResetPuzzles _form = do
        _ <- locked (resetProgress (appHandle app))
        throwError err303{errHeaders = [("Location", "/teach")]}
    teachResetGuide _form = do
        _ <- locked (resetGuideProgress (appHandle app))
        throwError err303{errHeaders = [("Location", "/teach")]}
    teachResetSheets _form = do
        liftIO $ modifyMVar_ (appSession app) $ \session -> do
            resetAllSheets (appHandle app)
            pure session{sSheets = []}
        throwError err303{errHeaders = [("Location", "/teach")]}
    printGuide ln fromHtmx = case findLesson ln of
        Just l -> pure (viewOr ("/print/guide/" <> T.pack (show ln)) fromHtmx (printGuideView False l))
        Nothing -> throwError err404
    printGuideKey ln fromHtmx = case findLesson ln of
        Just l -> pure (viewOr ("/print/guide/" <> T.pack (show ln) <> "/answers") fromHtmx (printGuideView True l))
        Nothing -> throwError err404
    printCompanion fileSlug secNo fromHtmx = case findCompanionSection fileSlug secNo of
        Just (cf, sec) -> pure (viewOr ("/print/companion/" <> fileSlug <> "/" <> T.pack (show secNo)) fromHtmx (printCompanionView False cf sec))
        Nothing -> throwError err404
    printCompanionKey fileSlug secNo fromHtmx = case findCompanionSection fileSlug secNo of
        Just (cf, sec) -> pure (viewOr ("/print/companion/" <> fileSlug <> "/" <> T.pack (show secNo) <> "/answers") fromHtmx (printCompanionView True cf sec))
        Nothing -> throwError err404
    printPrimer fromHtmx = pure (viewOr "/print/primer" fromHtmx (printReferenceView "Reference booklet: language and syntax" primerView))
    printRecursion fromHtmx = pure (viewOr "/print/recursion" fromHtmx (printReferenceView "Reference booklet: recursion" recursionView))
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
                        Right v -> renderResultWithNotes src v (oMillis o) (oSteps o) (oNotes o)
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
                    Right v -> previewNote <> renderResultWithNotes src v (oMillis o) (oSteps o) (oNotes o) <> scrubRow src

    -- the store has one connection, so every use of it holds the session
    locked :: IO a -> Handler a
    locked = lockedS . const
    lockedS :: (Session -> IO a) -> Handler a
    lockedS act = liftIO (withMVar (appSession app) act)
    parseCells :: Text -> Maybe [Text]
    parseCells raw
        | T.null (T.strip raw) = Nothing
        | otherwise = either (const Nothing) Just (A.eitherDecodeStrict' (TE.encodeUtf8 raw) :: Either String [Text])
    store = appStore app
    tables fromHtmx = do
        cards <- locked $ do
            names <- storeTables store
            mapM (\n -> TableCard n <$> storeCount store n [] <*> (fromMaybe [] <$> storeSchema store n)) names
        pure (viewOr "/tables" fromHtmx (tablesView cards))
    learnPath on = "/learn" <> (if on then "?teacher=1" else "")
    puzzlePath on i = "/learn/" <> T.pack (show i) <> (if on then "?teacher=1" else "")
    -- Practice: missing seed or a malformed seed falls back to 1; a missing
    -- concept opens the first one; an unknown concept is a 404.
    defaultPracticeConcept = maybe "" fst (listToMaybe practiceConcepts)
    resolvePractice concept seed = do
        let slug = let c = T.strip concept in if T.null c then defaultPracticeConcept else c
            chosen = fromMaybe 1 (readMaybe (T.unpack (T.strip seed)))
        maybe (throwError err404) pure (findPractice slug chosen)
    practicePath on p =
        "/learn/practice?concept="
            <> prcConcept p
            <> "&seed="
            <> T.pack (show (prcSeed p))
            <> (if on then "&teacher=1" else "")
    practicePage concept seed teacher fromHtmx = do
        let on = teacherOn teacher
        p <- resolvePractice (fromMaybe "" concept) (fromMaybe "" seed)
        target <- locked (fromMaybe tooSlow <$> limited app (practiceTarget store p))
        pure (viewOr (practicePath on p) fromHtmx (practiceView on p target))
    practiceCheck form = do
        let on = teacherOn (Just (fieldOf form "teacher"))
        p <- resolvePractice (fieldOf form "concept") (fieldOf form "seed")
        let src = fieldOf form "expr"
        if T.null (T.strip src)
            then pure mempty
            else do
                result <-
                    locked $
                        fromMaybe (Failed (err LimitErr "took longer than 10 seconds"))
                            <$> limited app (checkPractice store p src)
                pure (practiceCheckCard on p src result)
    learn teacher fromHtmx = do
        let on = teacherOn teacher
        (progress, stored) <- locked ((,) <$> loadProgress (appHandle app) <*> storeTables store)
        pure (viewOr (learnPath on) fromHtmx (learnView on progress stored))
    -- the reset button: forget the puzzles' progress, leave the sample
    -- tables, the guide's ticks and worksheets alone. The redirect carries
    -- teacher mode back to the refreshed view for the htmx request.
    learnReset form = do
        let on = teacherOn (Just (fieldOf form "teacher"))
        _ <- locked (resetProgress (appHandle app))
        throwError err303{errHeaders = [("Location", learnPath on)]}
    toLearn :: Bool -> Handler a
    toLearn on = throwError err303{errHeaders = [("Location", learnPath on)]}
    -- a puzzle that exists, is open, and whose tables are present
    playable :: Bool -> Int -> Handler (Puzzle, Progress)
    playable on i = case findPuzzle i of
        Nothing -> throwError err404
        Just p -> do
            (progress, stored) <- locked ((,) <$> loadProgress (appHandle app) <*> storeTables store)
            if isOpen progress p && all (`elem` stored) (chapterNeeds (pzChapter p))
                then pure (p, fromMaybe (Progress 0 False) (M.lookup i progress))
                else toLearn on
    puzzlePage i teacher fromHtmx = do
        let on = teacherOn teacher
        (p, progress) <- playable on i
        target <- locked (fromMaybe tooSlow <$> limited app (targetOf store p))
        pure (viewOr (puzzlePath on i) fromHtmx (puzzleView on p progress target))
    check i form = do
        let on = teacherOn (Just (fieldOf form "teacher"))
        (p, _) <- playable on i
        let src = either (const "") (fromMaybe "") (lookupMaybe "expr" form)
        if T.null (T.strip src)
            then pure mempty
            else do
                (result, progress) <- locked $ do
                    result <- fromMaybe (Failed (err LimitErr "took longer than 10 seconds")) <$> limited app (checkAnswer store p src)
                    recordTry (appHandle app) i (case result of Solved _ -> True; _ -> False)
                    progress <- loadProgress (appHandle app)
                    pure (result, fromMaybe (Progress 0 False) (M.lookup i progress))
                pure (checkCard on p progress src result)
    tooSlow = Left (err LimitErr "took longer than 10 seconds")
    hint i = maybe (throwError err404) (pure . hintCard) (findPuzzle i)
    -- teacher mode's explicit reveal: the answer card, asked for by hand
    reveal i = maybe (throwError err404) (pure . answerCard) (findPuzzle i)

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
        "default-src 'none'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; \
        \style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self' data:; \
        \worker-src 'self' blob:; connect-src 'self'; \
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
