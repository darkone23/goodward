-- | Values as HTML, and the data for a chart when a value suits one.
module Web.Render (
    renderResult,
    renderResultWithNotes,
    renderResultScoped,
    renderResultScopedWithNotes,
    scopedId,
    renderErrorCard,
    renderPreviewCard,
    previewNote,
    scrubRow,
    valueHtml,
    chartSpec,
    shapeLine,
    thousands,
    displayLimit,
    chartLimit,
    codeSpans,
) where

import Array.Error
import Array.Syntax (Step (..), sourceNumberSpans)
import Array.Value
import Control.Monad (forM_, unless, when)
import Data.Aeson ((.=))
import Data.Aeson qualified as A
import Data.Char (ord)
import Data.Maybe (fromMaybe, isJust, listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Lazy qualified as TL
import Data.Text.Lazy.Encoding qualified as TLE
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Lucid
import Lucid.Base (makeAttributes)
import Numeric (showEFloat, showFFloat)
import Text.Read (readMaybe)
import Web.Coach (Advice (..), coach)
import Web.Explain (explainHtml)

-- | An HTML attribute, the way the pages write them.
attr :: Text -> Text -> Attributes
attr = makeAttributes

-- | Rows or items shown before the rest are summarised.
displayLimit :: Int
displayLimit = 200

-- | Points drawn in a chart before they are thinned.
chartLimit :: Int
chartLimit = 2000

thousands :: Int -> Text
thousands n = T.pack (if n < 0 then '-' : go (show (negate n)) else go (show n))
  where
    go s = let (h, t) = splitAt (length s `mod` 3) s in strip (h <> concatMap (',' :) (chunks t))
    chunks [] = []
    chunks xs = let (a, b) = splitAt 3 xs in a : chunks b
    strip = \case (',' : r) -> r; r -> r

-- | What kind of thing a value is, in a few words.
shapeLine :: Value -> Text
shapeLine = \case
    v | Just (_, payload) <- viewOf v -> shapeLine payload
    VTable t -> thousands (tableRows t) <> " rows × " <> thousands (length (tableCols t)) <> " columns"
    VDict k _ -> "dictionary of " <> thousands (countValue k)
    v@(VVec _) -> thousands (countValue v) <> " " <> typeName v
    VList xs -> "list of " <> thousands (V.length xs)
    v -> typeName v

{- | A chart: its kind, the series name, labels, values, and a note when the
points were thinned.
-}
data Chart = Chart
    { chartKind :: Text
    , chartName :: Text
    , chartLabels :: [Text]
    , chartValues :: [A.Value]
    , chartNote :: Maybe Text
    , chartRows :: [[A.Value]]
    -- ^ for a grid or stacked waves: one list of numbers per row
    , chartXName :: Text
    , chartYName :: Text
    , chartYLabels :: [Text]
    -- ^ for a grid whose rows carry physical y labels; [] means index rows
    }

chartJson :: Chart -> A.Value
chartJson c =
    A.object
        [ "kind" .= chartKind c
        , "name" .= chartName c
        , "labels" .= chartLabels c
        , "yLabels" .= chartYLabels c
        , "values" .= chartValues c
        , "rows" .= chartRows c
        , "xName" .= chartXName c
        , "yName" .= chartYName c
        ]

{- | What a chart says on its canvas for a reader who cannot see it: the
kind, what is plotted, the axes, and any honesty note about thinning.
-}
chartAria :: Chart -> Text
chartAria c =
    "chart: " <> chartKind c <> " of " <> chartAmount <> chartAxisLess
  where
    chartAmount = case chartKind c of
        "heat" ->
            T.pack (show (length (chartRows c)))
                <> " rows by "
                <> T.pack (show (length (fromMaybe [] (firstRow (chartRows c)))))
                <> " columns"
        "path" -> T.pack (show (length (chartValues c))) <> " points"
        "turtle" -> "a turtle path"
        _ -> T.pack (show (length (chartValues c))) <> " values"
    chartAxisLess = case (chartXName c, chartYName c) of
        ("", "") -> ""
        (x, "") -> " · x " <> x
        ("", y) -> " · y " <> y
        (x, y) -> " · x " <> x <> ", y " <> y
    firstRow rows = case rows of
        (r : _) -> Just r
        [] -> Nothing

{- | A finished evaluation: the value, a chart when it suits one, and how
long it took.
-}
renderResult :: Text -> Value -> Double -> [Step] -> Html ()
renderResult = renderResultScoped ""

-- | The same, and also the quiet teaching notes the evaluation left.
renderResultWithNotes :: Text -> Value -> Double -> [Step] -> [Text] -> Html ()
renderResultWithNotes = renderResultScopedWithNotes ""

{- | The same, in a scope: every element id the fragment carries is
suffixed, so a page can hold several results — a worksheet's cells, the
experiments' cards — each with its own chart and its own steps that play.
The empty scope is the console's own.
-}
renderResultScoped :: Text -> Text -> Value -> Double -> [Step] -> Html ()
renderResultScoped scope src v ms steps = renderResultScopedWithNotes scope src v ms steps []

renderResultScopedWithNotes :: Text -> Text -> Value -> Double -> [Step] -> [Text] -> Html ()
renderResultScopedWithNotes scope src v ms steps notes =
    div_ ([class_ "bg-white rounded-lg shadow p-4", attr "data-scope" scope, attr "data-gw-result" ""] <> [id_ ("result" <> scope) | not (T.null scope)]) $ do
        let chart = chartFor v
        -- The picture leads when a value has one: the data sits below it
        -- (bounded, in every shape) instead of pushing the chart down.
        forM_ chart $ \c -> do
            div_
                [ id_ (scopedId "chart" scope)
                , class_ "chart-box"
                , style_ ("height: " <> chartHeight c <> "px")
                , attr "role" "img"
                , attr "aria-label" (chartAria c)
                ]
                mempty
            forM_ (chartNote c) (p_ [class_ "text-xs text-gray-500 mt-1"] . toHtml)
            script_ [id_ (scopedId "chart-data" scope), type_ "application/json"] (jsonForScript (chartJson c))
            script_ ("renderChart('" <> scopedId "chart" scope <> "', '" <> scopedId "chart-data" scope <> "');" :: Text)
        div_ [class_ ("result-data" <> if isJust chart then " mt-4" else "")] (valueHtml v)
        p_ [class_ "text-xs text-gray-500 mt-3"] (toHtml (shapeLine v <> " · " <> T.pack (show (round ms :: Int)) <> " ms"))
        forM_ notes $ \n ->
            div_ [class_ "coach-note mt-3 border-t border-gray-100 pt-3 text-sm text-gray-700"] (p_ (codeSpans n))
        explainHtml src (Just v) steps
        stepsHtml scope steps

{- | An element id inside a scope: @chart@ and scope @c3@ give
@chart-c3@; the console's own empty scope keeps the bare name. The scope
is trusted only as far as it is a plain word — the server refuses
anything else before it reaches here.
-}
scopedId :: Text -> Text -> Text
scopedId base scope = if T.null scope then base else base <> "-" <> scope

{- | How the expression was worked out: each application it made, in the
order it happened, with what it gave. Shown folded away, and only when there
is more than one step to see.
-}
stepsHtml :: Text -> [Step] -> Html ()
stepsHtml scope steps =
    when (length steps > 1) $
        details_ [class_ "mt-3 steps"] $ do
            summary_ [class_ "text-sm text-gray-500 hover:text-gray-900"] (toHtml ("Steps, right to left (" <> T.pack (show (length steps)) <> ")"))
            div_ [class_ "flex justify-end"] $
                button_ [type_ "button", class_ "play-steps text-xs text-accent-600 hover:underline"] "Play the steps"
            forM_ (listToMaybe steps) $ \firstStep ->
                unless (T.null (stSource firstStep)) $
                    div_ [class_ "mt-2"] $ do
                        p_ [class_ "text-xs text-gray-500"] "Source"
                        pre_
                            [ class_ "steps-source mono text-sm bg-muted-50 rounded p-2 mt-1 whitespace-pre-wrap"
                            , attr "aria-label" "Source expression"
                            ]
                            (toHtml (stSource firstStep))
            table_ [class_ "text-sm mt-2"] $
                tbody_ $
                    forM_ (zip [0 :: Int ..] steps) $ \(idx, step) ->
                        tr_
                            [ class_ "border-b border-gray-100 step-row"
                            , attr "data-step" (T.pack (show idx))
                            , attr "tabindex" "0"
                            ]
                            $ do
                                td_ [class_ "pr-3 py-1 text-gray-500 tabular-nums"] (toHtml (show (idx + 1)))
                                td_ [class_ "pr-3 py-1 mono text-gray-700"] (toHtml (stText step))
                                td_ [class_ "py-1 mono text-gray-900"] (toHtml (stepValue (stValue step)))
                                td_ [class_ "pl-3 py-1 text-xs text-gray-500"] (toHtml (stRule step))
            script_ [id_ (scopedId "steps-data" scope), type_ "application/json", class_ "steps-data"] (jsonForScript (A.toJSON (map stepOf steps)))
  where
    stepOf step =
        A.object
            [ "expr" .= stText step
            , "rule" .= stRule step
            , "span" .= maybe A.Null (\(a, b) -> A.toJSON [a, b]) (stSpan step)
            , "chart" .= fromMaybe A.Null (chartSpec (stValue step))
            ]
    stepValue val = case val of
        VTable _ -> shapeLine val
        _ | countValue val > 12 -> shapeLine val
        _ -> renderValue val

-- | JSON that is safe inside a script element.
jsonForScript :: A.Value -> Text
jsonForScript = T.replace "<" "\\u003c" . TL.toStrict . TLE.decodeUtf8 . A.encode

-- | The quiet note above a live preview: what it is, and that it keeps nothing.
previewNote :: Html ()
previewNote = p_ [class_ "text-xs text-gray-400 mt-2 preview-note"] "preview — kept only when you press Run"

{- | A problem found while typing, shown quietly; the Run button will say it
louder if it still stands.
-}
renderPreviewCard :: Text -> EvalError -> Html ()
renderPreviewCard _src e =
    div_ [class_ "bg-white rounded-lg shadow p-4 border border-gray-200"] $ do
        span_ [class_ "inline-flex rounded px-2 text-xs font-medium bg-gray-100 text-gray-500"] (toHtml ("preview · " <> kindName (errKind e)))
        p_ [class_ "mono text-sm text-gray-600 mt-2 value-wrap"] (toHtml (errMessage e))

{- | The numbers the line was written with, as drag chips — or a keyboard can
step, with the arrow keys, Shift for the fine step. Each chip can open a
native slider, number field and fine step, so touch needs no hidden
modifier and repeated literals rewrite by their source span.
-}
scrubRow :: Text -> Html ()
scrubRow src =
    unless (null picks)
        $ div_
            [ class_ "scrub-row mt-3 flex flex-wrap items-center gap-2"
            , attr "role" "group"
            , attr "aria-label" "Adjust numbers in the expression"
            ]
        $ do
            span_ [class_ "text-xs text-gray-500"] "adjust:"
            forM_ (zip [0 :: Int ..] picks) $ \(nth, (start, end, tok)) ->
                scrubWidget nth (utf16Offset src start) (utf16Offset src end) tok
  where
    picks = take 8 (sourceNumberSpans src)

-- | Text character offsets are code points; the browser slices UTF-16 units.
utf16Offset :: Text -> Int -> Int
utf16Offset src n = T.foldl' (\acc c -> acc + if ord c > 0xFFFF then 2 else 1) 0 (T.take n src)

{- | Bounds for a numeric literal's fine slider, derived from its written
precision and magnitude. The drag chip itself stays unbounded.
-}
data ScrubSpec = ScrubSpec
    { scValue :: Double
    , scDecimals :: Int
    , scStep :: Double
    , scMin :: Double
    , scMax :: Double
    }

scrubSpec :: Text -> ScrubSpec
scrubSpec tok =
    ScrubSpec
        { scValue = val
        , scDecimals = decimals
        , scStep = step
        , scMin = roundBound (-1) (val - span')
        , scMax = roundBound 1 (val + span')
        }
  where
    val = finite 0 (fromMaybe 0 (readMaybe (T.unpack (normaliseExponent tok))))
    normaliseExponent :: Text -> Text
    normaliseExponent t = T.replace "e+" "e" (T.replace "E" "e" t)
    (mantissa, expPart) = case T.break (\c -> c == 'e' || c == 'E') tok of
        (m, rest) ->
            ( m
            , if T.null rest
                then 0
                else fromMaybe 0 (readMaybe (T.unpack (fromMaybe (T.drop 1 rest) (T.stripPrefix "+" (T.drop 1 rest)))) :: Maybe Int)
            )
    fracDigits = case T.splitOn "." mantissa of
        [_, f] -> T.length f
        _ -> 0
    decimals = max 0 (min 15 (fracDigits - expPart))
    step = 10 ^^ negate decimals
    magnitude = abs val
    order = finite 1 (if magnitude > 0 then 10 ** fromIntegral (floor (logBase 10 magnitude) :: Int) else 1)
    rawSpan = max (step * 10) (order * if order >= 100 then 2 else 5)
    span' = finite (max (step * 10) (magnitude * 0.5)) rawSpan
    finite :: Double -> Double -> Double
    finite fallback x = if isNaN x || isInfinite x then fallback else x
    roundBound :: Int -> Double -> Double
    roundBound dir x =
        let q = x / step
         in if isNaN q || isInfinite q || abs q > 1.0e15
                then x
                else finite x (fromIntegral ((if dir < 0 then floor else ceiling) q :: Integer) * step)

numText :: Int -> Double -> Text
numText d x
    | abs x >= 1.0e21 = T.pack (showEFloat Nothing x "")
    | otherwise = T.pack (showFFloat (Just d) x "")

scrubWidget :: Int -> Int -> Int -> Text -> Html ()
scrubWidget nth start end tok =
    div_ [class_ "scrub-widget", attr "data-scrub-widget" ""] $ do
        button_
            [ type_ "button"
            , class_ "scrub mono text-sm"
            , attr "data-tok" tok
            , attr "data-nth" (T.pack (show nth))
            , attr "data-start" (T.pack (show start))
            , attr "data-end" (T.pack (show end))
            , title_ "drag sideways, or use the arrow keys — Shift steps finely"
            , attr "aria-label" ("the number " <> tok <> ", draggable or arrow-key adjustable")
            ]
            $ do
                span_ [class_ "scrub-grip", attr "aria-hidden" "true"] "⇔"
                span_ [class_ "scrub-value"] (toHtml tok)
        button_
            [ type_ "button"
            , class_ "scrub-toggle"
            , attr "aria-expanded" "false"
            , attr "aria-controls" panelId
            , attr "aria-label" ("Open fine controls for " <> tok)
            , title_ "Fine controls: slider, number, nudge"
            ]
            "▾"
        div_ [id_ panelId, class_ "scrub-panel", attr "hidden" "hidden"] $ do
            div_ [class_ "scrub-panel-row"] $ do
                button_ [type_ "button", class_ "scrub-nudge", attr "data-scrub-nudge" "-1", attr "aria-label" "Decrease"] "−"
                input_
                    [ type_ "range"
                    , class_ "scrub-range gw-range"
                    , attr "data-scrub-range" ""
                    , attr "data-default" tok
                    , attr "min" (numText (scDecimals spec) (scMin spec))
                    , attr "max" (numText (scDecimals spec) (scMax spec))
                    , attr "step" (numText (scDecimals spec) (scStep spec))
                    , value_ (numText (scDecimals spec) (scValue spec))
                    , attr "aria-label" ("slider for the number " <> tok)
                    ]
                button_ [type_ "button", class_ "scrub-nudge", attr "data-scrub-nudge" "1", attr "aria-label" "Increase"] "+"
            div_ [class_ "scrub-panel-row"] $ do
                input_
                    [ type_ "number"
                    , class_ "scrub-input gw-input mono"
                    , attr "data-scrub-input" ""
                    , attr "step" (numText (scDecimals spec) (scStep spec))
                    , value_ tok
                    , attr "aria-label" ("value for the number " <> tok)
                    ]
                button_
                    [ type_ "button"
                    , class_ "gw-chip scrub-fine"
                    , attr "data-scrub-fine" ""
                    , attr "aria-pressed" "false"
                    , title_ "Use a ten times finer step"
                    ]
                    "Fine"
                button_
                    [ type_ "button"
                    , class_ "gw-chip"
                    , attr "data-scrub-reset" ""
                    , title_ "Back to the number as written"
                    ]
                    "Reset"
            p_ [class_ "scrub-hint"] (toHtml ("range " <> numText (scDecimals spec) (scMin spec) <> " … " <> numText (scDecimals spec) (scMax spec)))
  where
    spec = scrubSpec tok
    panelId = "scrub-panel-" <> T.pack (show nth)

renderErrorCard :: Text -> EvalError -> Html ()
renderErrorCard src e =
    div_ [class_ "bg-white rounded-lg shadow p-4 border border-accent-500"] $ do
        span_ [class_ "inline-flex rounded px-2 text-xs font-medium bg-bad-50 text-bad-500"] (toHtml (kindName (errKind e)))
        p_ [class_ "mono text-sm text-gray-900 mt-2 value-wrap"] (toHtml (errMessage e))
        forM_ (errPos e) $ \pos ->
            when (errKind e == ParseErr && not (T.null (T.strip src))) $
                pre_ [class_ "mono text-sm text-gray-500 mt-2"] (toHtml (upToErrorLine pos <> "\n" <> T.replicate (caretColumn pos) " " <> "^"))
        forM_ (coach src e) $ \a ->
            div_ [class_ "coach-note mt-3 border-t border-gray-100 pt-3 text-sm text-gray-700"] $ do
                p_ (codeSpans (adviceLine a))
                forM_ (adviceTry a) $ \line ->
                    button_
                        [ type_ "button"
                        , makeAttributes "data-expr" line
                        , title_ line
                        , class_ "mono text-xs text-accent-600 hover:text-accent-700 hover:underline mt-1"
                        ]
                        (toHtml ("try: " <> line))
  where
    -- the caret sits under the offending character of the line it is on
    upToErrorLine pos = let (before, after) = T.splitAt pos src in before <> T.takeWhile (/= '\n') after
    caretColumn pos = T.length (T.takeWhileEnd (/= '\n') (T.take pos src))

{- | Prose with @`code`@ spans: the text between backticks is shown as code,
the rest as text. The coaching lines, the Guide and the pages all speak this
way.
-}
codeSpans :: Text -> Html ()
codeSpans t =
    sequence_ [if odd i then code_ [class_ "mono text-gray-900"] (toHtml piece) else toHtml piece | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)]

atomCell :: Value -> Html ()
atomCell v
    | isNullAtom v = span_ [class_ "null"] "null"
    | otherwise = case v of
        VText t -> toHtml t
        _ -> toHtml (renderAtom v)

{- | Numeric metadata for a value that can be tweened or highlighted after a
swap. The prompt format stays the server's; the raw number lets the client
interpolate without parsing commas or quotes.
-}
numericAttrs :: Maybe Text -> Bool -> Value -> [Attributes]
numericAttrs key tween v = case numericRaw v of
    Just raw ->
        [attr "data-gw-num" raw]
            <> [attr "data-gw-key" k | Just k <- [key]]
            <> [attr "data-gw-tween" "true" | tween]
    Nothing -> []
  where
    numericRaw = \case
        VInt n | n /= nullInt -> Just (T.pack (show n))
        VFloat d | not (isNaN d) && not (isInfinite d) -> Just (T.pack (show d))
        _ -> Nothing

numericCol :: Column -> Bool
numericCol = \case CInt _ -> True; CFloat _ -> True; _ -> False

truncated :: Int -> Html ()
truncated n =
    when (n > displayLimit) $
        p_ [class_ "text-xs text-gray-500 mt-2"] (toHtml ("showing " <> thousands displayLimit <> " of " <> thousands n))

valueHtml :: Value -> Html ()
valueHtml = \case
    v | Just (_, payload) <- viewOf v -> valueHtml payload
    VTable (Table cs) -> do
        let n = case cs of [] -> 0; ((_, c) : _) -> colLen c
            shown = min n displayLimit
        div_ [class_ "result-scroll"] $
            table_ [class_ "min-w-full text-sm"] $ do
                thead_ $ tr_ $ forM_ cs $ \(name, c) ->
                    th_ [class_ ("px-3 py-2 font-medium text-gray-500 border-b " <> align c)] (toHtml name)
                tbody_ $ forM_ [0 .. shown - 1] $ \i ->
                    tr_ [class_ "border-b border-gray-100"] $ forM_ (zip [0 :: Int ..] cs) $ \(ci, (_, c)) ->
                        let cell = colIndex c i
                            key = Just ("t:" <> T.pack (show ci) <> ":" <> T.pack (show i))
                         in td_ (class_ ("px-3 py-1 mono whitespace-nowrap " <> align c) : numericAttrs key False cell) (atomCell cell)
        when (n == 0) (p_ [class_ "text-sm text-gray-500 mt-2"] "No rows.")
        truncated n
    VDict k v -> do
        let ks = items k; vs = items v; n = length ks
        div_ [class_ "result-scroll"] $
            table_ [class_ "min-w-full text-sm"] $
                tbody_ $
                    forM_ (zip [0 :: Int ..] (take displayLimit (zip ks vs))) $ \(i, (key, val)) ->
                        tr_ [class_ "border-b border-gray-100"] $ do
                            td_ [class_ "px-3 py-1 mono font-medium text-gray-700 whitespace-nowrap"] (inline key)
                            td_ [class_ "px-3 py-1 mono"] (inlineKeyed (Just ("d:" <> T.pack (show i))) val)
        truncated n
    VVec c -> do
        let n = colLen c
        div_ [class_ "result-scroll"] $
            if n == 0
                then p_ [class_ "mono text-sm text-gray-500"] "(empty)"
                else p_ [class_ "mono text-sm value-wrap"] (toHtml (renderValue (VVec (colSlice 0 (min n displayLimit) c))))
        unless (n <= displayLimit) (truncated n)
    VList xs -> do
        div_ [class_ "result-scroll"] $ do
            forM_ (zip [0 :: Int ..] (V.toList (V.take displayLimit xs))) $ \(i, x) ->
                p_ [class_ "mono text-sm value-wrap"] (inlineKeyed (Just ("l:" <> T.pack (show i))) x)
            when (V.null xs) (p_ [class_ "mono text-sm text-gray-500"] "(empty)")
        truncated (V.length xs)
    VText t | T.any (== '\n') t -> pre_ [class_ "mono text-sm"] (toHtml t)
    VText t -> p_ [class_ "mono text-lg value-wrap"] (toHtml t)
    v ->
        p_ ([class_ "mono text-2xl"] <> numericAttrs (Just "scalar") True v) $
            if isNullAtom v then span_ [class_ "null"] "null" else toHtml (renderAtom v)
  where
    align c = if numericCol c then "text-right tabular-nums" else "text-left"
    inline v
        | isAtom v = case v of VFun _ -> toHtml (renderValue v); _ -> atomCell v
        | countValue v > 20 = toHtml (shapeLine v)
        | otherwise = toHtml (renderValue v)
    inlineKeyed key v
        | isAtom v = case v of
            VFun _ -> toHtml (renderValue v)
            _ -> span_ (numericAttrs key True v) (atomCell v)
        | countValue v > 20 = toHtml (shapeLine v)
        | otherwise = toHtml (renderValue v)

-- | When a value carries a note on how to draw it: the way, and the value itself.
viewOf :: Value -> Maybe (Text, Value)
viewOf = \case
    VDict (VVec (CText ks)) (VList vs)
        | V.toList ks == ["view", "data"], [VText view, payload] <- V.toList vs -> Just (view, payload)
    _ -> Nothing

chartHeight :: Chart -> Text
chartHeight c = case chartKind c of
    "heat" -> T.pack (show (min 520 (80 + 38 * length (chartRows c))))
    "waves" -> T.pack (show (min 560 (40 + 70 * length (chartRows c))))
    "circle" -> "340"
    "turtle" -> "380"
    "path" -> "300"
    "ruler" -> "140"
    _ -> "260"

-- | The chart data for a value, as JSON, when it has an obvious chart.
chartSpec :: Value -> Maybe A.Value
chartSpec = fmap chartJson . chartFor

{- | A line for a numeric vector; bars (or a line, when there are many) for
labels against numbers. More points than 'chartLimit' are thinned evenly.
And a list of two-number vectors is a list of points — the walk downhill, a
function's pairs — drawn as a path, y against x: the input axis where it
belongs, instead of positions.
-}
chartFor :: Value -> Maybe Chart
chartFor = \case
    -- a way of looking was asked for: see the words grid, circle, waves and ruler
    v | Just (view, payload) <- viewOf v -> case (view, payload) of
        ("grid", payload')
            | Just (rowsVal, mx, my, mxName, myName) <- gridPayload payload'
            , VList rows <- rowsVal
            , Just nums <- mapM vectorNumbers (V.toList rows)
            , not (null nums) ->
                Just (gridChart nums mx my mxName myName)
        ("waves", VList rows) | Just nums <- mapM vectorNumbers (V.toList rows), not (null nums) -> Just (Chart "waves" "value" [] [] (thinNote nums) (map thinRow nums) "index" "wave" [])
        ("circle", VDict k (VVec c)) | Just ys <- numbers c -> Just (Chart "circle" "value" (map label (items k)) ys Nothing [] "turn" "value" [])
        ("circle", VVec c) | Just ys <- numbers c -> Just (Chart "circle" "value" (map (const "") ys) ys Nothing [] "turn" "value" [])
        ("ruler", VDict k (VVec c)) | Just ys <- numbers c -> Just (Chart "ruler" "value" (map label (items k)) ys Nothing [] "position" "value" [])
        ("ruler", VVec c) | Just ys <- numbers c -> Just (Chart "ruler" "value" (map (const "") ys) ys Nothing [] "position" "value" [])
        ("turtle", VList vs)
            | V.length vs == 2
            , VVec xs <- vs V.! 0
            , VVec ys <- vs V.! 1
            , Just px <- numbers xs
            , Just py <- numbers ys ->
                Just (Chart "turtle" "value" [] [] Nothing [px, py] "x" "y" [])
        _ -> chartFor payload
    -- a list of two-number vectors is a list of points: the walk downhill,
    -- a function's pairs — drawn y against x, the input on the axis where
    -- it belongs. A flat vector stays a series against positions; only
    -- pairs are points.
    VList xs
        | V.length xs >= 2
        , Just pts <- mapM pairOf (V.toList xs) ->
            Just (pathChart pts)
    VVec c | Just ys <- numbers c, length ys >= 2 -> Just (chart "line" "value" "index" "value" (map (T.pack . show) [0 .. length ys - 1]) ys)
    VTable (Table [(xname, labels), (name, c)]) | Just ys <- numbers c, length ys >= 2 -> Just (labelled xname name (map label (colItems labels)) ys)
    VDict k (VVec c) | Just ys <- numbers c, length ys >= 2, all isAtom (items k) -> Just (labelled "key" "value" (map label (items k)) ys)
    _ -> Nothing
  where
    vectorNumbers = \case VVec c -> numbers c; _ -> Nothing
    thinRow ys = let step = (length ys + 399) `div` 400 in if step <= 1 then ys else [y | (i, y) <- zip [0 :: Int ..] ys, i `mod` step == 0]
    thinNote nums = if any ((> 400) . length) nums then Just "each wave is drawn from at most 400 of its points" else Nothing
    labelled xname name ls ys = chart (if length ys <= 50 then "bar" else "line") name xname name ls ys
    label v = case v of VText t -> t; _ -> renderAtom v
    numbers :: Column -> Maybe [A.Value]
    numbers = \case
        CInt v -> Just [if x == nullInt then A.Null else A.toJSON x | x <- U.toList v]
        CFloat v -> Just [if isNaN x || isInfinite x then A.Null else A.toJSON x | x <- U.toList v]
        _ -> Nothing
    pairOf :: Value -> Maybe (A.Value, A.Value)
    pairOf = \case
        VVec c | Just ns <- numbers c -> case ns of [x, y] -> Just (x, y); _ -> Nothing
        _ -> Nothing
    pathChart :: [(A.Value, A.Value)] -> Chart
    pathChart pts =
        let n = length pts
            step = (n + chartLimit - 1) `div` chartLimit
            thinPs = if step <= 1 then pts else [p | (i, p) <- zip [0 :: Int ..] pts, i `mod` step == 0]
            note = if step <= 1 then Nothing else Just ("the path is drawn from 1 point in every " <> thousands step <> ", of " <> thousands n)
         in Chart "path" "value" [] (map (\(x, y) -> A.toJSON [x, y]) thinPs) note [] "x" "y" []
    chart :: Text -> Text -> Text -> Text -> [Text] -> [A.Value] -> Chart
    chart kind name xname yname ls ys =
        let n = length ys
            step = (n + chartLimit - 1) `div` chartLimit
            thin :: [a] -> [a]
            thin xs = if step <= 1 then xs else [x | (i, x) <- zip [0 :: Int ..] xs, i `mod` step == 0]
            note = if step <= 1 then Nothing else Just ("chart shows 1 point in every " <> thousands step <> ", of " <> thousands n)
         in Chart kind name (thin ls) (thin ys) note [] xname yname []
    -- A grid may be a bare list of rows, or a dictionary carrying the
    -- physical coordinates and names of its axes:
    -- ("data";"x";"y";"xName";"yName")!(rows;xs;ys;"re";"im").
    gridPayload :: Value -> Maybe (Value, Maybe Value, Maybe Value, Maybe Value, Maybe Value)
    gridPayload = \case
        VList rows -> Just (VList rows, Nothing, Nothing, Nothing, Nothing)
        VDict k v ->
            let kvs = zip (items k) (items v)
                get name = case [x | (key, x) <- kvs, keyName key == Just name] of
                    (x : _) -> Just x
                    [] -> Nothing
             in case get "data" of
                    Just rows -> Just (rows, get "x", get "y", get "xName", get "yName")
                    Nothing -> Nothing
        _ -> Nothing
    keyName = \case
        VText t -> Just t
        _ -> Nothing
    axisLabels = \case
        VVec c -> Just (map label (colItems c))
        _ -> Nothing
    gridChart rowsValues mx my mxName myName =
        let ncols = case rowsValues of (r : _) -> length r; [] -> 0
            nrows = length rowsValues
            xl = fromMaybe [] (mx >>= axisLabels)
            yl = fromMaybe [] (my >>= axisLabels)
            xl' = if length xl == ncols then xl else []
            yl' = if length yl == nrows then yl else []
            nameOf def maybeName = fromMaybe def (maybeName >>= keyName)
            xname = nameOf (if null xl' then "column" else "x") mxName
            yname = nameOf (if null yl' then "row" else "y") myName
         in Chart "heat" "value" xl' [] Nothing rowsValues xname yname yl'
