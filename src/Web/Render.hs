-- | Values as HTML, and the data for a chart when a value suits one.
module Web.Render (
    renderResult,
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
) where

import Array.Error
import Array.Syntax (sourceNumbers)
import Array.Value
import Control.Monad (forM_, unless, when)
import Data.Aeson ((.=))
import Data.Aeson qualified as A
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Lazy qualified as TL
import Data.Text.Lazy.Encoding qualified as TLE
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Lucid
import Lucid.Base (makeAttributes)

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
    }

chartJson :: Chart -> A.Value
chartJson c = A.object ["kind" .= chartKind c, "name" .= chartName c, "labels" .= chartLabels c, "values" .= chartValues c, "rows" .= chartRows c]

{- | A finished evaluation: the value, a chart when it suits one, and how
long it took.
-}
renderResult :: Value -> Double -> [(Text, Value)] -> Html ()
renderResult v ms steps =
    div_ [class_ "bg-white rounded-lg shadow p-4"] $ do
        valueHtml v
        forM_ (chartFor v) $ \c -> do
            div_ [id_ "chart", class_ "mt-4", style_ ("height: " <> chartHeight c <> "px")] mempty
            forM_ (chartNote c) (p_ [class_ "text-xs text-gray-500 mt-1"] . toHtml)
            script_ [id_ "chart-data", type_ "application/json"] (jsonForScript (chartJson c))
            script_ ("renderChart('chart', 'chart-data');" :: Text)
        p_ [class_ "text-xs text-gray-500 mt-3"] (toHtml (shapeLine v <> " · " <> T.pack (show (round ms :: Int)) <> " ms"))
        stepsHtml steps

{- | How the expression was worked out: each application it made, in the
order it happened, with what it gave. Shown folded away, and only when there
is more than one step to see.
-}
stepsHtml :: [(Text, Value)] -> Html ()
stepsHtml steps =
    when (length steps > 1) $
        details_ [class_ "mt-3 steps"] $ do
            summary_ [class_ "text-sm text-gray-500 hover:text-gray-900"] (toHtml ("Steps, right to left (" <> T.pack (show (length steps)) <> ")"))
            div_ [class_ "flex justify-end"] $
                button_ [type_ "button", id_ "play-steps", class_ "text-xs text-accent-600 hover:underline"] "Play the steps"
            table_ [class_ "text-sm mt-2"] $
                tbody_ $
                    forM_ (zip [1 :: Int ..] steps) $ \(i, (src, val)) -> tr_ [class_ "border-b border-gray-100 step-row"] $ do
                        td_ [class_ "pr-3 py-1 text-gray-500 tabular-nums"] (toHtml (show i))
                        td_ [class_ "pr-3 py-1 mono text-gray-700"] (toHtml src)
                        td_ [class_ "py-1 mono text-gray-900"] (toHtml (stepValue val))
            script_ [id_ "steps-data", type_ "application/json"] (jsonForScript (A.toJSON (map stepOf steps)))
  where
    stepOf (src, val) = A.object ["expr" .= src, "chart" .= fromMaybe A.Null (chartSpec val)]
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

{- | The numbers the line was written with, as chips a hand can drag. A drag
rewrites the line in the console; the value and the chart follow while it
moves, and letting go keeps the change like any run.
-}
scrubRow :: Text -> Html ()
scrubRow src =
    unless (null picks) $
        div_ [class_ "mt-3 flex flex-wrap items-center gap-2"] $ do
            span_ [class_ "text-xs text-gray-500"] "scrub:"
            forM_ picks $ \(nth, tok) ->
                button_
                    [ type_ "button"
                    , class_ "scrub mono text-sm"
                    , attr "data-tok" tok
                    , attr "data-nth" (T.pack (show nth))
                    , title_ "drag sideways to change this number; the console follows"
                    ]
                    (toHtml tok)
  where
    picks = take 8 (sourceNumbers src)
    attr = makeAttributes

renderErrorCard :: Text -> EvalError -> Html ()
renderErrorCard src e =
    div_ [class_ "bg-white rounded-lg shadow p-4 border border-accent-500"] $ do
        span_ [class_ "inline-flex rounded px-2 text-xs font-medium bg-bad-50 text-bad-500"] (toHtml (kindName (errKind e)))
        p_ [class_ "mono text-sm text-gray-900 mt-2 value-wrap"] (toHtml (errMessage e))
        forM_ (errPos e) $ \pos ->
            when (errKind e == ParseErr && not (T.null (T.strip src))) $
                pre_ [class_ "mono text-sm text-gray-500 mt-2"] (toHtml (upToErrorLine pos <> "\n" <> T.replicate (caretColumn pos) " " <> "^"))
  where
    -- the caret sits under the offending character of the line it is on
    upToErrorLine pos = let (before, after) = T.splitAt pos src in before <> T.takeWhile (/= '\n') after
    caretColumn pos = T.length (T.takeWhileEnd (/= '\n') (T.take pos src))

atomCell :: Value -> Html ()
atomCell v
    | isNullAtom v = span_ [class_ "null"] "null"
    | otherwise = case v of
        VText t -> toHtml t
        _ -> toHtml (renderAtom v)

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
                    tr_ [class_ "border-b border-gray-100"] $ forM_ cs $ \(_, c) ->
                        td_ [class_ ("px-3 py-1 mono whitespace-nowrap " <> align c)] (atomCell (colIndex c i))
        when (n == 0) (p_ [class_ "text-sm text-gray-500 mt-2"] "No rows.")
        truncated n
    VDict k v -> do
        let ks = items k; vs = items v; n = length ks
        div_ [class_ "result-scroll"] $
            table_ [class_ "min-w-full text-sm"] $
                tbody_ $
                    forM_ (take displayLimit (zip ks vs)) $ \(key, val) ->
                        tr_ [class_ "border-b border-gray-100"] $ do
                            td_ [class_ "px-3 py-1 mono font-medium text-gray-700 whitespace-nowrap"] (inline key)
                            td_ [class_ "px-3 py-1 mono"] (inline val)
        truncated n
    VVec c -> do
        let n = colLen c
        if n == 0
            then p_ [class_ "mono text-sm text-gray-500"] "(empty)"
            else p_ [class_ "mono text-sm value-wrap"] (toHtml (renderValue (VVec (colSlice 0 (min n displayLimit) c))))
        unless (n <= displayLimit) (truncated n)
    VList xs -> do
        forM_ (V.take displayLimit xs) $ \x -> p_ [class_ "mono text-sm value-wrap"] (inline x)
        when (V.null xs) (p_ [class_ "mono text-sm text-gray-500"] "(empty)")
        truncated (V.length xs)
    VText t | T.any (== '\n') t -> pre_ [class_ "mono text-sm"] (toHtml t)
    VText t -> p_ [class_ "mono text-lg value-wrap"] (toHtml t)
    v -> p_ [class_ "mono text-2xl"] (if isNullAtom v then span_ [class_ "null"] "null" else toHtml (renderAtom v))
  where
    align c = if numericCol c then "text-right tabular-nums" else "text-left"
    inline v
        | isAtom v = case v of VFun _ -> toHtml (renderValue v); _ -> atomCell v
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
    "ruler" -> "140"
    _ -> "260"

-- | The chart data for a value, as JSON, when it has an obvious chart.
chartSpec :: Value -> Maybe A.Value
chartSpec = fmap chartJson . chartFor

{- | A line for a numeric vector; bars (or a line, when there are many) for
labels against numbers. More points than 'chartLimit' are thinned evenly.
-}
chartFor :: Value -> Maybe Chart
chartFor = \case
    -- a way of looking was asked for: see the words grid, circle, waves and ruler
    v | Just (view, payload) <- viewOf v -> case (view, payload) of
        ("grid", VList rows) | Just nums <- mapM vectorNumbers (V.toList rows), not (null nums) -> Just (Chart "heat" "value" [] [] Nothing nums)
        ("waves", VList rows) | Just nums <- mapM vectorNumbers (V.toList rows), not (null nums) -> Just (Chart "waves" "value" [] [] (thinNote nums) (map thinRow nums))
        ("circle", VDict k (VVec c)) | Just ys <- numbers c -> Just (Chart "circle" "value" (map label (items k)) ys Nothing [])
        ("circle", VVec c) | Just ys <- numbers c -> Just (Chart "circle" "value" (map (const "") ys) ys Nothing [])
        ("ruler", VDict k (VVec c)) | Just ys <- numbers c -> Just (Chart "ruler" "value" (map label (items k)) ys Nothing [])
        ("ruler", VVec c) | Just ys <- numbers c -> Just (Chart "ruler" "value" (map (const "") ys) ys Nothing [])
        ("turtle", VList vs)
            | V.length vs == 2
            , VVec xs <- vs V.! 0
            , VVec ys <- vs V.! 1
            , Just px <- numbers xs
            , Just py <- numbers ys ->
                Just (Chart "turtle" "value" [] [] Nothing [px, py])
        _ -> chartFor payload
    VVec c | Just ys <- numbers c, length ys >= 2 -> Just (chart "line" "value" (map (T.pack . show) [0 .. length ys - 1]) ys)
    VTable (Table [(_, labels), (name, c)]) | Just ys <- numbers c, length ys >= 2 -> Just (labelled name (map label (colItems labels)) ys)
    VDict k (VVec c) | Just ys <- numbers c, length ys >= 2, all isAtom (items k) -> Just (labelled "value" (map label (items k)) ys)
    _ -> Nothing
  where
    vectorNumbers = \case VVec c -> numbers c; _ -> Nothing
    thinRow ys = let step = (length ys + 399) `div` 400 in if step <= 1 then ys else [y | (i, y) <- zip [0 :: Int ..] ys, i `mod` step == 0]
    thinNote nums = if any ((> 400) . length) nums then Just "each wave is drawn from at most 400 of its points" else Nothing
    labelled name ls ys = chart (if length ys <= 50 then "bar" else "line") name ls ys
    label v = case v of VText t -> t; _ -> renderAtom v
    numbers :: Column -> Maybe [A.Value]
    numbers = \case
        CInt v -> Just [if x == nullInt then A.Null else A.toJSON x | x <- U.toList v]
        CFloat v -> Just [if isNaN x || isInfinite x then A.Null else A.toJSON x | x <- U.toList v]
        _ -> Nothing
    chart :: Text -> Text -> [Text] -> [A.Value] -> Chart
    chart kind name ls ys =
        let n = length ys
            step = (n + chartLimit - 1) `div` chartLimit
            thin :: [a] -> [a]
            thin xs = if step <= 1 then xs else [x | (i, x) <- zip [0 :: Int ..] xs, i `mod` step == 0]
            note = if step <= 1 then Nothing else Just ("chart shows 1 point in every " <> thousands step <> ", of " <> thousands n)
         in Chart kind name (thin ls) (thin ys) note []
