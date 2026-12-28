{-# LANGUAGE OverloadedStrings #-}

{- | Explore: the microworld page. Two things live here.

The **experiments** are working lines with named knobs — the step size of a
descent, the turns of a turtle, the window of a moving average — rendered
as shells whose default result loads in its own request, then redrawn as a
knob moves. A scrub chip turns a number physical; a knob turns it into a
variable with a name, the way Victor's *Learnable Programming* says a
constant becomes something to vary.

The **worksheet** is a stack of cells over one shared session — the
sheet's — the way a script is one session: a name one cell defines, the
cells after it can use, and a cell that fails leaves the sheet as it was.
The console's session is untouched, and a fresh visit starts a fresh
sheet. A comparison is still the workflow — three what-ifs side by side,
kept, revisable, savable as a script.

Every quoted value here is computed by the server on the way out and
checked in WebSpec; the experiments' defaults and an alternate value are
run by a test before they ship.
-}
module Web.Explore (
    Experiment (..),
    Knob (..),
    experiments,
    findExperiment,
    fillKnobs,
    fillWith,
    exploreView,
    experimentCard,
    cell,
    maxSheetCount,
    loadSheetCells,
    saveSheetCells,
    forgetSheet,
    resetAllSheets,
    loadSheetSummaries,
) where

import Array.Store.DuckDB (Param (..), StoreHandle, queryTable, runSql)
import Array.Types (Column (..), Table (..))
import Control.Monad (forM_, unless)
import Data.Int (Int64)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Lucid
import Web.UI (attr, hx)
import Web.UI qualified as UI

{- | One named knob of an experiment: what it is called, the range a hand
can move it over, and where it starts. The numbers are carried as the
text the slider reads, so a step of @0.001@ keeps its decimals.
-}
data Knob = Knob
    { knobName :: Text
    , knobLabel :: Text
    , knobMin :: Text
    , knobMax :: Text
    , knobStep :: Text
    , knobStart :: Text
    , knobPresets :: [(Text, Text)]
    }

{- | One experiment: a title, a sentence of why it is worth moving, the
line itself with @{{name}}@ where a knob's value goes, and the knobs.
-}
data Experiment = Experiment
    { xId :: Text
    , xTitle :: Text
    , xBlurb :: Text
    , xTemplate :: Text
    , xKnobs :: [Knob]
    }

{- | The line of an experiment with every knob at its start — the line the
card opens with, and the line the tests run.
-}
fillKnobs :: Experiment -> Text
fillKnobs x = fillWith x []

{- | The line with the knobs set: the defaults first, then the caller's
values over them, each @{{name}}@ replaced.
-}
fillWith :: Experiment -> [(Text, Text)] -> Text
fillWith x overrides = foldl' step (xTemplate x) (starts <> overrides)
  where
    starts = [(knobName k, knobStart k) | k <- xKnobs x]
    step acc (name, v) = T.replace ("{{" <> name <> "}}") v acc

-- The experiments. Small, on toy data (the quick start's what-if reads the
-- sample auctions), each one checked at its default and at an alternate.

experiments :: [Experiment]
experiments =
    [ Experiment
        "x-descent"
        "Watch the loss fall"
        "The walk downhill on x squared from the books' first pages, with the step size and the number of steps as knobs. A step too small stalls; one too big overshoots and wobbles."
        "o: {[x] +/x*x}; o'{x-{{alpha}}*grad[o;x]}\\[{{steps}};1.0 1.0]"
        [ Knob "alpha" "step size" "0.001" "0.05" "0.001" "0.01" [("fine", "0.001"), ("steady", "0.01"), ("bold", "0.05")]
        , Knob "steps" "steps" "10" "200" "10" "50" [("50", "50"), ("100", "100"), ("200", "200")]
        ]
    , Experiment
        "x-turtle"
        "The turtle's turns"
        "Papert's turtle walks forward and turns, one number at a time. Five turns of 144 draw a star; two hundred turns of 89 draw the spiral. Move the angle one degree and watch the shape become another."
        "turtle {{turns}}#{{angle}}"
        [ Knob "turns" "turns" "3" "240" "1" "200" [("5", "5"), ("200", "200")]
        , Knob "angle" "angle" "30" "150" "1" "89" [("89 spiral", "89"), ("144 star", "144")]
        ]
    , Experiment
        "x-mavg"
        "Smoothing a walk"
        "A week's random walk and its moving average. A short window follows the noise; a long one follows the drift and lags behind the turns."
        "{{n}} mavg sums rand[7;500]-0.5"
        [ Knob "n" "window" "2" "60" "1" "25" [("5", "5"), ("25", "25"), ("60", "60")]
        ]
    , Experiment
        "x-dropout"
        "Dropout's zeroes"
        "The regularizer of the network chapter on sixty numbers: each is zeroed with probability p, and what survives is scaled so the average stays. Move p and watch the zeroes arrive."
        "dropout[1+til 60;{{p}};7]"
        [ Knob "p" "p" "0" "0.9" "0.1" "0.5" [("0", "0"), ("0.5", "0.5"), ("0.9", "0.9")]
        ]
    , Experiment
        "x-shade"
        "The what-if, as a knob"
        "The quick start's pricing question: of the auctions we won, how many would a lower bid have kept? The cut is the fraction of the bid given up. Reads the sample auctions table."
        "day: select from auctions where date=2026.01.05\nshade: {[t;cut] select kept: avg minwin<=(1-cut)*bid by exchange from t where won}\nshade[day;{{cut}}]"
        [ Knob "cut" "cut" "0" "0.5" "0.05" "0.1" [("0", "0"), ("0.1", "0.1"), ("0.25", "0.25"), ("0.5", "0.5")]
        ]
    , Experiment
        "x-comma"
        "Fifths, folded"
        "Stack perfect fifths and fold each stack into the octave it lands nearest: 702 cents is the fifth itself, and the line dips wherever a stack nearly closes. At twelve the overshoot is the Pythagorean comma, about 23.46 cents — the crack the circle of fifths never closes."
        "k: 1+til {{n}}\n1200*2 xlog ((1.5 xexp k)%2 xexp _((2 xlog 1.5)*k))"
        [ Knob "n" "fifths" "2" "24" "1" "12" [("12 comma", "12"), ("24", "24")]
        ]
    , Experiment
        "x-lambdoma"
        "Kayser's Lambdoma"
        "The harmonic and subharmonic series laid out as one table: across are the harmonics, down are the subharmonics, and each cell is their ratio. The diagonal is all 1, reciprocals mirror across it, and equal shades repeat across octaves. Move the size and watch Kayser's ratio table grow."
        "n: 1+til {{n}}\ngrid {n%x}'n"
        [ Knob "n" "size" "2" "12" "1" "8" [("8", "8"), ("12", "12")]
        ]
    , Experiment
        "x-spiral"
        "The poly-spiral"
        "A leg that grows: each side walks one step farther than the last, then turns by the same angle — the straight steps are zero turns, the corner is the angle. Ninety degrees draws a square shell; 144 draws a star. Move the knobs and watch the shell become another."
        "turns: ,/({((x-1)#0),{{angle}}}'1+til {{legs}})\nturtle turns"
        [ Knob "legs" "legs" "3" "40" "1" "24" [("24", "24"), ("40", "40")]
        , Knob "angle" "angle" "30" "150" "1" "90" [("90 square", "90"), ("144 star", "144")]
        ]
    , Experiment
        "x-net"
        "The network's step"
        "The softmax network of the books' third chapter at toy scale — sixty points, three classes, the gradient the book derives — trained by full-batch descent, and its loss curve. A small step size stalls; a large one overshoots and wobbles. This is the descent experiment wearing the books' own model."
        "g: gauss 120\nra: trans ((2 20) reshape ((-3+0.5*(g@til 20)),(3+0.5*(g@20+til 20))))\nrb: trans ((2 20) reshape ((3+0.5*(g@40+til 20)),(-3+0.5*(g@60+til 20))))\nrc: trans ((2 20) reshape ((0.5*(g@80+til 20)),(0.5*(g@100+til 20))))\nrows: ra,rb,rc\nt: (20#0),(20#1),(20#2)\nsm: {[z] e: exp z-max z; e%sum e}\nloss: {[wb] pp: sm'{x+wb@1}'(rows mm wb@0); -1*avg log 1.0e-12+{x@y}'[pp;t]}\noh: {(til 3)=x}\nloss'{[w] pp: sm'{x+w@1}'(rows mm w@0); d: pp-(oh't); g: ((1%count t)*(trans rows) mm d;{avg x}'(trans d)); ((w@0)-{{alpha}}*(g@0);(w@1)-{{alpha}}*(g@1))}\\[{{steps}};(((2 3) reshape gauss 6);3#0.0)]"
        [ Knob "alpha" "step size" "0.05" "2" "0.05" "0.5" [("0.05", "0.05"), ("0.5", "0.5"), ("2", "2")]
        , Knob "steps" "steps" "5" "100" "5" "30" [("30", "30"), ("100", "100")]
        ]
    , Experiment
        "x-mandel"
        "The Mandelbrot set"
        "The set drawn by z squared plus c, carried as pairs of reals and counted by a fold. Each cell is the number of steps before its orbit leaves radius 2; move the span and the step budget and watch the boundary sharpen. The lesson Escape time builds every line of it."
        "cmul: {[z;w] (((z@0)*(w@0))-(z@1)*(w@1);((z@0)*(w@1))+(z@1)*(w@0))}\nmodulus: {[z] sqrt (((z@0)*(z@0))+(z@1)*(z@1))}\nstep: {[c] {[z] cmul[z;z]+c}}\nesc: {[c;n] n&+/2.0>=modulus' (step[c])\\[n;0.0 0.0]}\nrow: {[re;y;n] {[c] esc[c;n]}' trans (re;(count re)#y)}\negrid: {[re;im;n] {[y] row[re;y;n]}'im}\nre: -{{span}}+((2*{{span}})%18)*til 19\nim: {{span}}-((2*{{span}})%18)*til 19\ngrid ((\"data\";\"x\";\"y\";\"xName\";\"yName\")!(egrid[re;im;{{steps}}];re;im;\"re\";\"im\"))"
        [ Knob "span" "span" "0.5" "2" "0.1" "1.5" [("1.5", "1.5"), ("2", "2")]
        , Knob "steps" "steps" "4" "24" "2" "12" [("12", "12"), ("24", "24")]
        ]
    , Experiment
        "x-gann-trend"
        "The trend rule, honestly"
        "Gann's simplest trend rule: be in the market while price is above its moving average, using yesterday's signal for tomorrow's move. The banked return is compared with the same number of days picked at random on the same seeded walk, averaged over twelve walks from the start seed. Move the window and position size, and change seed, to see the rule is not magic."
        "sg: {[seed;n] m: (n+1) div 2; r: rand[seed;2*m]; b: 0=(til 2*m) mod 2; u: r@&b; v: r@&~b; n#(((sqrt -2*log u)*cos 6.283185307179586*v),((sqrt -2*log u)*sin 6.283185307179586*v))}\nwalk: {[seed;n] 100+sums 0.5+sg[seed;n]}\npick: {[k;n;s] (til n) in k#idesc rand[s;n]}\nprule: {[seed] w: walk[seed;120]; ret: 1_ (w%prev w); pos: 119# (w>{{window}} mavg w); -1+*/1+(ret-1)*pos*{{size}}}\npctrl: {[seed] w: walk[seed;120]; ret: 1_ (w%prev w); k: sum 119# (w>{{window}} mavg w); rp: pick[k;count ret;seed+1000]; -1+*/1+(ret-1)*rp*{{size}}}\nsd: {{seed}}+til 12\n(\"rule\";\"random\")!(avg prule'sd;avg pctrl'sd)"
        [ Knob "seed" "start seed" "1" "30" "1" "1" [("1", "1"), ("10", "10"), ("20", "20")]
        , Knob "window" "trend window" "3" "30" "1" "10" [("5", "5"), ("10", "10"), ("20", "20")]
        , Knob "size" "position size" "0.25" "2" "0.25" "1" [("half", "0.5"), ("full", "1"), ("double", "2")]
        ]
    , Experiment
        "x-gann-retrace"
        "Buying the retracement"
        "Gann's range: wait until price has pulled back by a fraction of its recent high-low range, then be in the market for the next day's move. The random control takes the same number of days from the same seeded walks, averaged over twelve walks from seed 11. Move the retracement, range window and position size and watch the honest bar comparison."
        "sg: {[seed;n] m: (n+1) div 2; r: rand[seed;2*m]; b: 0=(til 2*m) mod 2; u: r@&b; v: r@&~b; n#(((sqrt -2*log u)*cos 6.283185307179586*v),((sqrt -2*log u)*sin 6.283185307179586*v))}\nwalk: {[seed;n] 100+sums 0.5+sg[seed;n]}\npick: {[k;n;s] (til n) in k#idesc rand[s;n]}\nhi: {[w] {{window}} mmax w}\nlo: {[w] {{window}} mmin w}\npos: {[w] w<hi[w]-{{retrace}}*(hi[w]-lo[w])}\nprule: {[seed] w: walk[seed;120]; ret: 1_ (w%prev w); q: 119# pos[w]; -1+*/1+(ret-1)*q*{{size}}}\npctrl: {[seed] w: walk[seed;120]; ret: 1_ (w%prev w); q: 119# pos[w]; k: sum q; rp: pick[k;count ret;seed+1000]; -1+*/1+(ret-1)*rp*{{size}}}\nsd: 11+til 12\n(\"rule\";\"random\")!(avg prule'sd;avg pctrl'sd)"
        [ Knob "retrace" "retracement" "0.1" "0.7" "0.002" "0.382" [("0.382", "0.382"), ("0.5", "0.5"), ("0.618", "0.618")]
        , Knob "window" "range window" "5" "30" "1" "20" [("10", "10"), ("20", "20"), ("30", "30")]
        , Knob "size" "position size" "0.25" "2" "0.25" "1" [("half", "0.5"), ("full", "1"), ("double", "2")]
        ]
    ]

-- | One experiment by its id, for the request that runs its default.
findExperiment :: Text -> Maybe Experiment
findExperiment eid = lookup eid [(xId x, x) | x <- experiments]

-- Worksheet persistence ------------------------------------------------------
-- The cells' text lives against the sheet id in a hidden store table, in
-- the same pattern as _progress and _guide_progress. At most maxSheetCount
-- sheets are kept, newest first; every write happens under the session lock
-- the server holds around its store work.

maxSheetCount :: Int
maxSheetCount = 4

ensureSheetCellsTable :: StoreHandle -> IO ()
ensureSheetCellsTable h =
    runSql h "CREATE TABLE IF NOT EXISTS _sheet_cells(sheet VARCHAR, pos BIGINT, src VARCHAR, touched BIGINT, PRIMARY KEY (sheet, pos))" []

-- | The saved cells of one sheet, in their order; empty when nothing is saved.
loadSheetCells :: StoreHandle -> Text -> IO [Text]
loadSheetCells h sheet = do
    ensureSheetCellsTable h
    Table cs <- queryTable h "SELECT src FROM _sheet_cells WHERE sheet = ? ORDER BY pos" [PText sheet]
    pure $ case lookup "src" cs of
        Just (CText v) -> V.toList v
        _ -> []

{- | Save a sheet's cells in order, touching it as newest, and keep only the
newest maxSheetCount sheets.
-}
saveSheetCells :: StoreHandle -> Text -> [Text] -> IO ()
saveSheetCells h sheet cells = do
    ensureSheetCellsTable h
    Table cs <- queryTable h "SELECT COALESCE(max(touched), 0) AS m FROM _sheet_cells" []
    let next = case lookup "m" cs of
            Just (CInt v) | not (U.null v) -> U.head v + 1
            _ -> 1
    runSql h "DELETE FROM _sheet_cells WHERE sheet = ?" [PText sheet]
    forM_ (zip [0 :: Int64 ..] cells) $ \(i, src) ->
        runSql
            h
            "INSERT INTO _sheet_cells(sheet, pos, src, touched) VALUES (?, ?, ?, ?)"
            [PText sheet, PInt i, PText src, PInt next]
    capSheets h

-- | Keep the newest published sheets only.
capSheets :: StoreHandle -> IO ()
capSheets h = do
    Table cs <- queryTable h "SELECT sheet FROM _sheet_cells GROUP BY sheet ORDER BY max(touched) DESC" []
    let sheets = case lookup "sheet" cs of
            Just (CText v) -> V.toList v
            _ -> []
    forM_ (drop maxSheetCount sheets) $ \old ->
        runSql h "DELETE FROM _sheet_cells WHERE sheet = ?" [PText old]

-- | Forget one sheet's cells; another sheet and the sample tables are untouched.
forgetSheet :: StoreHandle -> Text -> IO ()
forgetSheet h sheet = do
    ensureSheetCellsTable h
    runSql h "DELETE FROM _sheet_cells WHERE sheet = ?" [PText sheet]

-- | The lector's sheet reset: forget every saved sheet's cells.
resetAllSheets :: StoreHandle -> IO ()
resetAllSheets h = do
    ensureSheetCellsTable h
    runSql h "DELETE FROM _sheet_cells" []

-- | Saved sheets with their cell counts, newest first.
loadSheetSummaries :: StoreHandle -> IO [(Text, Int)]
loadSheetSummaries h = do
    ensureSheetCellsTable h
    Table cs <- queryTable h "SELECT sheet, count(*) AS n FROM _sheet_cells GROUP BY sheet ORDER BY max(touched) DESC" []
    pure $ case (lookup "sheet" cs, lookup "n" cs) of
        (Just (CText ss), Just (CInt ns)) ->
            zip (V.toList ss) (map fromIntegral (U.toList ns))
        _ -> []

{- | The page: an invitation, an index of every experiment, the experiment
cards (each with the line it runs, shown so the knobs can be read against
it, and a result panel that asks for its default separately), and the
worksheet beneath. The session's stable sheet id rides in every cell,
hidden; saved cells resume on a reload, and a fresh sheet starts with the
starter cells.
-}
exploreView :: Text -> [Text] -> Html ()
exploreView sheetId savedCells = do
    UI.pageHead
        "Microworld"
        "Explore"
        "Play with working lines. Move a knob and the answer is redrawn; keep three what-ifs side by side in the worksheet below."
        $ do
            a_ (UI.viewLinkAttrs "/console" <> [class_ UI.btnSecondaryClass]) "Open the Console →"
            a_ (UI.viewLinkAttrs "/start" <> [class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)]) "Quick start"
    nav_ [class_ "gw-experiment-index", attr "aria-label" "Experiments on this page"] $ do
        span_ [class_ "gw-experiment-index-label"] "Jump to"
        forM_ experiments $ \x ->
            a_ [href_ ("#experiment-" <> xId x), class_ "gw-experiment-index-link"] $ do
                span_ [class_ "mono text-xs text-gray-400"] (toHtml (experimentNumber x))
                span_ (toHtml (xTitle x))
    section_ [class_ "mb-10", attr "aria-labelledby" "experiments-title"] $ do
        div_ [class_ "gw-section-bar"] $ do
            div_ $ do
                h2_ [id_ "experiments-title", class_ "gw-section-title"] "Experiments"
                UI.sectionSubtitle "Each card is a working line with named knobs. Move a knob and the result follows — the line stays visible so the change is easy to read."
            UI.badgeAccent (T.pack (show (length experiments)) <> " experiments")
        div_ [class_ "gw-experiment-list"] $ forM_ experiments experimentCard
    section_ [attr "aria-labelledby" "worksheet-title"] $ do
        div_ [class_ "gw-section-bar"] $ do
            div_ $ do
                h2_ [id_ "worksheet-title", class_ "gw-section-title"] "The worksheet"
                UI.sectionSubtitle "One shared session, like a script: a name one cell defines reaches the cells after it. The console sees none of this sheet."
            div_ [class_ "gw-toolbar"] $ do
                UI.btnSecondary [type_ "button", id_ "add-cell"] "Add a cell"
                UI.btnGhost
                    [ type_ "button"
                    , attr "data-save-sheet" ""
                    , attr "title" "Download the cells, in order, as a script — one statement a line. The script runs the way the sheet does: one session, so a name a cell defines reaches the cells after it."
                    ]
                    "Save as script"
                form_
                    [ hx "post" "/explore/reset"
                    , hx "target" "#view"
                    , hx "swap" "innerHTML"
                    , attr "title" "Forgets this sheet's cells and names. Other sheets and the sample tables are untouched."
                    ]
                    $ do
                        input_ [type_ "hidden", name_ "sheet", value_ sheetId]
                        UI.btnDanger [type_ "submit"] "Forget this sheet"
        details_ [class_ "gw-disclosure mb-3"] $ do
            summary_ "How the sheet works"
            p_ [class_ "mt-1"] "The sheet is one session, the way a script is: a name one cell defines, the cells after it can use — what a cell sees is what has run so far. It is the page's own session; the console sees none of it. A sheet keeps its cells across a reload, and Forget this sheet clears only this sheet's cells and names."
        let shown = if null savedCells then starterCells else savedCells
        div_ [id_ "sheet", attr "data-sheet" sheetId, attr "data-cell-count" (T.pack (show (length shown :: Int)))] $
            forM_ (zipWith (\i src -> (scopeOf i, src)) [1 :: Int ..] shown) (uncurry (cell sheetId))
        template_ [id_ "cell-template"] (cell sheetId "@@CELL@@" "")
  where
    scopeOf i = "c" <> T.pack (show i)
    starterCells =
        [ T.intercalate "\n" ["/ The sheet is one session: a name a cell defines, the cells after it can use.", "o: {[x] +/x*x}", "o 3 4.0"]
        , ""
        ]

experimentNumber :: Experiment -> Text
experimentNumber x = T.pack (show (length (takeWhile ((/= xId x) . xId) experiments) + 1))

{- | One experiment card: the knobs and the line they rewrite on the left,
the result panel that asks for its default in its own request on the right.
The panel is scoped by the experiment's id, so a lazy answer and a knob
move answer into the same card and nowhere else.
-}
experimentCard :: Experiment -> Html ()
experimentCard x =
    article_
        [ class_ "experiment"
        , id_ ("experiment-" <> xId x)
        , attr "data-exp" (xId x)
        , attr "data-template" (xTemplate x)
        ]
        $ do
            div_ [class_ "gw-experiment-head"] $ do
                span_ [class_ "gw-experiment-num mono", attr "aria-hidden" "true"] (toHtml (experimentNumber x))
                div_ $ do
                    h3_ [class_ "gw-experiment-title"] (toHtml (xTitle x))
                    p_ [class_ "gw-experiment-blurb"] (toHtml (xBlurb x))
                span_ [class_ "gw-busy", attr "data-gw-busy" "", attr "role" "status"] ""
            div_ [class_ "gw-experiment-body"] $ do
                div_ [class_ "gw-experiment-controls"] $ do
                    div_ [class_ "gw-knob-row"] $ forM_ (xKnobs x) (knob x)
                    div_ [class_ "gw-code-block mt-3"] $ do
                        p_ [class_ "gw-code-label"] "The line"
                        p_ [class_ "experiment-line mono text-xs text-gray-600 mt-1 value-wrap"] (toHtml (fillKnobs x))
                div_
                    [ class_ "cell-result experiment-result"
                    , id_ ("result-panel-" <> xId x)
                    , hx "get" ("/explore/experiment/" <> xId x)
                    , hx "trigger" "load"
                    , hx "target" "this"
                    , hx "swap" "innerHTML"
                    ]
                    $ p_ [class_ "experiment-waiting text-xs text-gray-400"] "loading the default…"

{- | One knob: a named range with endpoints, a reset, visible presets and a
value shown at every step. The native range keeps keyboard and screen
reader behaviour; CSS makes its touch target comfortable.
-}
knob :: Experiment -> Knob -> Html ()
knob x k =
    div_ [class_ "gw-knob", attr "data-knob-wrap" (knobName k)] $ do
        div_ [class_ "gw-knob-head"] $ do
            label_ [for_ inputId, class_ "gw-knob-label"] (toHtml (knobLabel k))
            div_ [class_ "gw-knob-value-wrap"] $ do
                output_
                    [ for_ inputId
                    , class_ "knob-value mono text-gray-900 tabular-nums"
                    , attr "data-knob" (knobName k)
                    ]
                    (toHtml (knobStart k))
                button_
                    [ type_ "button"
                    , class_ "gw-knob-reset"
                    , attr "data-knob-reset" (knobName k)
                    , title_ ("Reset to " <> knobStart k)
                    , attr "aria-label" ("Reset " <> knobLabel k <> " to " <> knobStart k)
                    ]
                    "↺"
        input_
            [ type_ "range"
            , id_ inputId
            , attr "data-knob" (knobName k)
            , attr "data-default" (knobStart k)
            , attr "min" (knobMin k)
            , attr "max" (knobMax k)
            , attr "step" (knobStep k)
            , value_ (knobStart k)
            , class_ "knob-input gw-range"
            , attr "aria-label" (knobLabel k)
            ]
        div_ [class_ "gw-knob-foot"] $ do
            span_ [class_ "gw-knob-end"] (toHtml (knobMin k))
            unless (null (knobPresets k)) $
                div_ [class_ "gw-knob-presets", attr "aria-label" ("Presets for " <> knobLabel k)] $
                    forM_ (knobPresets k) $ \(labelText, val) ->
                        button_
                            [ type_ "button"
                            , class_ "gw-preset gw-chip"
                            , attr "data-knob-preset" (knobName k)
                            , attr "data-value" val
                            , title_ ("Set " <> knobLabel k <> " to " <> val)
                            ]
                            (toHtml labelText)
            span_ [class_ "gw-knob-end"] (toHtml (knobMax k))
  where
    inputId = "knob-" <> xId x <> "-" <> knobName k

{- | One cell of the worksheet: the sheet's shared session, its own result.
The Run button posts the cell's text to @/explore/cell@ — the sheet's
session, where a name this cell defines stays for the cells after it — and
answers into this cell's result and nothing else. The sheet id rides
along, hidden.
-}
cell :: Text -> Text -> Text -> Html ()
cell sheet scope src =
    div_ [class_ "cell gw-cell", attr "data-cell" scope] $ do
        div_ [class_ "gw-cell-head"] $
            span_ [class_ "gw-cell-label"] "Cell"
        form_ [hx "post" "/explore/cell", hx "target" ("#cell-result-" <> scope), hx "swap" "innerHTML"] $ do
            textarea_
                [ name_ "expr"
                , rows_ (T.pack (show (max 3 (length (T.lines src)))))
                , class_ "console-input bg-white border border-gray-300 rounded-lg p-3"
                , spellcheck_ "false"
                , attr "aria-label" "Cell"
                , attr "placeholder" "one line, or a few: definitions and the line that uses them"
                ]
                (toHtml src)
            input_ [type_ "hidden", name_ "scope", value_ scope]
            input_ [type_ "hidden", name_ "sheet", value_ sheet]
            div_ [class_ "mt-2 flex items-center gap-2"] $ do
                button_ [type_ "submit", class_ (UI.btnPrimaryClass <> " run-btn")] "Run"
                button_ [type_ "button", class_ (UI.btnDangerClass <> " " <> UI.btnSmallClass <> " cell-remove ml-auto")] "Remove"
        div_ [id_ ("cell-result-" <> scope), class_ "cell-result mt-3", attr "aria-live" "polite"] $
            p_ [class_ "text-xs text-gray-400"] "the cell's answer appears here"
