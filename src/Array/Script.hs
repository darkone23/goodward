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
    LineRole (..),
    logicalLines,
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
statements = logicalLines role " " "\n" . zip [1 ..] . T.lines
  where
    role line
        | T.null (T.strip line) = SkipLine
        | isComment line = SkipLine
        | otherwise = CodeLine
    isComment line = let s = T.stripStart line in s == "/" || "/ " `T.isPrefixOf` s

-- | What a physical line is to 'logicalLines'.
data LineRole
    = -- | a blank or a note: dropped, and does not close an open line
      SkipLine
    | -- | prose, a heading or a gate: kept alone, and closes any open line
      StandaloneLine
    | -- | an expression or field line
      CodeLine
    deriving (Eq, Show)

{- | Join physical lines into logical lines, each with the number of its first
physical line.

A code line continues the previous code line when it starts with white space,
or while it has an unclosed @()@, @[]@, @{}@ or double-quoted string,
whatever the indentation of the next line. Delimiters inside double-quoted
strings and escaped quotes are ignored. Continuation lines are stripped;
@indentSep@ and @delimSep@ sit before them for the two reasons. Standalone
lines are left as they are and end any open code line; skipped lines vanish
without closing one.
-}
logicalLines ::
    (Text -> LineRole) ->
    Text ->
    Text ->
    [(Int, Text)] ->
    [(Int, Text)]
logicalLines classify indentSep delimSep = finish . foldl' step ([], Nothing)
  where
    step (done, pending) (n, raw) = case classify raw of
        SkipLine -> (done, pending)
        StandaloneLine ->
            let done' = closePending pending done
             in ((n, raw) : done', Nothing)
        CodeLine ->
            let stripped = T.strip raw
             in case pending of
                    Nothing -> (done, Just (n, stripped, scanLine emptyScan stripped))
                    Just (start, src, st)
                        | startsIndented raw ->
                            let src' = src <> indentSep <> stripped
                                st' = scanLine st (indentSep <> stripped)
                             in (done, Just (start, src', st'))
                        | openScan st ->
                            let src' = src <> delimSep <> stripped
                                st' = scanLine st (delimSep <> stripped)
                             in (done, Just (start, src', st'))
                        | otherwise ->
                            (closePending pending done, Just (n, stripped, scanLine emptyScan stripped))
    finish (done, pending) = reverse (closePending pending done)
    closePending Nothing done = done
    closePending (Just (start, src, _)) done = (start, src) : done
    startsIndented line = maybe False (isSpace . fst) (T.uncons line)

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

{- | Split a check line at the first @ => @ outside a double-quoted string.
Escaped quotes inside a string do not end it; an arrow inside a string is
just text.
-}
splitArrow :: Text -> Maybe (Text, Text)
splitArrow text = go 0 False
  where
    n = T.length text
    go i inStr
        | i >= n = Nothing
        | c == '"' = go (i + 1) (not inStr)
        | inStr && c == '\\' && i + 1 < n = go (i + 2) inStr
        | not inStr && i + 3 < n && T.take 4 (T.drop i text) == " => " = Just (T.take i text, T.drop (i + 4) text)
        | otherwise = go (i + 1) inStr
      where
        c = T.index text i

checkWith :: (Int -> Text -> IO (Maybe Text) -> IO (Maybe Text)) -> StoreApi -> Text -> IO (Int, [Failure])
checkWith timed store src = go baseEnv 0 [] (logicalLines role " " " " (zip [1 ..] (T.lines src)))
  where
    role raw
        | T.null line = SkipLine
        | isNote line = SkipLine
        | "#" `T.isPrefixOf` line = StandaloneLine
        | otherwise = CodeLine
      where
        line = T.strip raw
    isNote line = line == "/" || "/ " `T.isPrefixOf` line
    go _ n bad [] = pure (n, reverse bad)
    go env n bad ((num, text) : rest)
        | "#" `T.isPrefixOf` line = go (if sectionStart then baseEnv else env) n bad rest
        | otherwise = case splitArrow (text <> " ") of
            Just (lhs, want) -> do
                outcome <- timed num line (check env lhs (T.strip want))
                go env (n + 1) (maybe bad (\why -> Failure num line why : bad) outcome) rest
            Nothing ->
                runText store farDeadline env line >>= \case
                    Right (_, env') -> go env' n bad rest
                    Left e -> go env n (Failure num line ("did not run: " <> renderError e) : bad) rest
      where
        line = T.strip text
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
