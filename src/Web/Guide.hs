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
    guideResultScoped,
    loadGuideProgress,
    recordGuideFrame,
    resetGuideProgress,
) where

import Array.Error (EvalError)
import Array.Store.DuckDB (Param (..), StoreHandle, queryTable, runSql)
import Array.Syntax (Step)
import Array.Types (Column (..), Table (..))
import Array.Value (Value, matchValue)
import Control.Monad (forM_, unless, when)
import Data.Char (isDigit)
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
import Web.Render (renderErrorCard, renderResultScopedWithNotes)
import Web.UI qualified as UI

data Lesson = Lesson
    { leTitle :: Text
    , leBlurb :: Text
    , leCompanion :: Maybe Text
    -- ^ a @file.txt §section@ link to the long companion section, if any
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

{- | The course, in order: the lessons written as text files and parsed at
startup. Lesson and frame numbers must be unique — the page, the checks and
the progress table all address a frame by its numbers — so a collision stops
the program rather than quietly shadowing a lesson.
-}
lessons :: [Lesson]
lessons
    | unique (map leNo fileLessons) && unique [(leNo l, frNo f) | l <- fileLessons, f <- leFrames l] =
        fileLessons
    | otherwise = error "guide lessons: lesson and frame numbers must be unique"
  where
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
        , leCompanion = rlCompanion rl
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

{- | The companion reader path for a lesson's @file.txt §section@ field,
when it names a numbered section. WebSpec checks every shipped link
resolves through the companion parser too.
-}
companionHrefFor :: Text -> Maybe Text
companionHrefFor target =
    let (filePart, rest) = T.breakOn " §" target
        loc = T.strip (T.drop 2 rest)
        slug = T.takeWhile (/= '.') (T.strip filePart)
     in if T.null rest || T.null slug || T.null loc || not (T.all isDigit loc)
            then Nothing
            else Just ("/companion/" <> slug <> "/" <> loc)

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

{- | The Guide page at one frame. The solved map ticks what the learner has
checked: the lesson tabs carry their count, the frame list marks the
frames that said yes, a continue link points at the first frame still
open, and a reset forgets it all.
-}
guideView :: M.Map (Int, Int) Bool -> Lesson -> Frame -> Html ()
guideView solved l current = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Guide"
    para "A primer you can type in. Each frame is one small idea: read it, run the line, change something, and see what happens. Every answer comes from the real evaluator, and every check is the language's own match."
    p_ [class_ "text-xs print-hide mt-2"] $ do
        a_ [href_ ("/print/guide/" <> T.pack (show (leNo l))), class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Print this lesson"
        " · "
        a_ [href_ ("/print/guide/" <> T.pack (show (leNo l)) <> "/answers"), class_ "text-gray-500 hover:text-gray-900 hover:underline"] "Answer key"
    p_ [class_ "text-sm text-gray-700 mt-2"] $ do
        "Need the grammar rules and their corner cases on one page? The "
        a_
            [ href_ "/primer"
            , hx "get" "/primer"
            , hx "target" "#view"
            , hx "push-url" "true"
            , class_ "text-accent-600 hover:text-accent-700 hover:underline"
            ]
            "language and syntax primer"
        " is the reference beside these frames, and the "
        a_
            [ href_ "/recursion"
            , hx "get" "/recursion"
            , hx "target" "#view"
            , hx "push-url" "true"
            , class_ "text-accent-600 hover:text-accent-700 hover:underline"
            ]
            "recursion guide"
        " translates loops and recursion from Scheme-shaped habits."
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
                , class_ (UI.btnDangerClass <> " " <> UI.btnSmallClass)
                ]
                "Reset progress"
    continueLink
    div_ [class_ "gw-card mt-4"] $ do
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
        forM_ (leCompanion l >>= \target -> (,) target <$> companionHrefFor target) $ \(target, href) ->
            p_ [class_ "text-sm text-gray-700 mt-1"] $ do
                "The whole chapter in the companion reader: "
                a_
                    [ href_ href
                    , hx "get" href
                    , hx "target" "#view"
                    , hx "push-url" "true"
                    , class_ "text-accent-600 hover:text-accent-700 hover:underline"
                    ]
                    (toHtml (target <> " →"))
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
                    button_ [type_ "submit", class_ UI.btnPrimaryClass] $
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
guideResult :: Text -> Frame -> Maybe (Lesson, Frame) -> Either EvalError (Value, Double, [Step], [Text]) -> Maybe Value -> Html ()
guideResult = guideResultScoped ""

{- | The same result in a scope, so several companion check cells on one
page can each own their chart, data script and ids.
-}
guideResultScoped :: Text -> Text -> Frame -> Maybe (Lesson, Frame) -> Either EvalError (Value, Double, [Step], [Text]) -> Maybe Value -> Html ()
guideResultScoped scope src frame next outcome target =
    case outcome of
        Left e -> div_ [attr "data-guide-verdict" "error"] (renderErrorCard src e)
        Right (v, ms, steps, notes) ->
            div_ [attr "data-guide-verdict" verdict] $ do
                renderResultScopedWithNotes scope src v ms steps notes
                case (frExpected frame, target) of
                    (Just _, Just t)
                        | matchValue v t -> success
                        | otherwise -> notYet
                    _ -> noticeCard
  where
    verdict = case (outcome, frExpected frame, target) of
        (Right (v, _, _, _), Just _, Just t) -> if matchValue v t then "yes" else "not-yet"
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
