{-# LANGUAGE TemplateHaskell #-}

{- | The lesson-file format: guide lessons as plain text, so a lesson can
be written, read and checked without touching Haskell.

One file holds any number of lessons; every line has one role:

> # 7: A series of integers     a lesson — number, colon, title
> blurb: ...                    the lesson's blurb, once, before its frames
> companion: learner.txt §3     optional link to the long companion section
> ## 3: The hailstone           a frame — number, colon, title
> > A paragraph of prose.       a body paragraph (backticks make code)
> given: x: 5 1 4 2             a setup statement, in order
> open: sums x                  the line the box opens with (required)
> task: ...                     what the learner is asked to make
> want: 0 1 3 ...               the value to check for, as an expression
> answer: sums x                a reference expression
> hint: ...                     offered on a miss
> notice: ...                   what to notice on a hit
> mayfail: 1b                   the opening line is meant to fail

Blank lines are ignored; anything else fails the parse at the line it sits
on. A lesson file is not a check file: @#@ starts a lesson here, and
definitions do not travel between frames — write what the frame needs as
@given:@ lines.
-}
module Web.LessonFile (
    RawLesson (..),
    RawFrame (..),
    parseLessons,
    LessonFailure (..),
    LessonSummary (..),
    checkLessons,
    renderLessonFailure,
    lessonSources,
    fileRaw,
) where

import Array.Error (EvalError, renderError)
import Array.Lang (Env, baseEnv, farDeadline, runText)
import Array.Script (LineRole (..), displayValue, logicalLines)
import Array.Store.Api (StoreApi)
import Array.Value (Value, matchValue)
import Data.Char (isDigit)
import Data.FileEmbed (embedFile)
import Data.Maybe (maybeToList)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Text.Read (readMaybe)

{- | A frame as the file writes it: everything the Guide's 'Web.Guide.Frame'
needs, with the numbers still as they were written.
-}
data RawFrame = RawFrame
    { rfNo :: Int
    , rfTitle :: Text
    , rfBody :: [Text]
    , rfGiven :: [Text]
    , rfOpen :: Text
    , rfTask :: Maybe Text
    , rfWant :: Maybe Text
    , rfAnswer :: Maybe Text
    , rfHint :: Maybe Text
    , rfNotice :: Maybe Text
    , rfMayFail :: Bool
    }
    deriving (Eq, Show)

-- | A lesson as the file writes it.
data RawLesson = RawLesson
    { rlNo :: Int
    , rlTitle :: Text
    , rlBlurb :: Text
    , rlCompanion :: Maybe Text
    -- ^ a @file.txt §section@ link to the long companion section, if any
    , rlFrames :: [RawFrame]
    }
    deriving (Eq, Show)

{- | Parse a lesson file. The left carries the line the trouble sits on and
the reason, so a mistake says where it is.
-}
parseLessons :: Text -> Either (Int, Text) [RawLesson]
parseLessons src =
    let ls = logicalLines role " " " " (zip [1 ..] (T.lines src))
     in do
            st <- foldl' step (Right (St [] Nothing Nothing)) ls
            st' <- closeFrame st
            done <- closeLesson st'
            pure (reverse (stLessons done))
  where
    role line
        | T.null (T.strip line) = SkipLine
        | otherwise = CodeLine
    step :: Either (Int, Text) St -> (Int, Text) -> Either (Int, Text) St
    step (Left e) _ = Left e
    step (Right st) (n, line)
        | T.null (T.strip line) = Right st
        | otherwise = dispatch st n (T.stripStart line)

-- Parser state ----------------------------------------------------------------

data St = St
    { stLessons :: [RawLesson]
    -- ^ finished lessons, newest first
    , stLesson :: Maybe PLesson
    , stFrame :: Maybe PFrame
    }

data PLesson = PLesson
    { plLine :: Int
    , plNo :: Int
    , plTitle :: Text
    , plBlurb :: Maybe Text
    , plCompanion :: Maybe Text
    , plFrames :: [RawFrame]
    }

data PFrame = PFrame
    { pfLine :: Int
    , pfNo :: Int
    , pfTitle :: Text
    , pfBody :: [Text]
    , pfGiven :: [Text]
    , pfOpen :: Maybe Text
    , pfTask :: Maybe Text
    , pfWant :: Maybe Text
    , pfAnswer :: Maybe Text
    , pfHint :: Maybe Text
    , pfNotice :: Maybe Text
    , pfMayFail :: Bool
    }

dispatch :: St -> Int -> Text -> Either (Int, Text) St
dispatch st n line
    -- the frame header is checked first: `## ` also starts with `# `
    | Just rest <- T.stripPrefix "## " line = case numTitle n rest of
        Left e -> Left e
        Right (no, title) ->
            closeFrame st >>= \s ->
                Right s{stFrame = Just (freshFrame n no title)}
    | Just rest <- T.stripPrefix "# " line = case numTitle n rest of
        Left e -> Left e
        Right (no, title) ->
            closeFrame st
                >>= closeLesson
                >>= \s -> Right s{stLesson = Just (freshLesson n no title)}
    | Just para <- T.stripPrefix "> " line = case stFrame st of
        Nothing -> Left (n, "prose before the first frame — start a frame with `## 1: A title`")
        Just pf -> Right st{stFrame = Just pf{pfBody = pfBody pf <> [para]}}
    | otherwise = case fieldOf line of
        Nothing -> Left (n, unknown line)
        Just (name, value)
            | name == "blurb" -> case stLesson st of
                Nothing -> Left (n, "the blurb needs a lesson above it")
                Just pl -> case plBlurb pl of
                    Just _ -> Left (n, "blurb: set twice")
                    Nothing -> Right st{stLesson = Just pl{plBlurb = Just value}}
            | T.null value -> Left (n, name <> ": needs a value")
            | name == "companion" -> case stLesson st of
                Nothing -> Left (n, "the companion link needs a lesson above it")
                Just pl -> case plCompanion pl of
                    Just _ -> Left (n, "companion: set twice")
                    Nothing -> Right st{stLesson = Just pl{plCompanion = Just value}}
            | name == "given" -> case stFrame st of
                Nothing -> Left (n, "a field before the first frame — start a frame with `## 1: A title`")
                Just pf -> Right st{stFrame = Just pf{pfGiven = pfGiven pf <> [value]}}
            | otherwise -> case stFrame st of
                Nothing -> Left (n, "a field before the first frame — start a frame with `## 1: A title`")
                Just pf -> fmap (\pf' -> st{stFrame = Just pf'}) (setField n name value pf)

{- | A field that sits on a frame once: open, task, want, answer, hint,
notice, mayfail.
-}
setField :: Int -> Text -> Text -> PFrame -> Either (Int, Text) PFrame
setField n name value pf = case name of
    "open" -> once pfOpen (\v -> pf{pfOpen = Just v})
    "task" -> once pfTask (\v -> pf{pfTask = Just v})
    "want" -> once pfWant (\v -> pf{pfWant = Just v})
    "answer" -> once pfAnswer (\v -> pf{pfAnswer = Just v})
    "hint" -> once pfHint (\v -> pf{pfHint = Just v})
    "notice" -> once pfNotice (\v -> pf{pfNotice = Just v})
    "mayfail" -> case value of
        "1b" -> Right pf{pfMayFail = True}
        "0b" -> Right pf{pfMayFail = False}
        _ -> Left (n, "mayfail: is 1b or 0b")
    _ -> Left (n, unknown (name <> ": " <> value))
  where
    once get set' = case get pf of
        Just _ -> Left (n, name <> ": set twice in frame " <> T.pack (show (pfNo pf)))
        Nothing -> Right (set' value)

{- | Close the open frame, if there is one. A frame without an @open:@ line
is a frame that opens on nothing; say so where the frame began.
-}
closeFrame :: St -> Either (Int, Text) St
closeFrame st = case stFrame st of
    Nothing -> Right st
    Just pf -> case pfOpen pf of
        Nothing ->
            Left
                ( pfLine pf
                , "frame " <> T.pack (show (pfNo pf)) <> " (" <> pfTitle pf <> ") has no open:"
                )
        Just open -> case stLesson st of
            Nothing -> Left (pfLine pf, "a frame with no lesson above it")
            Just pl ->
                Right
                    st
                        { stFrame = Nothing
                        , stLesson = Just pl{plFrames = plFrames pl <> [buildFrame pf open]}
                        }

{- | Close the open lesson, if there is one. A lesson needs a blurb and at
least one frame.
-}
closeLesson :: St -> Either (Int, Text) St
closeLesson st = case stLesson st of
    Nothing -> Right st
    Just pl -> case plBlurb pl of
        Nothing -> Left (plLine pl, "lesson " <> T.pack (show (plNo pl)) <> " has no blurb:")
        Just blurb -> case plFrames pl of
            [] -> Left (plLine pl, "lesson " <> T.pack (show (plNo pl)) <> " has no frames")
            fs ->
                Right
                    st
                        { stLesson = Nothing
                        , stLessons = RawLesson (plNo pl) (plTitle pl) blurb (plCompanion pl) fs : stLessons st
                        }

buildFrame :: PFrame -> Text -> RawFrame
buildFrame pf open =
    RawFrame
        { rfNo = pfNo pf
        , rfTitle = pfTitle pf
        , rfBody = pfBody pf
        , rfGiven = pfGiven pf
        , rfOpen = open
        , rfTask = pfTask pf
        , rfWant = pfWant pf
        , rfAnswer = pfAnswer pf
        , rfHint = pfHint pf
        , rfNotice = pfNotice pf
        , rfMayFail = pfMayFail pf
        }

freshFrame :: Int -> Int -> Text -> PFrame
freshFrame n no title =
    PFrame
        { pfLine = n
        , pfNo = no
        , pfTitle = title
        , pfBody = []
        , pfGiven = []
        , pfOpen = Nothing
        , pfTask = Nothing
        , pfWant = Nothing
        , pfAnswer = Nothing
        , pfHint = Nothing
        , pfNotice = Nothing
        , pfMayFail = False
        }

freshLesson :: Int -> Int -> Text -> PLesson
freshLesson n no title =
    PLesson{plLine = n, plNo = no, plTitle = title, plBlurb = Nothing, plCompanion = Nothing, plFrames = []}

-- Line shapes -----------------------------------------------------------------

-- | @7: A series of integers@ — a number, a colon, a title.
numTitle :: Int -> Text -> Either (Int, Text) (Int, Text)
numTitle n t = case T.span isDigit (T.stripStart t) of
    (ds, rest)
        | T.null ds -> Left (n, "a header carries a number: `# 7: A title`")
        | otherwise -> case T.uncons rest of
            Just (':', r)
                | not (T.null (T.stripStart r)) ->
                    case readMaybe (T.unpack ds) of
                        Just no -> Right (no, T.stripStart r)
                        Nothing -> Left (n, "the header number is too large")
            _ -> Left (n, "a header is `# 7: A title` — number, colon, title")

-- | @open: sums x@ — a field name, a colon, the rest of the line.
fieldOf :: Text -> Maybe (Text, Text)
fieldOf line = case T.breakOn ":" line of
    (name, rest)
        | T.null name -> Nothing
        | otherwise -> case T.uncons rest of
            Just (':', v) -> Just (T.strip name, T.strip v)
            _ -> Nothing

-- | What the parser can make of a line it does not understand.
unknown :: Text -> Text
unknown line =
    "unknown marker: a lesson file line starts with #, ##, >, or a field —"
        <> " blurb, companion, given, open, task, want, answer, hint, notice, mayfail"
        <> " — got: "
        <> T.take 40 line

-- The shipped files -------------------------------------------------------------

{- | The guide lesson files, built into the program the way the page's
assets are. Add a file here and it teaches.
-}
lessonSources :: [(Text, Text)]
lessonSources =
    [
        ( "rule-of-the-room.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/rule-of-the-room.txt") of
            Left why -> error ("examples/guide/rule-of-the-room.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "whole-arrays.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/whole-arrays.txt") of
            Left why -> error ("examples/guide/whole-arrays.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "your-own-words.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/your-own-words.txt") of
            Left why -> error ("examples/guide/your-own-words.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "questions-to-a-table.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/questions-to-a-table.txt") of
            Left why -> error ("examples/guide/questions-to-a-table.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "slopes-and-a-model.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/slopes-and-a-model.txt") of
            Left why -> error ("examples/guide/slopes-and-a-model.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "wrong-turns.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/wrong-turns.txt") of
            Left why -> error ("examples/guide/wrong-turns.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "series.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/series.txt") of
            Left why -> error ("examples/guide/series.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "functions.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/functions.txt") of
            Left why -> error ("examples/guide/functions.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "derivatives.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/derivatives.txt") of
            Left why -> error ("examples/guide/derivatives.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "sine.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/sine.txt") of
            Left why -> error ("examples/guide/sine.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "your-own-data.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/your-own-data.txt") of
            Left why -> error ("examples/guide/your-own-data.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "series-sequel.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/series-sequel.txt") of
            Left why -> error ("examples/guide/series-sequel.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "complex.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/complex.txt") of
            Left why -> error ("examples/guide/complex.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "escape-time.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/escape-time.txt") of
            Left why -> error ("examples/guide/escape-time.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "the-loss.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/the-loss.txt") of
            Left why -> error ("examples/guide/the-loss.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "reading-a-chart.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/reading-a-chart.txt") of
            Left why -> error ("examples/guide/reading-a-chart.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ,
        ( "groups-and-joins.txt"
        , case TE.decodeUtf8' $(embedFile "examples/guide/groups-and-joins.txt") of
            Left why -> error ("examples/guide/groups-and-joins.txt is not valid UTF-8: " <> show why)
            Right t -> t
        )
    ]

{- | Every file's lessons, parsed once. A malformed file stops the program
here, naming the file, the line and the reason — a lesson that cannot be
read should not be half-taught.
-}
fileRaw :: [RawLesson]
fileRaw = concatMap load lessonSources
  where
    load (path, src) = case parseLessons src of
        Left (n, why) ->
            error
                ( "guide lesson file examples/guide/"
                    <> T.unpack path
                    <> ", line "
                    <> show n
                    <> ": "
                    <> T.unpack why
                )
        Right ls -> ls

-- Checking a lesson file ------------------------------------------------------

{- | One thing wrong with a lesson file: a parse error (with its line) or a
frame whose setup, opening line, want or answer did not hold.
-}
data LessonFailure = LessonFailure
    { lfFile :: FilePath
    , lfLine :: Maybe Int
    , lfLesson :: Maybe Int
    , lfFrame :: Maybe Int
    , lfTitle :: Maybe Text
    , lfWhy :: Text
    }
    deriving (Eq, Show)

-- | What checking a file found: how much was checked and what failed.
data LessonSummary = LessonSummary
    { lsLessons :: Int
    , lsFrames :: Int
    , lsFailures :: [LessonFailure]
    }
    deriving (Eq, Show)

{- | A failure as the author reads it: @FILE:LINE: reason@ for a parse error,
@FILE: lesson L frame F (title): reason@ for a frame.
-}
renderLessonFailure :: LessonFailure -> Text
renderLessonFailure f = T.pack (lfFile f) <> place <> ": " <> lfWhy f
  where
    place = case (lfLine f, lfLesson f, lfFrame f, lfTitle f) of
        (Just n, _, _, _) -> ":" <> tshow n
        (_, Just l, Just fr, Just title) ->
            " lesson " <> tshow l <> " frame " <> tshow fr <> " (" <> title <> ")"
        (_, Just l, Just fr, Nothing) ->
            " lesson " <> tshow l <> " frame " <> tshow fr
        (_, Just l, _, _) -> " lesson " <> tshow l
        _ -> ""
    tshow = T.pack . show

{- | Check a lesson file the way the test suite checks every Guide frame:
parse it, then run each frame's @given:@ lines, opening line, @want:@ and
reference @answer:@ in a fresh session. Gives the counts and every failure.
-}
checkLessons :: StoreApi -> FilePath -> Text -> IO LessonSummary
checkLessons store file src = case parseLessons src of
    Left (n, why) ->
        pure
            ( LessonSummary
                0
                0
                [LessonFailure file (Just n) Nothing Nothing Nothing why]
            )
    Right ls -> do
        failures <- concat <$> mapM (checkLesson store file) ls
        pure
            LessonSummary
                { lsLessons = length ls
                , lsFrames = sum (map (length . rlFrames) ls)
                , lsFailures = failures
                }

checkLesson :: StoreApi -> FilePath -> RawLesson -> IO [LessonFailure]
checkLesson store file rl =
    concat <$> mapM (checkFrame store file rl) (rlFrames rl)

checkFrame :: StoreApi -> FilePath -> RawLesson -> RawFrame -> IO [LessonFailure]
checkFrame store file rl rf = do
    setup <- runSetup store (rfGiven rf)
    case setup of
        Left why -> pure (failHere [why])
        Right env -> do
            opened <- runIn store env (rfOpen rf)
            let openFailure = case opened of
                    Left e
                        | not (rfMayFail rf) ->
                            Just ("open `" <> rfOpen rf <> "` failed: " <> renderError e)
                    _ -> Nothing
            wantOutcome <- case rfWant rf of
                Nothing -> pure Nothing
                Just w ->
                    runIn store env w >>= \case
                        Left e -> pure (Just (Left ("want `" <> w <> "` failed: " <> renderError e)))
                        Right v -> pure (Just (Right (v, w)))
            answerFailures <- case (rfWant rf, rfAnswer rf) of
                (Nothing, Just _) ->
                    pure ["answer: is set but want: is not — there is nothing to check it against"]
                (Nothing, Nothing) -> pure []
                (Just _, Just a) -> case wantOutcome of
                    Just (Left _) -> pure []
                    Just (Right (wv, wsrc)) ->
                        runIn store env a >>= \case
                            Left e -> pure ["answer `" <> a <> "` failed: " <> renderError e]
                            Right av
                                | matchValue av wv -> pure []
                                | otherwise ->
                                    pure
                                        [ "answer `"
                                            <> a
                                            <> "` gave "
                                            <> displayValue 8 av
                                            <> ", wanted "
                                            <> displayValue 8 wv
                                            <> " (want `"
                                            <> wsrc
                                            <> "`)"
                                        ]
                    Nothing -> pure []
                (Just w, Nothing) -> case wantOutcome of
                    Just (Left _) -> pure []
                    Just (Right (wv, wsrc)) -> case opened of
                        Left e ->
                            pure
                                [ "open `"
                                    <> rfOpen rf
                                    <> "` failed, so want `"
                                    <> w
                                    <> "` ("
                                    <> wsrc
                                    <> ") could not be checked: "
                                    <> renderError e
                                ]
                        Right ov
                            | matchValue ov wv -> pure []
                            | otherwise ->
                                pure
                                    [ "open `"
                                        <> rfOpen rf
                                        <> "` gave "
                                        <> displayValue 8 ov
                                        <> ", wanted "
                                        <> displayValue 8 wv
                                        <> " (want `"
                                        <> wsrc
                                        <> "`)"
                                    ]
                    Nothing -> pure []
            let wantFailures = case wantOutcome of
                    Just (Left why) -> [why]
                    _ -> []
            pure (failHere (maybeToList openFailure <> wantFailures <> answerFailures))
  where
    failHere whys =
        [ LessonFailure
            { lfFile = file
            , lfLine = Nothing
            , lfLesson = Just (rlNo rl)
            , lfFrame = Just (rfNo rf)
            , lfTitle = Just (rfTitle rf)
            , lfWhy = why
            }
        | why <- whys
        ]

runSetup :: StoreApi -> [Text] -> IO (Either Text Env)
runSetup store = go baseEnv
  where
    go env [] = pure (Right env)
    go env (s : rest) =
        runText store farDeadline env s >>= \case
            Left e -> pure (Left ("given `" <> s <> "` failed: " <> renderError e))
            Right (_, env') -> go env' rest

runIn :: StoreApi -> Env -> Text -> IO (Either EvalError Value)
runIn store env expr = fmap fst <$> runText store farDeadline env expr
