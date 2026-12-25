{-# LANGUAGE OverloadedStrings #-}

{- | Explore: the microworld page. Two things live here.

The **experiments** are working lines with named knobs — the step size of a
descent, the turns of a turtle, the window of a moving average — each
pre-run at its default and redrawn as a knob moves. A scrub chip turns a
number physical; a knob turns it into a variable with a name, the way
Victor's *Learnable Programming* says a constant becomes something to vary.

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
    fillKnobs,
    fillWith,
    exploreView,
    experimentCard,
    cell,
) where

import Array.Error (EvalError)
import Array.Value (Value)
import Control.Monad (forM_)
import Data.Text (Text)
import Data.Text qualified as T
import Lucid
import Lucid.Base (makeAttributes)
import Web.Pages (hx)
import Web.Render (renderErrorCard, renderResultScoped)

-- | An HTML attribute, the way the pages write them.
attr' :: Text -> Text -> Attributes
attr' = makeAttributes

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
        [ Knob "alpha" "step size" "0.001" "0.05" "0.001" "0.01"
        , Knob "steps" "steps" "10" "200" "10" "50"
        ]
    , Experiment
        "x-turtle"
        "The turtle's turns"
        "Papert's turtle walks forward and turns, one number at a time. Five turns of 144 draw a star; two hundred turns of 89 draw the spiral. Move the angle one degree and watch the shape become another."
        "turtle {{turns}}#{{angle}}"
        [ Knob "turns" "turns" "3" "240" "1" "200"
        , Knob "angle" "angle" "30" "150" "1" "89"
        ]
    , Experiment
        "x-mavg"
        "Smoothing a walk"
        "A week's random walk and its moving average. A short window follows the noise; a long one follows the drift and lags behind the turns."
        "{{n}} mavg sums rand[7;500]-0.5"
        [ Knob "n" "window" "2" "60" "1" "25"
        ]
    , Experiment
        "x-dropout"
        "Dropout's zeroes"
        "The regularizer of the network chapter on sixty numbers: each is zeroed with probability p, and what survives is scaled so the average stays. Move p and watch the zeroes arrive."
        "dropout[1+til 60;{{p}};7]"
        [ Knob "p" "p" "0" "0.9" "0.1" "0.5"
        ]
    , Experiment
        "x-shade"
        "The what-if, as a knob"
        "The quick start's pricing question: of the auctions we won, how many would a lower bid have kept? The cut is the fraction of the bid given up. Reads the sample auctions table."
        "day: select from auctions where date=2026.01.05\nshade: {[t;cut] select kept: avg minwin<=(1-cut)*bid by exchange from t where won}\nshade[day;{{cut}}]"
        [ Knob "cut" "cut" "0" "0.5" "0.05" "0.1"
        ]
    , Experiment
        "x-comma"
        "Fifths, folded"
        "Stack perfect fifths and fold each stack into the octave it lands nearest: 702 cents is the fifth itself, and the line dips wherever a stack nearly closes. At twelve the overshoot is the Pythagorean comma, about 23.46 cents — the crack the circle of fifths never closes."
        "k: 1+til {{n}}\n1200*2 xlog ((1.5 xexp k)%2 xexp _((2 xlog 1.5)*k))"
        [ Knob "n" "fifths" "2" "24" "1" "12"
        ]
    , Experiment
        "x-spiral"
        "The poly-spiral"
        "A leg that grows: each side walks one step farther than the last, then turns by the same angle — the straight steps are zero turns, the corner is the angle. Ninety degrees draws a square shell; 144 draws a star. Move the knobs and watch the shell become another."
        "turns: ,/({((x-1)#0),{{angle}}}'1+til {{legs}})\nturtle turns"
        [ Knob "legs" "legs" "3" "40" "1" "24"
        , Knob "angle" "angle" "30" "150" "1" "90"
        ]
    , Experiment
        "x-net"
        "The network's step"
        "The softmax network of the books' third chapter at toy scale — sixty points, three classes, the gradient the book derives — trained by full-batch descent, and its loss curve. A small step size stalls; a large one overshoots and wobbles. This is the descent experiment wearing the books' own model."
        "g: gauss 120\nra: trans ((2 20) reshape ((-3+0.5*(g@til 20)),(3+0.5*(g@20+til 20))))\nrb: trans ((2 20) reshape ((3+0.5*(g@40+til 20)),(-3+0.5*(g@60+til 20))))\nrc: trans ((2 20) reshape ((0.5*(g@80+til 20)),(0.5*(g@100+til 20))))\nrows: ra,rb,rc\nt: (20#0),(20#1),(20#2)\nsm: {[z] e: exp z-max z; e%sum e}\nloss: {[wb] pp: sm'{x+wb@1}'(rows mm wb@0); -1*avg log 1.0e-12+{x@y}'[pp;t]}\noh: {(til 3)=x}\nloss'{[w] pp: sm'{x+w@1}'(rows mm w@0); d: pp-(oh't); g: ((1%count t)*(trans rows) mm d;{avg x}'(trans d)); ((w@0)-{{alpha}}*(g@0);(w@1)-{{alpha}}*(g@1))}\\[{{steps}};(((2 3) reshape gauss 6);3#0.0)]"
        [ Knob "alpha" "step size" "0.05" "2" "0.05" "0.5"
        , Knob "steps" "steps" "5" "100" "5" "30"
        ]
    ]

{- | The page: an invitation, the experiments (each with the line it runs,
shown so the knobs can be read against it), and the worksheet beneath. The
visit's sheet id rides in every cell, hidden — the page minted it, and a
fresh page mints a fresh sheet.
-}
exploreView :: Text -> [(Experiment, Either EvalError (Value, Double, [(Text, Value)]))] -> Html ()
exploreView sheetId cards = do
    div_ [class_ "prose-column mb-6"] $ do
        h2_ [class_ "text-xl font-medium text-gray-900"] "Explore"
        p_ [class_ "text-sm text-gray-700 mt-2"] "A page for playing with ideas. The experiments below are working lines with named knobs — move one and the answer is redrawn. Beneath them, the worksheet keeps every attempt you run side by side, so three what-ifs can sit together and be compared."
        p_ [class_ "text-sm text-gray-700 mt-2"] "The sheet is one session, the way a script is: a name one cell defines, the cells after it can use — what a cell sees is what has run so far. It is the page's own session; the console sees none of it, and a fresh visit starts a fresh sheet. What is worth keeping can be saved as a script, which runs the same way."
    h2_ [class_ "text-lg font-light text-gray-500 mb-3"] "Experiments"
    div_ [class_ "card-grid mb-8"] $ forM_ cards experimentCard
    div_ [class_ "flex items-center mb-3"] $ do
        h2_ [class_ "text-lg font-light text-gray-500"] "The worksheet"
        span_ [class_ "ml-auto flex gap-4 text-sm"] $ do
            button_ [type_ "button", id_ "add-cell", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Add a cell"
            button_
                [ type_ "button"
                , attr' "data-save-sheet" ""
                , title_ "Download the cells, in order, as a script — one statement a line. The script runs the way the sheet does: one session, so a name a cell defines reaches the cells after it."
                , class_ "text-gray-500 hover:text-gray-900 hover:underline"
                ]
                "Save as script"
    div_ [id_ "sheet", attr' "data-cell-count" (T.pack (show (length starterCells :: Int)))] $
        forM_ starterCells (uncurry (cell sheetId))
    template_ [id_ "cell-template"] (cell sheetId "@@CELL@@" "")
  where
    starterCells =
        [ ("c1", T.intercalate "\n" ["/ The sheet is one session: a name a cell defines, the cells after it can use.", "o: {[x] +/x*x}", "o 3 4.0"])
        , ("c2", "")
        ]

{- | One experiment card: the knobs, the line they rewrite, and the answer,
run at the defaults before the page was sent.
-}
experimentCard :: (Experiment, Either EvalError (Value, Double, [(Text, Value)])) -> Html ()
experimentCard (x, outcome) =
    div_
        [ class_ "experiment"
        , attr' "data-exp" (xId x)
        , attr' "data-template" (xTemplate x)
        ]
        $ do
            h3_ [class_ "text-base font-medium text-gray-900"] (toHtml (xTitle x))
            p_ [class_ "text-sm text-gray-700 mt-1"] (toHtml (xBlurb x))
            div_ [class_ "mt-3 flex flex-wrap gap-x-6 gap-y-2"] $ forM_ (xKnobs x) knob
            p_ [class_ "mono text-xs text-gray-500 mt-3 value-wrap"] (toHtml (fillKnobs x))
            div_ [class_ "cell-result mt-3"] $ case outcome of
                Left e -> renderErrorCard (fillKnobs x) e
                Right (v, ms, steps) -> renderResultScoped (xId x) v ms steps

-- | One knob: its name, a slider, and the value as it stands.
knob :: Knob -> Html ()
knob k =
    label_ [class_ "knob flex items-center gap-2 text-xs text-gray-600"] $ do
        span_ [class_ "text-gray-600"] (toHtml (knobLabel k))
        input_
            [ type_ "range"
            , attr' "data-knob" (knobName k)
            , attr' "min" (knobMin k)
            , attr' "max" (knobMax k)
            , attr' "step" (knobStep k)
            , value_ (knobStart k)
            , class_ "knob-input"
            , attr' "aria-label" (knobLabel k)
            ]
        span_ [class_ "knob-value mono text-gray-900 tabular-nums", attr' "data-knob" (knobName k)] (toHtml (knobStart k))

{- | One cell of the worksheet: the sheet's shared session, its own result.
The Run button posts the cell's text to @/explore/cell@ — the sheet's
session, where a name this cell defines stays for the cells after it — and
answers into this cell's result and nothing else. The sheet id rides
along, hidden.
-}
cell :: Text -> Text -> Text -> Html ()
cell sheet scope src =
    div_ [class_ "cell bg-white rounded-lg shadow p-4", attr' "data-cell" scope] $ do
        form_ [hx "post" "/explore/cell", hx "target" "find .cell-result", hx "swap" "innerHTML"] $ do
            textarea_
                [ name_ "expr"
                , rows_ (T.pack (show (max 3 (length (T.lines src)))))
                , class_ "console-input bg-white border border-gray-300 rounded-lg p-3"
                , spellcheck_ "false"
                , attr' "aria-label" "Cell"
                , placeholder_ "one line, or a few: definitions and the line that uses them"
                ]
                (toHtml src)
            input_ [type_ "hidden", name_ "scope", value_ scope]
            input_ [type_ "hidden", name_ "sheet", value_ sheet]
            div_ [class_ "mt-2 flex items-center"] $ do
                button_ [type_ "submit", class_ "run-btn bg-accent-500 hover:bg-accent-600 text-white rounded px-3 py-1.5 text-sm font-medium"] "Run"
                button_ [type_ "button", class_ "cell-remove ml-auto text-xs text-gray-400 hover:text-bad-500"] "Remove"
        div_ [class_ "cell-result mt-3"] $
            p_ [class_ "text-xs text-gray-400"] "the cell's answer appears here"
