{- | The Guide: a primer you can type in. Each lesson is a handful of small
frames: a line, an explanation, the real evaluator's answer, and a link
to the next frame.
-}
module Web.Guide (
    Lesson (..),
    Frame (..),
    lessons,
    findLesson,
    findFrame,
    nextFrame,
    prevFrame,
    firstFrame,
    firstUnsolved,
    nextUnsolved,
    frameHref,
    lessonHref,
    guideView,
    guideResult,
    loadGuideProgress,
    recordGuideFrame,
    resetGuideProgress,
) where

import Array.Error (EvalError)
import Array.Store.DuckDB (Param (..), StoreHandle, queryTable, runSql)
import Array.Types (Column (..), Table (..))
import Array.Value (Value, matchValue)
import Control.Monad (forM_, unless, when)
import Data.Int (Int64)
import Data.List (nub)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust, isNothing, listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Vector.Unboxed qualified as U
import Lucid
import Lucid.Base (makeAttributes)
import Network.HTTP.Types (urlEncode)
import Web.LessonFile (RawFrame (..), RawLesson (..), fileRaw)
import Web.Render (renderErrorCard, renderResult)

data Lesson = Lesson
    { leTitle :: Text
    , leBlurb :: Text
    , leNo :: Int
    , leFrames :: [Frame]
    }

data Frame = Frame
    { frNo :: Int
    , frTitle :: Text
    , frBody :: [Text]
    -- ^ paragraphs, with @`code`@ spans
    , frSetup :: [Text]
    -- ^ lines defined before the expression, shown as Given
    , frExpr :: Text
    -- ^ the line the box opens with
    , frGoal :: Maybe Text
    -- ^ what the learner is asked to make, when it is a task
    , frExpected :: Maybe Text
    -- ^ the value to check for, as an expression; Nothing means explore
    , frAnswer :: Maybe Text
    -- ^ a reference expression that gives the expected value
    , frHint :: Maybe Text
    , frNotice :: Maybe Text
    -- ^ what to notice after it runs
    , frMayFail :: Bool
    {- ^ the line it opens with is meant to fail — a wrong turn, met on
    purpose; the loop test forgives its error and still checks its answer
    -}
    }

{- | The course, in order: the lessons written in Haskell, then the lessons
written as text files and parsed at startup. Lesson and frame numbers
must be unique across both — the page, the checks and the progress table
all address a frame by its numbers — so a collision stops the program
rather than quietly shadowing a lesson.
-}
lessons :: [Lesson]
lessons
    | unique (map leNo allLessons) && unique [(leNo l, frNo f) | l <- allLessons, f <- leFrames l] =
        allLessons
    | otherwise = error "guide lessons: lesson and frame numbers must be unique"
  where
    allLessons = codeLessons <> fileLessons
    unique xs = length (nub xs) == length xs

-- | The lessons from the text files, converted into the page's types.
fileLessons :: [Lesson]
fileLessons = map fromRaw fileRaw

fromRaw :: RawLesson -> Lesson
fromRaw rl =
    Lesson
        { leNo = rlNo rl
        , leTitle = rlTitle rl
        , leBlurb = rlBlurb rl
        , leFrames = map fromFrame (rlFrames rl)
        }

fromFrame :: RawFrame -> Frame
fromFrame rf =
    Frame
        { frNo = rfNo rf
        , frTitle = rfTitle rf
        , frBody = rfBody rf
        , frSetup = rfGiven rf
        , frExpr = rfOpen rf
        , frGoal = rfTask rf
        , frExpected = rfWant rf
        , frAnswer = rfAnswer rf
        , frHint = rfHint rf
        , frNotice = rfNotice rf
        , frMayFail = rfMayFail rf
        }

codeLessons :: [Lesson]
codeLessons =
    [ Lesson
        "The rule of the room"
        "Everything is read right to left, and there is no precedence. Three small frames."
        1
        [ (blank 1 "No precedence" ["Run the line. `2*3+4` is not 20: the addition happens first, then the multiplication."])
            { frExpr = "2*3+4"
            , frExpected = Just "14"
            , frAnswer = Just "2*3+4"
            , frHint = Just "Read from the right: 3+4 is 7, then 2*7."
            , frNotice = Just "The rightmost verb acts first: `3+4` becomes 7, then `2*7` gives 14."
            }
        , (blank 2 "Parentheses make the order" ["Parentheses are the only precedence there is. Make 10 from this line by adding parentheses."])
            { frExpr = "2*3+4"
            , frGoal = Just "Make 10 by adding parentheses."
            , frExpected = Just "10"
            , frAnswer = Just "(2*3)+4"
            , frHint = Just "Wrap the 2*3 so it happens first."
            , frNotice = Just "`(2*3)+4` is 6+4=10. Without parentheses the rule of the room gives 14."
            }
        , (blank 3 "A word takes its whole right side" ["`%` alone is reciprocal. So what is `%2+2`?"])
            { frExpr = "%2+2"
            , frGoal = Just "Make the reciprocal of 4."
            , frExpected = Just "0.25"
            , frAnswer = Just "%2+2"
            , frHint = Just "The reciprocal takes the whole expression to its right, so it is 1 divided by (2+2)."
            , frNotice = Just "`%2+2` is `%(2+2)`, not `(%2)+2`. Wrap the part a verb should not swallow."
            }
        ]
    , Lesson
        "Whole arrays at a time"
        "A number meets a whole vector, and one stroke folds a verb across it."
        2
        [ (blank 1 "A number reaches every item" ["Run `1 2 3+10`. One verb works on the whole list at once."])
            { frExpr = "1 2 3+10"
            , frExpected = Just "11 12 13"
            , frAnswer = Just "1 2 3+10"
            , frHint = Just "The 10 is added to each item, not to the list as a whole."
            , frNotice = Just "Try `1 2 3*2` or `10-1 2 3`; the same scalar extension works both ways."
            }
        , (blank 2 "Counting up with til" ["`til 10` is 0 through 9. Make the numbers 1 to 10."])
            { frExpr = "1+til 10"
            , frGoal = Just "Make 1 2 3 4 5 6 7 8 9 10."
            , frExpected = Just "1 2 3 4 5 6 7 8 9 10"
            , frAnswer = Just "1+til 10"
            , frHint = Just "`til 10` starts at 0; `1+` adds one to every item."
            , frNotice = Just "The fencepost is visible: `til 10` has ten items, 0 through 9."
            }
        , (blank 3 "Put a verb between every item" ["`+/` puts `+` between every item of the list. Add up 1 to 100."])
            { frExpr = "+/1+til 100"
            , frGoal = Just "Add up the numbers 1 to 100."
            , frExpected = Just "5050"
            , frAnswer = Just "+/1+til 100"
            , frHint = Just "The `/` adverb turns `+` into a fold."
            , frNotice = Just "One stroke turns a verb into a fold. There is no loop to write."
            }
        , (blank 4 "The other stroke keeps every step" ["`+\\` is a scan: like the fold, but it keeps every running total. Run it and watch the chart."])
            { frExpr = "+\\1+til 10"
            , frExpected = Just "1 3 6 10 15 21 28 36 45 55"
            , frAnswer = Just "+\\1+til 10"
            , frHint = Just "Swap the `/` for a `\\`."
            , frNotice = Just "Slash folds to one answer; backslash keeps the path. That is the totals against the walk."
            }
        , (blank 5 "Ask which items pass" ["`x>3` gives a true-or-false for every item of x. `where` turns the trues into positions, and `@` picks those positions."])
            { frSetup = ["x: 5 1 4 2 9 3"]
            , frExpr = "x>3"
            , frGoal = Just "Keep the items of x greater than 3."
            , frExpected = Just "5 4 9"
            , frAnswer = Just "x@where x>3"
            , frHint = Just "Use `where` on the comparison and `@` to pick the positions from x."
            , frNotice = Just "`where` gives positions, not values. `x@where x>3` names them."
            }
        , (blank 6 "Make your own verb" ["Curly brackets make a function of x. The adverb `'` applies a function to each item of a list."])
            { frExpr = "{x*x}'1+til 5"
            , frGoal = Just "Square each of the numbers 1 to 5."
            , frExpected = Just "1 4 9 16 25"
            , frAnswer = Just "{x*x}'1+til 5"
            , frHint = Just "The body is `x*x`; the `'` maps it over the list."
            , frNotice = Just "Try `{x+1}'1+til 5`: the same shape does a different job."
            }
        ]
    , Lesson
        "Your own words, and repetition"
        "Name a function, repeat a step, and seed a simulation so it runs the same way twice."
        3
        [ (blank 1 "A function with a name" ["A definition keeps a value under a name. Here `sq` is the square function; use it."])
            { frSetup = ["sq: {x*x}"]
            , frExpr = "sq 12"
            , frGoal = Just "Call sq on 12."
            , frExpected = Just "144"
            , frAnswer = Just "sq 12"
            , frHint = Just "Write `sq 12` in the box."
            , frNotice = Just "A named function is used like a word. To map it over a list, use `sq'1+til 5`."
            }
        , (blank 2 "Repeat a step" ["Under `/`, a one-argument function repeats. Under `\\`, every value along the way is kept."])
            { frExpr = "{x*2}\\[5;1]"
            , frGoal = Just "Double five times, keeping every step, starting from 1."
            , frExpected = Just "1 2 4 8 16 32"
            , frAnswer = Just "{x*2}\\[5;1]"
            , frHint = Just "The `5` is the number of times and the `1` is the start."
            , frNotice = Just "Change 5 to 10: the same line keeps a longer trail."
            }
        , (blank 3 "A seeded simulation" ["Random numbers come from a visible seed, so the same simulation can be rerun exactly. Run this four-item draw."])
            { frExpr = "rand[7;4]"
            , frNotice = Just "Change the seed 7 to 8 and run again; put 7 back and the same four numbers return."
            }
        , (blank 4 "Walk downhill" ["`grad[f;x]` gives the slope of f at x. Each step moves against the slope. Run fifty steps on `x*x` from 1 1."])
            { frExpr = "{x-0.01*grad[{+/x*x};x]}/[50;1.0 1.0]"
            , frNotice = Just "The answer is where the walk ended — each coordinate scaled by 0.98, fifty times over. Run it as a scan (`\\` for `/`) and the chart draws the whole walk."
            }
        ]
    , Lesson
        "Questions to a table"
        "A table is a value; `select` names the columns, `where` narrows the rows, and `by` groups."
        4
        [ (blank 1 "A table is a value" ["`trades` holds a million rows. `count` asks how many."])
            { frExpr = "count trades"
            , frGoal = Just "Count the rows of trades."
            , frExpected = Just "1000000"
            , frAnswer = Just "count trades"
            , frHint = Just "Write `count trades`."
            , frNotice = Just "The count is the number of rows, whether the table has four columns or forty."
            }
        , (blank 2 "Ask for one day" ["A `select` reads the columns it needs and applies `where` while scanning. Count one day's trades."])
            { frExpr = "count select from trades where date=2026.01.05"
            , frGoal = Just "Count the trades on 2026.01.05."
            , frExpected = Just "200000"
            , frAnswer = Just "count select from trades where date=2026.01.05"
            , frHint = Just "`count` wraps the whole select."
            , frNotice = Just "The where clause cut a fifth of the table before the rest loaded; compare with the frame above."
            }
        , (blank 3 "Group and aggregate" ["`by sym` makes one group per symbol. Total the size for each symbol and run it."])
            { frExpr = "select sum size by sym from trades"
            , frNotice = Just "Each row is one group. In a grouped select every column is a key or an aggregate like `sum`."
            }
        , (blank 4 "Name a computed column" ["A calculated column can be named. `spend: ...` means the result is called spend. Run the report for one day of auctions."])
            { frExpr = "select spend: (sum paid)%1000 by exchange from auctions where date=2026.01.05"
            , frNotice = Just "Lost auctions have null paid, and sum skips nulls, so the arithmetic stays honest."
            }
        , (blank 5 "Read the plan" ["`explain` shows what the query plans to do before it does it. Run it on a day of auctions."])
            { frExpr = "explain select from auctions where date=2026.01.05"
            , frNotice = Just "Leading comparisons with constants go to DuckDB while it scans; the evaluator keeps the rest."
            }
        ]
    , Lesson
        "Slopes and a first model"
        "The slope of a function, a walk down it, and scores turned into chances."
        5
        [ (blank 1 "The slope of x squared" ["`grad[f;x]` returns the slope of f at x, exactly where the chain of arithmetic holds."])
            { frExpr = "grad[{x*x};3]"
            , frGoal = Just "Find the slope of x*x at 3."
            , frExpected = Just "6.0"
            , frAnswer = Just "grad[{x*x};3]"
            , frHint = Just "Write `grad[{x*x};3]`."
            , frNotice = Just "The slope of x*x is 2x, so at 3 it is 6."
            }
        , (blank 2 "Walk downhill" ["Walk downhill from 1 1, fifty steps, and keep every step of the way with the scan."])
            { frExpr = "{x-0.01*grad[{+/x*x};x]}\\[50;1.0 1.0]"
            , frNotice = Just "Each point is where the walk stood; drawn, they are the walk itself, from 1 1 toward 0 0. Try 10 steps, then 200 — or trade the scan for the fold `/` and see only the place you ended."
            }
        , (blank 3 "Scores become chances" ["A softmax turns scores into chances that add to one. Subtract the greatest first so large scores cannot overflow."])
            { frSetup = ["sm: {[z] e: exp z-max z; e%sum e}"]
            , frExpr = "sm 0.3 1.2 -0.7"
            , frNotice = Just "Replace 1.2 with 1200.0: the chances stay between 0 and 1, with no overflow."
            }
        ]
    , Lesson
        "Wrong turns, met on purpose"
        "Five mistakes nearly everyone makes once. Each frame opens on the wrong line: run it, look at what it gives, and fix it by value."
        6
        [ (blank 1 "A join swallowed by a product" ["You want 6 4: the `2*3` first, then the `4` beside it. Run the line and see what it gives instead."])
            { frExpr = "2*3,4"
            , frGoal = Just "Make 6 4 by adding parentheses."
            , frExpected = Just "6 4"
            , frAnswer = Just "(2*3),4"
            , frHint = Just "The comma takes the whole right side. Wrap the part the multiplication should happen to first."
            , frNotice = Just "With no precedence, `2*3,4` worked out `2*(3,4)`. Parenthesize anything on the right of a verb that is more than one noun."
            , frMayFail = True
            }
        , (blank 2 "An index swallowed by a comparison" ["Is the first price under 150? The line answers something stranger than yes or no."])
            { frSetup = ["w: 100 200 300"]
            , frExpr = "w@0<150"
            , frGoal = Just "Make the answer a plain yes: 1b."
            , frExpected = Just "1b"
            , frAnswer = Just "(w@0)<150"
            , frHint = Just "The `<` took the whole right side: the line was `w@(0<150)`, an index by a boolean."
            , frNotice = Just "`w@0<150` is `w@(0<150)`. Say what you mean with parentheses, and check the strange answer against Steps."
            , frMayFail = True
            }
        , (blank 3 "The minus after a word" ["The exponential of minus one. The line is refused - read the error, then make it say what you meant."])
            { frSetup = ["x: 1.0"]
            , frExpr = "exp -x"
            , frGoal = Just "Make the exponential of minus one."
            , frExpected = Just "exp neg 1.0"
            , frAnswer = Just "exp neg x"
            , frHint = Just "After a word, a minus before anything at all subtracts: this is `exp` less `x`. There is a word for negating."
            , frNotice = Just "`exp -x` is `exp` less `x`; `exp neg x` negates first. The word `neg` is the minus that stays where you put it."
            , frMayFail = True
            }
        , (blank 4 "z belongs to the function" ["A local named z makes the lambda take three arguments, even when you meant it as a local. Run the line and read the rank error."])
            { frExpr = "{z: x*x; x+z} 3"
            , frGoal = Just "Make it give 12: the square plus the number itself."
            , frExpected = Just "12"
            , frAnswer = Just "{v: x*x; x+v} 3"
            , frHint = Just "The names x, y and z belong to the function. A local needs a name that is not one of them."
            , frNotice = Just "The lambda mentioned `z`, so it took three arguments and was given one. Name a local anything else."
            , frMayFail = True
            }
        , (blank 5 "An atom is not a one-item vector" ["One, matched against a list holding one. The answer is no - and the shape says why."])
            { frExpr = "1~(,1)"
            , frGoal = Just "Make the match say yes."
            , frExpected = Just "1b"
            , frAnswer = Just "(,1)~(,1)"
            , frHint = Just "Match wants the same shape on both sides. The left side is an atom; the right side is a list of one."
            , frNotice = Just "`1~(,1)` is 0b: an atom is not a one-item vector. Most verbs accept an atom where a list is wanted - match is not one of them."
            , frMayFail = True
            }
        ]
    ]

firstFrame :: Maybe (Lesson, Frame)
firstFrame = case lessons of
    (l : _) -> case leFrames l of
        (f : _) -> Just (l, f)
        [] -> Nothing
    [] -> Nothing

findLesson :: Int -> Maybe Lesson
findLesson n = case filter ((== n) . leNo) lessons of
    (l : _) -> Just l
    [] -> Nothing

findFrame :: Int -> Int -> Maybe (Lesson, Frame)
findFrame ln fn = do
    l <- findLesson ln
    f <- case filter ((== fn) . frNo) (leFrames l) of
        (x : _) -> Just x
        [] -> Nothing
    pure (l, f)

-- | The frame after this one, across lesson boundaries.
nextFrame :: Int -> Int -> Maybe (Lesson, Frame)
nextFrame ln fn = do
    l <- findLesson ln
    case dropWhile ((/= fn) . frNo) (leFrames l) of
        (_ : f : _) -> Just (l, f)
        _ -> case filter ((> leNo l) . leNo) lessons of
            (l' : _) -> case leFrames l' of
                (f : _) -> Just (l', f)
                [] -> Nothing
            [] -> Nothing

-- | The frame before this one, across lesson boundaries.
prevFrame :: Int -> Int -> Maybe (Lesson, Frame)
prevFrame ln fn = do
    l <- findLesson ln
    let before = reverse (takeWhile ((/= fn) . frNo) (leFrames l))
    case before of
        (f : _) -> Just (l, f)
        [] -> case filter ((< leNo l) . leNo) lessons of
            [] -> Nothing
            ls -> case reverse ls of
                (l' : _) -> case reverse (leFrames l') of
                    (f : _) -> Just (l', f)
                    [] -> Nothing
                [] -> Nothing

frameHref :: Lesson -> Frame -> Text
frameHref l f = "/guide/" <> T.pack (show (leNo l)) <> "/" <> T.pack (show (frNo f))

lessonHref :: Lesson -> Text
lessonHref l = case leFrames l of
    (f : _) -> frameHref l f
    [] -> "/guide"

consoleLink :: Text -> Text
consoleLink src = "/console?expr=" <> TE.decodeUtf8 (urlEncode True (TE.encodeUtf8 src))

-- Guide progress -------------------------------------------------------------
-- The same pattern as the puzzles' _progress table: a small table the
-- program keeps for itself, hidden from the tables page by its underscore.

ensureGuideProgressTable :: StoreHandle -> IO ()
ensureGuideProgressTable h =
    runSql h "CREATE TABLE IF NOT EXISTS _guide_progress(lesson_no BIGINT, frame_no BIGINT, solved BOOLEAN, PRIMARY KEY (lesson_no, frame_no))" []

-- | The frames whose check has said yes, keyed by lesson and frame.
loadGuideProgress :: StoreHandle -> IO (M.Map (Int, Int) Bool)
loadGuideProgress h = do
    ensureGuideProgressTable h
    Table cs <- queryTable h "SELECT lesson_no, frame_no, solved FROM _guide_progress" []
    pure $ case (lookup "lesson_no" cs, lookup "frame_no" cs, lookup "solved" cs) of
        (Just (CInt ls), Just (CInt fs), Just (CBool solved)) ->
            M.fromList
                [ ((fromIntegral l, fromIntegral f), s)
                | (l, f, s) <- zip3 (U.toList ls) (U.toList fs) (U.toList solved)
                ]
        _ -> M.empty

-- | Record one frame's check. Once solved, a frame stays solved.
recordGuideFrame :: StoreHandle -> Int -> Int -> Bool -> IO ()
recordGuideFrame h lesson frame solved = do
    ensureGuideProgressTable h
    runSql
        h
        "INSERT INTO _guide_progress VALUES (?, ?, ?) ON CONFLICT (lesson_no, frame_no) DO UPDATE SET solved = _guide_progress.solved OR excluded.solved"
        [PInt (fromIntegral lesson :: Int64), PInt (fromIntegral frame :: Int64), PBool solved]

{- | Forget every frame. The sample tables, and the puzzles' progress, are
untouched.
-}
resetGuideProgress :: StoreHandle -> IO ()
resetGuideProgress h = do
    ensureGuideProgressTable h
    runSql h "DELETE FROM _guide_progress" []

{- | A frame that can say yes: it has a value to check for. Explore frames
are run, not checked — the course is walked when every checkable frame
carries its tick.
-}
checkable :: Frame -> Bool
checkable = isJust . frExpected

{- | The first checkable frame with no solved tick, in lesson and frame
order; when there is none, every frame that can say yes has said it.
-}
firstUnsolved :: M.Map (Int, Int) Bool -> Maybe (Lesson, Frame)
firstUnsolved solved =
    listToMaybe
        [ x
        | x@(l, f) <- allFrames
        , checkable f
        , M.lookup (leNo l, frNo f) solved /= Just True
        ]
  where
    allFrames = [(l, f) | l <- lessons, f <- leFrames l]

{- | The next checkable frame with no solved tick, starting just after the
given frame in course order and wrapping round; Nothing when there is
nothing left to do from here.
-}
nextUnsolved :: M.Map (Int, Int) Bool -> (Int, Int) -> Maybe (Lesson, Frame)
nextUnsolved solved cur =
    listToMaybe
        [ x | x <- rest <> allFrames, checkable (snd x), M.lookup (key x) solved /= Just True
        ]
  where
    allFrames = [(l, f) | l <- lessons, f <- leFrames l]
    rest = drop 1 (dropWhile ((/= cur) . key) allFrames)
    key (l, f) = (leNo l, frNo f)

-- | How many of a lesson's frames carry a solved tick.
solvedIn :: M.Map (Int, Int) Bool -> Lesson -> Int
solvedIn solved l =
    length [() | f <- leFrames l, M.lookup (leNo l, frNo f) solved == Just True]

hx :: Text -> Text -> Attributes
hx name = makeAttributes ("hx-" <> name)

attr :: Text -> Text -> Attributes
attr = makeAttributes

blank :: Int -> Text -> [Text] -> Frame
blank n title body =
    Frame
        { frNo = n
        , frTitle = title
        , frBody = body
        , frSetup = []
        , frExpr = ""
        , frGoal = Nothing
        , frExpected = Nothing
        , frAnswer = Nothing
        , frHint = Nothing
        , frNotice = Nothing
        , frMayFail = False
        }

{- | The Guide page at one frame. The solved map ticks what the learner has
checked: the lesson tabs carry their count, the frame list marks the
frames that said yes, a continue link points at the first frame still
open, and a reset forgets it all.
-}
guideView :: M.Map (Int, Int) Bool -> Lesson -> Frame -> Html ()
guideView solved l current = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Guide"
    para "A primer you can type in. Each frame is one small idea: read it, run the line, change something, and see what happens. Every answer comes from the real evaluator, and every check is the language's own match."
    div_ [class_ "flex flex-wrap gap-2 mt-4"] $ do
        forM_ lessons $ \x ->
            a_
                [ href_ (lessonHref x)
                , hx "get" (lessonHref x)
                , hx "target" "#view"
                , hx "push-url" "true"
                , class_
                    ( "rounded border px-2 py-1 text-xs "
                        <> if leNo x == leNo l
                            then "border-accent-500 bg-accent-50 text-accent-700"
                            else "border-gray-200 bg-white text-gray-600 hover:text-gray-900"
                    )
                ]
                (toHtml (lessonTab x))
        form_
            [ hx "post" "/guide/reset"
            , hx "target" "#view"
            , hx "swap" "innerHTML"
            , title_ "Forgets which frames you have checked. The sample tables are untouched."
            , class_ "ml-auto"
            ]
            $ button_
                [ type_ "submit"
                , class_ "text-xs text-gray-400 hover:text-bad-500 hover:underline"
                ]
                "Reset progress"
    continueLink
    div_ [class_ "bg-white rounded-lg shadow p-4 mt-4"] $ do
        p_ [class_ "text-xs uppercase tracking-wide text-gray-500"] $
            toHtml
                ( "Lesson "
                    <> T.pack (show (leNo l))
                    <> " · frame "
                    <> T.pack (show (frNo current))
                    <> " of "
                    <> T.pack (show (length (leFrames l)))
                )
        h3_ [class_ "text-lg font-medium text-gray-900 mt-1"] (toHtml (leTitle l))
        p_ [class_ "text-sm text-gray-500 mt-1"] (toHtml (leBlurb l))
        h4_ [class_ "text-base font-medium text-gray-900 mt-4"] (toHtml (frTitle current))
        forM_ (frBody current) $ \p ->
            p_ [class_ "text-sm text-gray-700 mt-2"] (rich p)
        unless (null (frSetup current)) $
            div_ [class_ "bg-muted-50 rounded p-3 mt-3"] $ do
                p_ [class_ "text-xs font-medium text-gray-700"] "Given"
                forM_ (frSetup current) $ \s ->
                    pre_ [class_ "mono text-sm text-gray-800"] (toHtml s)
        forM_ (frGoal current) $ \g ->
            p_ [class_ "text-sm text-gray-900 mt-3"] $ do
                span_ [class_ "font-medium"] "Your task: "
                rich g
        form_
            [ hx "post" "/guide/check"
            , hx "target" "#guide-result"
            , hx "swap" "innerHTML"
            , class_ "mt-3"
            ]
            $ do
                input_ [type_ "hidden", name_ "lesson", value_ (T.pack (show (leNo l)))]
                input_ [type_ "hidden", name_ "frame", value_ (T.pack (show (frNo current)))]
                textarea_
                    [ id_ "guide-expr"
                    , name_ "expr"
                    , rows_ (T.pack (show (max 3 (length (T.lines (frExpr current))))))
                    , class_ "console-input bg-white border border-gray-300 rounded-lg p-3"
                    , spellcheck_ "false"
                    , attr "aria-label" "Expression"
                    ]
                    (toHtml (frExpr current))
                div_ [class_ "mt-2 flex items-center gap-3"] $ do
                    button_ [type_ "submit", class_ "bg-accent-500 hover:bg-accent-600 text-white rounded px-4 py-2 text-sm font-medium"] $
                        toHtml (if isNothing (frExpected current) then ("Run" :: Text) else "Run & check")
                    a_
                        [ href_ (consoleLink (T.intercalate "\n" (frSetup current <> [frExpr current])))
                        , class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"
                        ]
                        "Open in the console ↗"
                    span_ [class_ "ml-auto text-xs text-gray-500"] "Ctrl + Enter runs it"
        div_ [id_ "guide-result", class_ "mt-4"] mempty
        nav_ [class_ "flex items-center justify-between mt-5 border-t border-gray-100 pt-3 text-sm"] $ do
            case prevFrame (leNo l) (frNo current) of
                Just (pl, pf) ->
                    a_ [href_ (frameHref pl pf), hx "get" (frameHref pl pf), hx "target" "#view", hx "push-url" "true", class_ "text-accent-600 hover:text-accent-700 hover:underline"] $
                        toHtml ("← " <> frTitle pf)
                Nothing -> mempty
            case nextFrame (leNo l) (frNo current) of
                Just (nl, nf) ->
                    a_ [href_ (frameHref nl nf), hx "get" (frameHref nl nf), hx "target" "#view", hx "push-url" "true", class_ "ml-auto text-accent-600 hover:text-accent-700 hover:underline"] $
                        toHtml (frTitle nf <> " →")
                Nothing -> mempty
    div_ [class_ "mt-3 text-sm text-gray-500"] $ do
        "This lesson: "
        forM_ (zip [1 :: Int ..] (leFrames l)) $ \(i, f) -> do
            when (i > 1) (span_ " · ")
            when (M.lookup (leNo l, frNo f) solved == Just True) $
                span_ [class_ "text-good-600"] "✓ "
            if frNo f == frNo current
                then span_ [class_ "text-gray-900 font-medium"] (toHtml (T.pack (show (frNo f)) <> ". " <> frTitle f))
                else
                    a_
                        [ href_ (frameHref l f)
                        , hx "get" (frameHref l f)
                        , hx "target" "#view"
                        , hx "push-url" "true"
                        , class_ "text-accent-600 hover:text-accent-700 hover:underline"
                        ]
                        (toHtml (T.pack (show (frNo f)) <> ". " <> frTitle f))
  where
    lessonTab x =
        let n = solvedIn solved x
            m = length [() | f <- leFrames x, checkable f]
            counted = if n > 0 then " " <> T.pack (show n) <> "/" <> T.pack (show m) else ""
         in T.pack (show (leNo x)) <> ". " <> leTitle x <> counted
    continueLink
        | isNothing (firstUnsolved solved) = doneCard
        | M.lookup here solved == Just True = continueCard (nextUnsolved solved here)
        | otherwise = mempty
      where
        here = (leNo l, frNo current)
        doneCard :: Html ()
        doneCard =
            p_ [class_ "mt-3 text-sm text-good-700"] $
                toHtml ("All " <> T.pack (show (sum (map (length . leFrames) lessons))) <> " frames checked — well walked." :: Text)
        continueCard :: Maybe (Lesson, Frame) -> Html ()
        continueCard (Just (cl, cf)) =
            p_ [class_ "mt-3 text-sm"] $
                a_
                    [ href_ (frameHref cl cf)
                    , hx "get" (frameHref cl cf)
                    , hx "target" "#view"
                    , hx "push-url" "true"
                    , class_ "text-accent-600 hover:text-accent-700 hover:underline"
                    ]
                    (toHtml ("Continue: " <> frTitle cf <> " →"))
        continueCard Nothing = mempty
    para :: Text -> Html ()
    para = p_ [class_ "text-sm text-gray-700 mt-2"] . rich
    rich :: Text -> Html ()
    rich t =
        sequence_
            [ if odd i
                then code_ [class_ "mono text-gray-900"] (toHtml piece)
                else toHtml piece
            | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)
            ]

{- | The answer to running a frame: the value, its chart and steps, and the
verdict (yes, not yet, or explore). Wrapped with a data attribute so the
tests, and the page's own styles if they want it, can tell the verdict.
-}
guideResult :: Text -> Frame -> Maybe (Lesson, Frame) -> Either EvalError (Value, Double, [(Text, Value)]) -> Maybe Value -> Html ()
guideResult src frame next outcome target =
    case outcome of
        Left e -> div_ [attr "data-guide-verdict" "error"] (renderErrorCard src e)
        Right (v, ms, steps) ->
            div_ [attr "data-guide-verdict" verdict] $ do
                renderResult v ms steps
                case (frExpected frame, target) of
                    (Just _, Just t)
                        | matchValue v t -> success
                        | otherwise -> notYet
                    _ -> noticeCard
  where
    verdict = case (outcome, frExpected frame, target) of
        (Right (v, _, _), Just _, Just t) -> if matchValue v t then "yes" else "not-yet"
        _ -> "explore"
    success =
        div_ [class_ "mt-3 rounded bg-good-50 p-3 text-sm text-good-900"] $ do
            p_ [class_ "font-medium"] "Yes — that is it."
            forM_ (frNotice frame) $ \n ->
                p_ [class_ "mt-1"] (rich n)
            forM_ next $ \(nl, nf) ->
                a_
                    [ href_ (frameHref nl nf)
                    , hx "get" (frameHref nl nf)
                    , hx "target" "#view"
                    , hx "push-url" "true"
                    , class_ "inline-block mt-2 font-medium underline"
                    ]
                    (toHtml ("Next: " <> frTitle nf <> " →"))
    notYet =
        div_ [class_ "mt-3 rounded bg-note-50 p-3 text-sm text-note-900"] $ do
            p_ [class_ "font-medium"] "Not yet — look at the value above and try again."
            forM_ (frGoal frame) $ \g ->
                p_ [class_ "mt-1"] $ do
                    span_ [class_ "font-medium"] "Task: "
                    rich g
            forM_ (frHint frame) $ \h ->
                p_ [class_ "mt-1"] $ do
                    span_ [class_ "font-medium"] "Hint: "
                    rich h
    noticeCard =
        forM_ (frNotice frame) $ \n ->
            div_ [class_ "mt-3 rounded bg-muted-50 p-3 text-sm text-gray-700"] $ do
                p_ [class_ "font-medium text-gray-900"] "What to notice"
                p_ [class_ "mt-1"] (rich n)
    rich :: Text -> Html ()
    rich t =
        sequence_
            [ if odd i
                then code_ [class_ "mono text-gray-900"] (toHtml piece)
                else toHtml piece
            | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)
            ]
