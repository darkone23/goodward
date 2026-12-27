{- | The language at a terminal: statements from text, run in order, and
values printed in a size a terminal can hold.
-}
module Array.Script (
    statements,
    runScript,
    runStatement,
    displayValue,
    Failure (..),
    checkConformance,
    checkConformanceTimed,
) where

import Array.Error
import Array.Lang
import Array.Parse (parseExpr)
import Array.Prim (tableGather)
import Array.Store.Api
import Array.Value
import Data.Char (isSpace)
import Data.IORef (modifyIORef', newIORef, readIORef)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock (diffUTCTime, getCurrentTime)
import Data.Vector.Unboxed qualified as U

{- | Split a script into statements, each with the line it starts on. One
statement a line; a line that starts with white space continues the one
above, and a statement with an unclosed delimiter (or string) continues
across following lines whatever their indentation. Delimiters inside
double-quoted strings are ignored. Blank lines and lines starting with @/ @
are skipped.
-}
statements :: Text -> [(Int, Text)]
statements = joinDelimited . reverse . foldl group [] . zip [1 ..] . T.lines
  where
    group acc (n, line)
        | T.null (T.strip line) = acc
        | isComment line = acc
        | startsIndented line, ((m, prev) : rest) <- acc = (m, prev <> " " <> T.strip line) : rest
        | otherwise = (n, T.strip line) : acc
    startsIndented line = maybe False (isSpace . fst) (T.uncons line)
    isComment line = let s = T.stripStart line in s == "/" || "/ " `T.isPrefixOf` s
    joinDelimited = reverse . go [] Nothing
      where
        go done Nothing [] = done
        go done (Just (start, src, _)) [] = (start, src) : done
        go done Nothing ((n, line) : rest) =
            let st = scanLine emptyScan line
             in if openScan st
                    then go done (Just (n, line, st)) rest
                    else go ((n, line) : done) Nothing rest
        go done (Just (start, src, st)) ((_, line) : rest) =
            let src' = src <> "\n" <> line
                st' = scanLine st line
             in if openScan st'
                    then go done (Just (start, src', st')) rest
                    else go ((start, src') : done) Nothing rest

-- | Delimiter nesting depth, whether inside a string, and whether an escape is pending.
type Scan = (Int, Bool, Bool)

emptyScan :: Scan
emptyScan = (0, False, False)

-- | Whether a statement still has a delimiter or string open.
openScan :: Scan -> Bool
openScan (depth, inString, _) = depth > 0 || inString

-- | Update the scan state with one line, ignoring delimiters inside strings.
scanLine :: Scan -> Text -> Scan
scanLine = T.foldl' step
  where
    step (depth, inString, escaped) c
        | inString, escaped = (depth, True, False)
        | inString, c == '\\' = (depth, True, True)
        | inString, c == '"' = (depth, False, False)
        | inString = (depth, True, False)
        | c == '"' = (depth, True, False)
        | c `elem` ("([{" :: String) = (depth + 1, False, False)
        | c `elem` (")]}" :: String) = (max 0 (depth - 1), False, False)
        | otherwise = (depth, False, False)

{- | Run one statement. A definition (@name: …@) prints nothing; anything
else gives its value.
-}
runStatement :: StoreApi -> Env -> Text -> IO (Either EvalError (Maybe Value, Env))
runStatement store env src = case parseExpr src of
    Left e -> pure (Left e)
    Right e ->
        evalExpr store farDeadline env e >>= \case
            Left failure -> pure (Left failure)
            Right (v, env') -> pure (Right (if defines e then Nothing else Just v, env'))
  where
    defines = \case
        EAssign _ _ -> True
        ESeq es | not (null es) -> defines (last es)
        _ -> False

{- | Run a whole script. Gives what it printed and the session it leaves, or
the line and the error where it stopped.
-}
runScript :: StoreApi -> Env -> Text -> IO (Either (Int, EvalError) ([Text], Env))
runScript store env0 src = go env0 [] (statements src)
  where
    go env out [] = pure (Right (reverse out, env))
    go env out ((line, stmt) : rest) =
        runStatement store env stmt >>= \case
            Left e -> pure (Left (line, e))
            Right (shown, env') -> go env' (maybe out (\v -> displayValue 30 v : out) shown) rest

-- | A value as text, cut to at most @n@ rows or items with a note of the full size.
displayValue :: Int -> Value -> Text
displayValue n v = case v of
    VTable t
        | tableRows t > n -> renderValue (VTable (tableGather t (U.enumFromN 0 n))) <> "\n… " <> commas (tableRows t) <> " rows"
    VVec c
        | colLen c > n -> renderValue (VVec (colSlice 0 n c)) <> " … " <> commas (colLen c) <> " items"
    VList xs
        | length xs > n -> renderValue (mkList (take n (items v))) <> " … " <> commas (length xs) <> " items"
    VText t -> t
    _ -> renderValue v
  where
    commas k = T.intercalate "," (reverse (map T.reverse (T.chunksOf 3 (T.reverse (T.pack (show k))))))

-- | One line of a conformance file that did not hold.
data Failure = Failure {failLine :: Int, failText :: Text, failWhy :: Text}
    deriving (Eq, Show)

{- | Check a conformance file: the language's definition as tests.

@expression => expected@ holds when both sides give matching values, or,
written @=> !kind@, when the expression fails with that kind of error. A
line without @=>@ is run for its effect. A line starting with @#@ and a
title begins a section with a fresh session; blank lines, other @#@ lines
and notes starting with @/ @ are skipped. Gives the number of checks made and the lines that failed.
-}
checkConformance :: StoreApi -> Text -> IO (Int, [Failure])
checkConformance store src = do
    (n, failures, _) <- checkConformanceTimed store src
    pure (n, failures)

-- | The same, and also how many milliseconds each check took, with its line.
checkConformanceTimed :: StoreApi -> Text -> IO (Int, [Failure], [(Int, Text, Double)])
checkConformanceTimed store src = do
    timings <- newIORef []
    let timed num line act = do
            t0 <- getCurrentTime
            r <- act
            t1 <- getCurrentTime
            modifyIORef' timings ((num, line, realToFrac (diffUTCTime t1 t0) * 1000) :)
            pure r
    (n, failures) <- checkWith timed store src
    spent <- reverse <$> readIORef timings
    pure (n, failures, spent)

checkWith :: (Int -> Text -> IO (Maybe Text) -> IO (Maybe Text)) -> StoreApi -> Text -> IO (Int, [Failure])
checkWith timed store src = go baseEnv 0 [] (zip [1 ..] (T.lines src))
  where
    go _ n bad [] = pure (n, reverse bad)
    go env n bad ((num, raw) : rest)
        | T.null line = go env n bad rest
        -- a note inside a section, as in a script: it does not start a new one
        | line == "/" || "/ " `T.isPrefixOf` line = go env n bad rest
        | "#" `T.isPrefixOf` line = go (if sectionStart then baseEnv else env) n bad rest
        | otherwise = case T.breakOnEnd " => " (raw <> " ") of
            (lhs, want)
                | not (T.null lhs) -> do
                    let expr = T.dropEnd 4 lhs
                    outcome <- timed num line (check env expr (T.strip want))
                    go env (n + 1) (maybe bad (\why -> Failure num line why : bad) outcome) rest
            _ ->
                runText store farDeadline env line >>= \case
                    Right (_, env') -> go env' n bad rest
                    Left e -> go env n (Failure num line ("did not run: " <> renderError e) : bad) rest
      where
        line = T.strip raw
        -- a heading is "# " and a title on a line that follows a blank line or starts the file
        sectionStart = "# " `T.isPrefixOf` line && not (commentBlock num)
    -- lines of the opening explanation are comments, not headings: a heading is followed by a non-comment line
    commentBlock num = case drop num (T.lines src) of
        (next : _) -> "#" `T.isPrefixOf` T.strip next
        [] -> True
    check env expr want = do
        got <- runText store farDeadline env expr
        case (T.stripPrefix "!" want, got) of
            (Just kind, Left e)
                | kindName (errKind e) == kind -> pure Nothing
                | otherwise -> pure (Just ("failed with " <> kindName (errKind e) <> ", not " <> kind))
            (Just kind, Right (v, _)) -> pure (Just ("gave " <> displayValue 8 v <> " where a " <> kind <> " error was expected"))
            (Nothing, Left e) -> pure (Just (renderError e))
            (Nothing, Right (v, _)) ->
                runText store farDeadline env want >>= \case
                    Left e -> pure (Just ("the expected side did not run: " <> renderError e))
                    Right (w, _)
                        | matchValue v w -> pure Nothing
                        | otherwise -> pure (Just ("gave " <> displayValue 8 v <> ", expected " <> displayValue 8 w))
