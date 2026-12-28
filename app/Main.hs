module Main (main) where

import Array.Error (ErrKind (..), EvalError (..), SqlError (..), err, renderError)
import Array.Lang
import Array.Sample
import Array.Script
import Array.Store.DuckDB
import Control.Exception (IOException, catch, displayException, finally, try)
import Control.Monad (replicateM, unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.String (fromString)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Data.Time.Clock (diffUTCTime, getCurrentTime)
import GHC.IO.Encoding (setLocaleEncoding, utf8)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort)
import System.Console.Haskeline (getInputLine, handleInterrupt, outputStrLn, runInputT, withInterrupt)
import System.Console.Haskeline qualified as HL
import System.Environment (getArgs, lookupEnv)
import System.Exit (exitFailure)
import System.FilePath (takeDirectory, (</>))
import System.IO (hFlush, hIsTerminalDevice, hPutStrLn, stderr, stdin, stdout)
import System.IO.Error (ioeGetErrorString)
import System.Process (readProcess)
import Web.LessonFile (LessonSummary (..), checkLessons, renderLessonFailure)
import Web.Server (application, guarded, mkApp, usableToken)

pad :: Int -> String -> String
pad n t = replicate (n - length t) ' ' <> t

usage :: String
usage =
    unlines
        [ "goodward: a small array language over DuckDB, with a web console"
        , ""
        , "  goodward [repl]              a prompt at the terminal (the default)"
        , "  goodward run FILE...         run script files in one session; - reads standard input"
        , "  goodward -e EXPR             evaluate one expression and print it"
        , "  goodward check [--times] [--data] FILE  check a file of `expression => expected` lines; --times shows how long each took; --data uses the stored tables"
        , "  goodward lesson FILE         check a lesson file: every frame's open, want and answer"
        , "  goodward serve               serve the web console (PORT, default 8080; HOST the address, ts for the tailnet)"
        , "  goodward import-movies DIR   import downloaded movie files as table `titles`"
        , "  goodward import-images DIR   import Fashion-MNIST IDX files as tables `fashion` and `fashion_test`"
        , "  goodward reset-data          regenerate the sample tables"
        , "  goodward time EXPR           evaluate EXPR and print the median milliseconds"
        , ""
        , "The data file is GOODWARD_DATA (default data/goodward.duckdb)."
        ]

withStore :: (StoreHandle -> IO a) -> IO a
withStore use = do
    path <- fromMaybe "data/goodward.duckdb" <$> lookupEnv "GOODWARD_DATA"
    opened <- try (openStore path)
    case opened of
        Right h -> use h `finally` closeStore h
        Left (SqlError msg) -> do
            -- DuckDB lets one program at a time write to a file
            hPutStrLn stderr ("could not open " <> path <> ": " <> T.unpack msg)
            hPutStrLn stderr "If the web console or another prompt is running on this file, stop it, or set GOODWARD_DATA to a different file."
            exitFailure

main :: IO ()
main = do
    setLocaleEncoding utf8
    dispatch `catch` handleIO `catch` handleSql
  where
    handleIO :: IOException -> IO ()
    handleIO e = hPutStrLn stderr ("error: " <> displayException e) >> exitFailure
    handleSql :: SqlError -> IO ()
    handleSql (SqlError msg) = hPutStrLn stderr ("error: " <> T.unpack msg) >> exitFailure

dispatch :: IO ()
dispatch =
    getArgs >>= \case
        ["reset-data"] -> withStore $ \h -> do
            resetSampleData h
            putStrLn ("regenerated " <> T.unpack (T.intercalate ", " sampleTables))
        ["import-movies", dir] -> withStore $ \h -> do
            n <- importMovies h dir
            putStrLn ("imported " <> show n <> " titles")
        ["import-images", dir] -> withStore $ \h -> do
            r <- try (importImages h dir)
            case r of
                Left e -> hPutStrLn stderr (ioeGetErrorString e) >> exitFailure
                Right ns -> mapM_ (\(name, n) -> putStrLn ("imported " <> show n <> " pictures into " <> T.unpack name)) ns
        ["time", src] -> withStore $ \h -> do
            ensureSampleData h
            let once = do
                    t0 <- getCurrentTime
                    r <- runText (duckStore h) farDeadline baseEnv (T.pack src)
                    t1 <- getCurrentTime
                    case r of
                        Left e -> TIO.hPutStrLn stderr (renderError e) >> exitFailure
                        Right _ -> pure (realToFrac (diffUTCTime t1 t0) * 1000 :: Double)
            _ <- once
            runs <- sort <$> replicateM 5 once
            putStrLn (show (round (runs !! 2) :: Int) <> " ms  " <> src)
        ("check" : rest) | [file] <- filter (\a -> a /= "--times" && a /= "--data") rest -> do
            let runCheck store = do
                    src <- TIO.readFile file
                    (n, failures, spent) <- checkConformanceTimed store src
                    when ("--times" `elem` rest) $
                        mapM_ (\(num, line, ms) -> putStrLn (pad 8 (show (round ms :: Int) <> " ms") <> "  " <> file <> ":" <> show num <> "  " <> T.unpack (T.take 70 line))) spent
                    mapM_ (\f -> TIO.putStrLn (T.pack file <> ":" <> T.pack (show (failLine f)) <> ": " <> failText f <> "\n    " <> failWhy f)) failures
                    let notRun = length (filter (T.isPrefixOf "did not run" . failWhy) failures)
                    putStrLn (show (n - (length failures - notRun)) <> " of " <> show n <> " checks hold" <> (if notRun > 0 then "; " <> show notRun <> " other lines did not run" else ""))
                    unless (null failures) exitFailure
            if "--data" `elem` rest
                then withStore (runCheck . duckStore)
                else do
                    -- the definition is checked against a store of its own, never the data file
                    h <- openStore ":memory:"
                    runCheck (duckStore h) `finally` closeStore h
        ["lesson", file] -> do
            r <- try (TIO.readFile file)
            case r of
                Left (e :: IOException) -> do
                    hPutStrLn stderr ("could not read " <> file <> ": " <> ioeGetErrorString e)
                    exitFailure
                Right text -> do
                    -- a lesson is checked against a store of its own, never the data file;
                    -- DuckDB `:memory:` is file-capable for `load`, and a lesson may query
                    -- the sample tables (trades, syms, auctions, sequences)
                    h <- openStore ":memory:"
                    summary <- (ensureSampleData h >> checkLessons (duckStore h) file text) `finally` closeStore h
                    mapM_ (TIO.putStrLn . renderLessonFailure) (lsFailures summary)
                    if null (lsFailures summary)
                        then do
                            let nf = lsFrames summary
                                nl = lsLessons summary
                                fword = if nf == 1 then "frame" else "frames"
                                lword = if nl == 1 then "lesson" else "lessons"
                                verb = if nf == 1 then "holds" else "hold"
                            putStrLn (file <> ": " <> show nf <> " " <> fword <> " in " <> show nl <> " " <> lword <> " " <> verb)
                        else exitFailure
        ["lesson"] -> do
            hPutStrLn stderr "goodward lesson: needs a lesson FILE"
            hPutStrLn stderr usage
            exitFailure
        ("lesson" : _) -> do
            hPutStrLn stderr "goodward lesson: expects one FILE"
            hPutStrLn stderr usage
            exitFailure
        ["serve"] -> serve
        ["repl"] -> repl
        [] -> repl
        ["-e", src] -> withStore $ \h -> do
            ensureSampleData h
            runStatement (duckStore h) baseEnv (T.pack src) >>= \case
                Left e -> TIO.hPutStrLn stderr (renderError e) >> exitFailure
                Right (shown, _) -> mapM_ (TIO.putStrLn . displayValue 30) shown
        ("run" : files@(_ : _)) -> withStore $ \h -> do
            ensureSampleData h
            let go _ [] = pure ()
                go env (file : rest) = do
                    src <- if file == "-" then TIO.getContents else TIO.readFile file
                    runScript (duckStore h) env src >>= \case
                        Left (line, e) -> do
                            TIO.hPutStrLn stderr (T.pack file <> ":" <> T.pack (show line) <> ": " <> renderError e)
                            -- for a parse error, show the text around the place it stopped
                            case (errKind e, errPos e) of
                                (ParseErr, Just pos) ->
                                    let stmt = maybe "" snd (lookup line [(n, (n, t)) | (n, t) <- statements src])
                                        from = max 0 (pos - 50)
                                     in TIO.hPutStrLn stderr ("    " <> T.take 100 (T.drop from stmt) <> "\n    " <> T.replicate (pos - from) " " <> "^")
                                _ -> pure ()
                            exitFailure
                        Right (out, env') -> mapM_ TIO.putStrLn out >> go env' rest
            go baseEnv files
        _ -> hPutStrLn stderr usage >> exitFailure

{- | A prompt at the terminal. The session lasts until you leave; an error or
Ctrl-C ends the statement, never the session.
-}
repl :: IO ()
repl = withStore $ \h -> do
    ensureSampleData h
    path <- fromMaybe "data/goodward.duckdb" <$> lookupEnv "GOODWARD_DATA"
    atTerminal <- hIsTerminalDevice stdin
    when atTerminal (putStrLn "goodward  \\h for help, \\q or Ctrl-D to leave")
    let store = duckStore h
        settings = HL.defaultSettings{HL.historyFile = Just (takeDirectory path </> "repl-history")}
        say = outputStrLn . T.unpack
        run env src =
            handleInterrupt (say "stopped" >> pure env) $
                liftIO (guarded (runStatement store env src)) >>= \case
                    Right (Left e) -> say (renderError e) >> pure env
                    Right (Right (shown, env')) -> mapM_ (say . displayValue 30) shown >> pure env'
                    Left e -> say (renderError (err SysErr (T.pack (displayException e)))) >> pure env
        loop env =
            handleInterrupt (pure (Just "")) (getInputLine (if atTerminal then "> " else "")) >>= \case
                Nothing -> pure ()
                Just raw -> case T.strip (T.pack raw) of
                    "\\q" -> pure ()
                    "\\h" -> say replHelp >> loop env
                    "\\v" -> say (T.unwords [n | n <- M.keys env, n `notElem` M.keys baseEnv]) >> loop env
                    line
                        | Just file <- T.stripPrefix "\\l " line -> do
                            src <- liftIO (try (TIO.readFile (T.unpack (T.strip file))))
                            case src of
                                Left (e :: IOException) -> say (T.pack (show e)) >> loop env
                                Right text ->
                                    liftIO (runScript store env text) >>= \case
                                        Left (n, e) -> say (T.strip file <> ":" <> T.pack (show n) <> ": " <> renderError e) >> loop env
                                        Right (out, env') -> mapM_ say out >> loop env'
                        | Just timed <- T.stripPrefix "\\t " line -> do
                            t0 <- liftIO getCurrentTime
                            env' <- run env timed
                            t1 <- liftIO getCurrentTime
                            say (T.pack (show (round (realToFrac (diffUTCTime t1 t0) * 1000 :: Double) :: Int)) <> " ms")
                            loop env'
                        | Just traced <- T.stripPrefix "\\s " line -> do
                            r <- liftIO (runTextSteps store farDeadline env traced)
                            case r of
                                Left e -> say (renderError e) >> loop env
                                Right (v, env', steps) -> do
                                    mapM_ (\(src, val) -> say ("  " <> src <> "  →  " <> displayValue 8 val)) steps
                                    say (displayValue 30 v)
                                    loop env'
                        | T.null line -> loop env
                        | otherwise -> run env line >>= loop
    runInputT settings (withInterrupt (loop baseEnv))

replHelp :: T.Text
replHelp =
    T.intercalate
        "\n"
        [ "Type an expression and press Enter. It reads right to left: 2*3+4 is 14."
        , "  name: expr     give a value a name for this session"
        , "  tables         the stored tables"
        , "  \\t expr        run it and say how long it took"
        , "  \\s expr        run it and show each step, right to left"
        , "  \\l file        run a script file in this session"
        , "  \\v             the names defined in this session"
        , "  \\q             leave (so does Ctrl-D); Ctrl-C stops a running statement"
        ]

{- | Serve the console on the loopback address, unless HOST says otherwise:
@HOST=ts@ is the machine's Tailscale address.
-}
serve :: IO ()
serve = withStore $ \h -> do
    ensureSampleData h
    port <- readPort
    host <- pickHost
    app <- mkApp h
    -- a GOODWARD_TOKEN that is empty or carries characters a cookie value
    -- cannot is said so, and the server does not start: an operator who
    -- set one meant a gate, and silence would leave the gate open
    mtoken <- fmap T.pack <$> lookupEnv "GOODWARD_TOKEN"
    realToken <- case mtoken of
        Nothing -> pure Nothing
        Just t | usableToken t -> pure (Just t)
        Just t -> do
            hPutStrLn stderr ("GOODWARD_TOKEN should carry characters a cookie value can, and not be empty; got " <> show t)
            exitFailure
    putStrLn ("goodward on http://" <> host <> ":" <> show port)
    hFlush stdout
    bound <- try (runSettings (setHost (fromString host) (setPort port defaultSettings)) (application realToken app))
    case bound of
        Right () -> pure ()
        Left (e :: IOException) -> do
            hPutStrLn stderr ("could not bind " <> host <> ":" <> show port <> ": " <> ioeGetErrorString e)
            exitFailure

{- | The port to serve on: PORT, or 8080. A PORT that is not a port number
is said so, not a bare read error.
-}
readPort :: IO Int
readPort =
    lookupEnv "PORT" >>= \case
        Nothing -> pure 8080
        Just s -> case reads s :: [(Integer, String)] of
            [(n, "")] | 1 <= n && n <= 65535 -> pure (fromIntegral n)
            _ -> do
                hPutStrLn stderr ("PORT should be a port number from 1 to 65535, not " <> show s)
                exitFailure

{- | The address to bind: HOST, or the loopback address. @HOST=ts@ binds the
machine's Tailscale address, so the console is reachable on the tailnet
and nowhere else.
-}
pickHost :: IO String
pickHost =
    lookupEnv "HOST" >>= \case
        Nothing -> pure "127.0.0.1"
        Just "ts" ->
            resolveTailscale >>= \case
                Just ip -> pure ip
                Nothing -> do
                    hPutStrLn stderr "HOST=ts, but no Tailscale address was found on any interface. Is Tailscale running?"
                    exitFailure
        Just h -> pure h

{- | The machine's Tailscale address, from the @tailscale@ CLI: it knows the
address even when no interface name is portable to ask for. Tailscale hands
out addresses in 100.64.0.0/10, its own piece of the shared range.
-}
resolveTailscale :: IO (Maybe String)
resolveTailscale = do
    r <- try (readProcess "tailscale" ["ip", "-4"] "")
    pure $ case r of
        Right out -> case map T.strip (T.lines (T.pack out)) of
            (ip : _) | isQuad ip -> Just (T.unpack ip)
            _ -> Nothing
        Left (_ :: IOException) -> Nothing
  where
    -- four numbers separated by dots, each 0 to 255
    isQuad t = case T.splitOn "." t of
        [a, b, c, d] -> all octet [a, b, c, d]
        _ -> False
    octet p = case reads (T.unpack p) :: [(Integer, String)] of
        [(n, "")] -> 0 <= n && n <= 255
        _ -> False
