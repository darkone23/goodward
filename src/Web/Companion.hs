{-# LANGUAGE TemplateHaskell #-}

{- | The companion reader: every prose block and checked line of the
companion files in `examples/`, rendered as a live section page — the prose
beside the code, the definitions run in order so each check sees what the
file saw, and every `=>` value the file's own.
-}
module Web.Companion (
    CompanionFile (..),
    CompanionSection (..),
    CompanionItem (..),
    CompanionCell (..),
    companionDocs,
    companionSources,
    parseCompanionFile,
    findCompanionDoc,
    findCompanionSection,
    findCompanionCell,
    companionSectionFor,
    companionHref,
    companionFileHref,
    companionView,
    companionIndexView,
    companionResult,
    companionFetchNote,
) where

import Array.Error (EvalError)
import Array.Script (LineRole (..), logicalLines)
import Array.Syntax (Step)
import Array.Value (Value)
import Control.Monad (forM_, unless)
import Data.ByteString (ByteString)
import Data.Char (isDigit)
import Data.FileEmbed (embedFile)
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Lucid
import Lucid.Base (makeAttributes)
import Network.HTTP.Types (urlEncode)
import Text.Read (readMaybe)
import Web.Guide (Frame (..), guideResultScoped)
import Web.Render (renderErrorCard)
import Web.UI qualified as UI

-- The files ------------------------------------------------------------------

data CompanionFile = CompanionFile
    { cfSlug :: Text
    , cfTitle :: Text
    , cfSections :: [CompanionSection]
    , cfNeedsTable :: Maybe Text
    -- ^ a store table the checks read, when the companion is a data file
    }
    deriving (Eq, Show)

data CompanionSection = CompanionSection
    { csFile :: Text
    , csNo :: Int
    , csTitle :: Text
    , csChapter :: Maybe Text
    , csItems :: [CompanionItem]
    }
    deriving (Eq, Show)

data CompanionItem
    = CProse Text
    | CCode Text
    | CCheck CompanionCell
    deriving (Eq, Show)

data CompanionCell = CompanionCell
    { ccNo :: Int
    -- ^ zero-based among the checks of its section
    , ccCode :: Text
    , ccWant :: Text
    , ccSetup :: [Text]
    -- ^ statements before this check in the same check-file gate
    }
    deriving (Eq, Show)

{- | The companion files, built into the program and parsed once. They are
the companion files the Books page walks, plus the two Fashion-MNIST
companions that join the reader when @fashion@ is in the store.
-}
companionSources :: [(Text, Text)]
companionSources =
    [ ("learner", utf8 "examples/learner.txt" $(embedFile "examples/learner.txt"))
    , ("linear", utf8 "examples/linear.txt" $(embedFile "examples/linear.txt"))
    , ("softmax", utf8 "examples/softmax.txt" $(embedFile "examples/softmax.txt"))
    , ("softmax-wide", utf8 "examples/softmax-wide.txt" $(embedFile "examples/softmax-wide.txt"))
    , ("softmax-fashion", utf8 "examples/softmax-fashion.txt" $(embedFile "examples/softmax-fashion.txt"))
    , ("mlp", utf8 "examples/mlp.txt" $(embedFile "examples/mlp.txt"))
    , ("mlp-fashion", utf8 "examples/mlp-fashion.txt" $(embedFile "examples/mlp-fashion.txt"))
    , ("iris", utf8 "examples/iris.txt" $(embedFile "examples/iris.txt"))
    , ("exact", utf8 "examples/exact.txt" $(embedFile "examples/exact.txt"))
    , ("gann", utf8 "examples/gann.txt" $(embedFile "examples/gann.txt"))
    , ("boas", utf8 "examples/boas.txt" $(embedFile "examples/boas.txt"))
    , ("fourier", utf8 "examples/fourier.txt" $(embedFile "examples/fourier.txt"))
    , ("kayser", utf8 "examples/kayser.txt" $(embedFile "examples/kayser.txt"))
    ]
  where
    utf8 :: FilePath -> ByteString -> Text
    utf8 path bs = case TE.decodeUtf8' bs of
        Left why -> error (path <> " is not valid UTF-8: " <> show why)
        Right t -> t

companionDocs :: [CompanionFile]
companionDocs = map (uncurry parseCompanionFile) companionSources

findCompanionDoc :: Text -> Maybe CompanionFile
findCompanionDoc slug = case filter ((== slug) . cfSlug) companionDocs of
    (cf : _) -> Just cf
    [] -> Nothing

findCompanionSection :: Text -> Int -> Maybe (CompanionFile, CompanionSection)
findCompanionSection slug n = do
    cf <- findCompanionDoc slug
    case filter ((== n) . csNo) (cfSections cf) of
        (s : _) -> Just (cf, s)
        [] -> Nothing

findCompanionCell :: CompanionSection -> Int -> Maybe CompanionCell
findCompanionCell sec n = case filter ((== n) . ccNo) [c | CCheck c <- csItems sec] of
    (c : _) -> Just c
    [] -> Nothing

{- | Resolve a chapter-map file field such as @learner.txt §3@ or
@linear.txt §The book's own cross-check@ to the section it names.
-}
companionSectionFor :: Text -> Maybe CompanionSection
companionSectionFor field =
    let (filePart, rest) = T.breakOn " \167" field
        loc = T.strip (T.drop 2 rest)
        slug = T.takeWhile (/= '.') (T.strip filePart)
     in if T.null rest
            then Nothing
            else do
                cf <- findCompanionDoc slug
                if not (T.null loc) && T.all isDigit loc
                    then case readMaybe (T.unpack loc) of
                        Just n -> case filter ((== n) . csNo) (cfSections cf) of
                            (s : _) -> Just s
                            [] -> Nothing
                        Nothing -> Nothing
                    else case filter (T.isInfixOf loc . csTitle) (cfSections cf) of
                        (s : _) -> Just s
                        [] -> Nothing

companionHref :: Text -> Int -> Text
companionHref slug n = "/companion/" <> slug <> "/" <> T.pack (show n)

companionFileHref :: Text -> Text
companionFileHref slug = "/companion/" <> slug

{- | The store table a data companion reads, if any. The two Fashion-MNIST
companions are the only ones that need data the sample tables do not hold.
-}
needsTableFor :: Text -> Maybe Text
needsTableFor slug
    | slug == "softmax-fashion" || slug == "mlp-fashion" = Just "fashion"
    | otherwise = Nothing

-- Parsing --------------------------------------------------------------------

data Draft = Draft
    { dTitle :: Text
    , dChapter :: Maybe Text
    , dItems :: [CompanionItem]
    -- ^ newest first while parsing
    }

data ParseState = ParseState
    { psGate :: Maybe Text
    , psSetup :: [Text]
    , psCurrent :: Maybe Draft
    , psDone :: [CompanionSection]
    -- ^ newest first
    , psInProse :: Bool
    }

{- | Parse one companion check file into sections. Prose blocks begin a
section (numbered @/ N.@ blocks for learner, ordinary prose blocks for the
others); check-file gates (@# Title@ headings) reset the definitions the
sections after them see.
-}
parseCompanionFile :: Text -> Text -> CompanionFile
parseCompanionFile slug src =
    let ls = T.lines src
        title = case ls of
            (l : _) -> fromMaybe slug (T.stripPrefix "# " (T.strip l))
            [] -> slug
        st0 = ParseState Nothing [] Nothing [] False
        logical = map snd (logicalLines role " " " " (zip [1 ..] ls))
        st1 = walk slug title True False st0 logical
        done = finish slug st1
     in CompanionFile slug title done (needsTableFor slug)
  where
    role raw
        | T.null line = StandaloneLine
        | "#" `T.isPrefixOf` line = StandaloneLine
        | isProseLine line = StandaloneLine
        | otherwise = CodeLine
      where
        line = T.strip raw

    walk :: Text -> Text -> Bool -> Bool -> ParseState -> [Text] -> ParseState
    walk _ _ _ _ st [] = st
    walk s fileTitle inHeader prevBlank st (raw : rest)
        | isBlank = walk s fileTitle inHeader True st rest
        | "#" `T.isPrefixOf` line =
            if inHeader
                then walk s fileTitle True False st rest
                else case T.stripPrefix "# " line of
                    Just heading
                        | prevBlank ->
                            let st' = closeCurrent s st
                             in walk s fileTitle False False st'{psGate = Just (T.strip heading), psSetup = [], psInProse = False} rest
                    _ -> walk s fileTitle False False st rest
        | isProseLine line =
            let text = T.strip (T.drop 1 line)
                numbered = s == "learner" && isNumberedHeader text
                st' = if T.null text then st else addProse s text (not (psInProse st) || numbered) st
             in walk s fileTitle False False st' rest
        | otherwise =
            let st' = addCode fileTitle line st
             in walk s fileTitle False False st' rest
      where
        line = T.strip raw
        isBlank = T.null line

    addProse :: Text -> Text -> Bool -> ParseState -> ParseState
    addProse docSlug text newSection st
        | newSection =
            let st' = closeCurrent docSlug st
                d = Draft (shortTitle text) (psGate st') [CProse text]
             in st'{psCurrent = Just d, psInProse = True}
        | otherwise = case psCurrent st of
            Just d -> st{psCurrent = Just d{dItems = appendProse (dItems d) text}}
            Nothing ->
                let d = Draft (shortTitle text) (psGate st) [CProse text]
                 in st{psCurrent = Just d, psInProse = True}
    appendProse items text = case items of
        (CProse p : rest) -> CProse (joinProse p text) : rest
        _ -> CProse text : items
    joinProse a b = if T.null b then a else a <> " " <> b

    addCode :: Text -> Text -> ParseState -> ParseState
    addCode fileTitle line st =
        let st' = ensureSection fileTitle st
            d = fromMaybe (Draft (fromMaybe fileTitle (psGate st')) (psGate st') []) (psCurrent st')
         in case splitCheck line of
                Just (code, want) ->
                    let cell = CompanionCell 0 code want (psSetup st')
                        d' = d{dItems = CCheck cell : dItems d}
                     in st'{psCurrent = Just d', psInProse = False}
                Nothing ->
                    let d' = d{dItems = CCode line : dItems d}
                     in st'{psCurrent = Just d', psSetup = psSetup st' <> [line], psInProse = False}

    ensureSection :: Text -> ParseState -> ParseState
    ensureSection fileTitle st = case psCurrent st of
        Just _ -> st
        Nothing ->
            let t = fromMaybe fileTitle (psGate st)
                d = Draft t (if psGate st == Just t then Nothing else psGate st) []
             in st{psCurrent = Just d, psInProse = False}

    closeCurrent :: Text -> ParseState -> ParseState
    closeCurrent docSlug st = case psCurrent st of
        Nothing -> st
        Just d ->
            let items = numberCells (reverse (dItems d))
                no = length (psDone st) + 1
                sec = CompanionSection docSlug no (dTitle d) (dChapter d) items
             in st{psCurrent = Nothing, psDone = sec : psDone st}

    finish :: Text -> ParseState -> [CompanionSection]
    finish docSlug st = reverse (psDone (closeCurrent docSlug st))

{- | Split @expression => expected@ at the arrow; Nothing when there is no
arrow. Mirrors the check-file split.
-}
splitCheck :: Text -> Maybe (Text, Text)
splitCheck line =
    let (lhs, want) = T.breakOnEnd " => " (line <> " ")
     in if T.null lhs
            then Nothing
            else Just (T.strip (T.dropEnd 4 lhs), T.strip want)

isProseLine :: Text -> Bool
isProseLine line = line == "/" || "/ " `T.isPrefixOf` line

isNumberedHeader :: Text -> Bool
isNumberedHeader text =
    let (n, rest) = T.span isDigit text
     in not (T.null n) && ". " `T.isPrefixOf` rest

numberCells :: [CompanionItem] -> [CompanionItem]
numberCells = go 0
  where
    go _ [] = []
    go n (CProse p : rest) = CProse p : go n rest
    go n (CCode c : rest) = CCode c : go n rest
    go n (CCheck c : rest) = CCheck c{ccNo = n} : go (n + 1) rest

shortTitle :: Text -> Text
shortTitle t =
    let s = T.strip t
        (n, r) = T.span isDigit s
        afterNum =
            if not (T.null n) && ". " `T.isPrefixOf` r
                then Just (n <> ". " <> shorten (T.drop 2 r))
                else Nothing
     in case afterNum of
            Just x -> x
            Nothing -> shorten s

shorten :: Text -> Text
shorten t =
    let beforeColon = T.strip (fst (T.breakOn ": " t))
        ends = [i | p <- [". ", "? ", "! "], let (a, b) = T.breakOn p beforeColon, not (T.null b), let i = T.length a, i > 0]
        cut = case ends of
            [] -> beforeColon
            _ -> T.strip (T.take (minimum ends) beforeColon)
     in if T.null cut then T.strip t else cut

-- Rendering ------------------------------------------------------------------

hx :: Text -> Text -> Attributes
hx name = makeAttributes ("hx-" <> name)

rich :: Text -> Html ()
rich t =
    sequence_
        [ if odd i
            then code_ [class_ "mono text-gray-900"] (toHtml piece)
            else toHtml piece
        | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)
        ]

consoleLink :: Text -> Text
consoleLink src = "/console?expr=" <> TE.decodeUtf8 (urlEncode True (TE.encodeUtf8 src))

companionView :: Bool -> CompanionFile -> CompanionSection -> Html ()
companionView ready cf sec = div_ [class_ "prose-column"] $ do
    p_ [class_ "text-sm text-gray-500"] $ do
        a_ [href_ "/books", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "← The books"
        " · "
        a_ [href_ (companionFileHref (cfSlug cf)), class_ "text-accent-600 hover:text-accent-700 hover:underline"] (toHtml (cfTitle cf))
    forM_ (csChapter sec) $ \ch ->
        p_ [class_ "text-xs uppercase tracking-wide text-gray-500 mt-2"] (toHtml ch)
    h2_ [class_ "text-xl font-medium text-gray-900 mt-1"] (toHtml (csTitle sec))
    p_ [class_ "text-xs text-gray-500"] $
        toHtml ("Section " <> T.pack (show (csNo sec)) <> " of " <> T.pack (show (length (cfSections cf))) <> " · every check gives the value the file's own => line states, with the definitions above it already run.")
    p_ [class_ "text-xs print-hide mt-1"] $ do
        a_ [href_ ("/print/companion/" <> cfSlug cf <> "/" <> T.pack (show (csNo sec))), class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Print this section"
        " · "
        a_ [href_ ("/print/companion/" <> cfSlug cf <> "/" <> T.pack (show (csNo sec)) <> "/answers"), class_ "text-gray-500 hover:text-gray-900 hover:underline"] "Answer key"
    unless ready (companionFetchNote cf)
    forM_ (csItems sec) (item ready)
    nav_ [class_ "flex items-center justify-between mt-6 border-t border-gray-200 pt-3 text-sm"] $ do
        case prevSection of
            Just p -> linkSection "" p ("← " <> csTitle p)
            Nothing -> mempty
        case nextSection of
            Just n -> linkSection "ml-auto" n (csTitle n <> " →")
            Nothing -> mempty
  where
    prevSection :: Maybe CompanionSection
    prevSection = case filter ((== csNo sec - 1) . csNo) (cfSections cf) of
        (p : _) -> Just p
        [] -> Nothing
    nextSection :: Maybe CompanionSection
    nextSection = case filter ((== csNo sec + 1) . csNo) (cfSections cf) of
        (n : _) -> Just n
        [] -> Nothing
    linkSection :: Text -> CompanionSection -> Text -> Html ()
    linkSection extra s label =
        a_
            [ href_ (companionHref (cfSlug cf) (csNo s))
            , hx "get" (companionHref (cfSlug cf) (csNo s))
            , hx "target" "#view"
            , hx "push-url" "true"
            , class_ (extra <> " text-accent-600 hover:text-accent-700 hover:underline")
            ]
            (toHtml label)
    item :: Bool -> CompanionItem -> Html ()
    item canRun = \case
        CProse p -> p_ [class_ "text-sm text-gray-700 mt-3"] (rich p)
        CCode c ->
            pre_ [class_ "mono text-sm bg-white rounded-lg shadow p-3 mt-2 whitespace-pre-wrap"] (toHtml c)
        CCheck c -> if canRun then checkCell c else staticCell c
    staticCell :: CompanionCell -> Html ()
    staticCell c =
        div_ [class_ "mt-3 mb-2"] $ do
            pre_ [class_ "mono text-sm bg-white rounded-lg shadow p-3 mt-2 whitespace-pre-wrap"] (toHtml (ccCode c))
            p_ [class_ "text-xs text-gray-500 mt-1"] $ do
                "=> "
                code_ [class_ "mono text-gray-700"] (toHtml (ccWant c))
    checkCell :: CompanionCell -> Html ()
    checkCell c =
        div_ [class_ "snippet mt-3 mb-2"] $ do
            form_
                [ hx "post" ("/companion/" <> cfSlug cf <> "/" <> T.pack (show (csNo sec)) <> "/check")
                , hx "target" ("#companion-result-" <> cellId c)
                , hx "swap" "innerHTML"
                , class_ "mt-2"
                ]
                $ do
                    input_ [type_ "hidden", name_ "cell", value_ (T.pack (show (ccNo c)))]
                    textarea_
                        [ name_ "expr"
                        , rows_ (T.pack (show (max 2 (length (T.lines (ccCode c))))))
                        , class_ "console-input bg-white border border-gray-300 rounded-lg p-3"
                        , spellcheck_ "false"
                        , attr "aria-label" "Expression"
                        ]
                        (toHtml (ccCode c))
                    div_ [class_ "mt-2 flex items-center gap-3 flex-wrap"] $ do
                        button_ [type_ "submit", class_ UI.btnPrimaryClass] "Run & check"
                        span_ [class_ "text-xs text-gray-500"] $ do
                            "=> "
                            code_ [class_ "mono text-gray-700"] (toHtml (ccWant c))
                        a_
                            [ href_ (consoleLink (T.intercalate "\n" (ccSetup c <> [ccCode c])))
                            , class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"
                            ]
                            "Open in the console ↗"
            div_ [id_ ("companion-result-" <> cellId c), class_ "mt-3"] mempty
    cellId :: CompanionCell -> Text
    cellId c = T.pack (show (csNo sec)) <> "-" <> T.pack (show (ccNo c))
    attr :: Text -> Text -> Attributes
    attr = makeAttributes

companionIndexView :: Bool -> CompanionFile -> Html ()
companionIndexView ready cf = div_ [class_ "prose-column"] $ do
    p_ [class_ "text-sm text-gray-500"] $
        a_ [href_ "/books", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "← The books"
    h2_ [class_ "text-xl font-medium text-gray-900 mt-1"] (toHtml (cfTitle cf))
    p_ [class_ "text-sm text-gray-700 mt-2"] (toHtml ("The companion file examples/" <> cfSlug cf <> ".txt, section by section: the prose beside the code, every checked line with the value it gives, and the definitions above it run in order."))
    unless ready (companionFetchNote cf)
    ul_ [class_ "mt-4 space-y-1"] $
        forM_ (cfSections cf) $ \s ->
            li_ $ do
                a_
                    [ href_ (companionHref (cfSlug cf) (csNo s))
                    , hx "get" (companionHref (cfSlug cf) (csNo s))
                    , hx "target" "#view"
                    , hx "push-url" "true"
                    , class_ "text-accent-600 hover:text-accent-700 hover:underline"
                    ]
                    (toHtml (T.pack (show (csNo s)) <> ". " <> csTitle s))
                forM_ (csChapter s) $ \ch ->
                    span_ [class_ "text-xs text-gray-500"] $ do
                        "  ("
                        toHtml ch
                        ")"

{- | The quiet note a data companion shows when its table is not in the
store yet: the fetch recipe, not a stack trace. Also returned by a check
posted against a stale page, so the refusal is the same everywhere.
-}
companionFetchNote :: CompanionFile -> Html ()
companionFetchNote cf = forM_ (cfNeedsTable cf) $ \tbl ->
    div_ [makeAttributes "data-fetch-note" tbl, class_ "rounded bg-note-50 p-3 mt-3 text-sm text-note-900"] $ do
        p_ [class_ "font-medium"] $
            toHtml ("This companion reads the " <> tbl <> " table, and it is not in the store yet.")
        p_ [class_ "mt-1"] $ do
            "Run "
            code_ [class_ "mono"] "just fetch-fashion"
            " to fetch and import it, then reload this page. The rest of the companion reader works without it."

{- | The result fragment for a companion check cell: a pass says so with the
value and steps; a miss shows the value and invites another edit.
-}
companionResult :: Text -> Text -> Text -> Either EvalError (Value, Double, [Step], [Text]) -> Maybe Value -> Html ()
companionResult scope src want outcome target =
    case outcome of
        Left e -> div_ [makeAttributes "data-guide-verdict" "error"] (renderErrorCard src e)
        Right _ ->
            guideResultScoped
                scope
                src
                Frame
                    { frNo = 0
                    , frTitle = ""
                    , frBody = []
                    , frSetup = []
                    , frExpr = src
                    , frGoal = Nothing
                    , frExpected = Just want
                    , frAnswer = Nothing
                    , frHint = Just "Compare it with the expected value beside the box; the definitions above this cell have already run."
                    , frNotice = Just "Yes — that is the value the file's own `=>` line states."
                    , frMayFail = False
                    }
                Nothing
                outcome
                target
