{-# LANGUAGE OverloadedStrings #-}

{- | The textbook: every runnable example in the room, arranged by
subject as chapters. Each worked line shows its mathematics before it is
run; pressing Run & explain evaluates it in a fresh session and opens the
same phrase-by-phrase explanation and steps as the console.
-}
module Web.Textbook (
    textbookView,
) where

import Control.Monad (forM_)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Lucid
import Network.HTTP.Types (urlEncode)
import Web.Explain (sourceMathHtml)
import Web.Pages (examples)
import Web.UI (attr, hx)
import Web.UI qualified as UI

textbookView :: Html ()
textbookView =
    div_ [class_ "textbook-page"] $ do
        UI.pageHead
            "Textbook"
            "Examples, explained"
            "Every worked line in the room, chapter by chapter. Read its mathematics, run it in a fresh session, then open the explanation to see every phrase and value."
            $ do
                a_ (UI.viewLinkAttrs "/guide" <> [class_ (UI.btnSecondaryClass <> " " <> UI.btnSmallClass)]) "Take the guided course →"
                a_ (UI.viewLinkAttrs "/console" <> [class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)]) "Open the console"
        p_ [class_ "textbook-intro text-sm text-gray-700 mt-3"] $ do
            "This is the room's worked-example shelf, not a second evaluator: every line is one of the checked examples from the console, every mathematics block is computed from the same syntax tree the evaluator parses, and every value comes from running the real evaluator in a scratch session. "
            "Press "
            strong_ "Run & explain"
            " to see the answer, its chart when one fits, and the explanation of every phrase."
        nav_ [class_ "gw-experiment-index mt-4", attr "aria-label" "Textbook chapters"] $ do
            span_ [class_ "gw-experiment-index-label"] "Chapters"
            forM_ (zip [0 :: Int ..] examples) $ \(ci, (group, entries)) ->
                a_ [href_ ("#chapter-" <> tshow ci), class_ "gw-experiment-index-link"] $ do
                    span_ [class_ "mono text-xs text-gray-400"] (toHtml (T.pack (show (ci + 1))))
                    span_ (toHtml (group <> " · " <> T.pack (show (length entries)) <> " lines"))
        forM_ (zip [0 :: Int ..] examples) $ \(ci, (group, entries)) -> do
            let offset = sum [length es | (cj, (_, es)) <- zip [0 :: Int ..] examples, cj < ci]
            section_
                [ id_ ("chapter-" <> tshow ci)
                , class_ "textbook-chapter mt-8"
                , attr "aria-labelledby" ("chapter-title-" <> tshow ci)
                ]
                $ do
                    div_ [class_ "gw-section-bar"] $ do
                        div_ [] $ do
                            h2_ [id_ ("chapter-title-" <> tshow ci), class_ "gw-section-title"] (toHtml group)
                            p_ [class_ "gw-section-subtitle"] (toHtml (introOf group))
                        UI.badgeAccent (T.pack (show (length entries)) <> " worked lines")
                    div_ [class_ "textbook-list mt-3"] $
                        forM_ (zip [0 :: Int ..] entries) $ \(ei, (label, src)) -> do
                            let n = offset + ei
                            article_
                                [ id_ ("example-" <> tshow n)
                                , class_ "gw-card textbook-card"
                                , attr "data-textbook-example" (tshow n)
                                ]
                                $ do
                                    h3_ [class_ "textbook-example-title text-base font-medium text-gray-900"] (toHtml label)
                                    pre_ [class_ "mono text-xs bg-muted-50 rounded p-2 mt-1 whitespace-pre-wrap"] (toHtml src)
                                    p_ [class_ "text-xs text-gray-500 mt-2"] "As mathematics"
                                    sourceMathHtml src
                                    form_
                                        [ hx "post" "/textbook/run"
                                        , hx "target" ("#textbook-result-" <> tshow n)
                                        , hx "swap" "innerHTML"
                                        , class_ "mt-2 flex flex-wrap items-center gap-2"
                                        ]
                                        $ do
                                            input_ [type_ "hidden", name_ "expr", value_ src]
                                            input_ [type_ "hidden", name_ "scope", value_ ("tb-" <> tshow n)]
                                            button_ [type_ "submit", class_ (UI.btnSecondaryClass <> " " <> UI.btnSmallClass)] "Run & explain"
                                            a_
                                                [ href_ (consoleLink src)
                                                , class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"
                                                ]
                                                "Open in the console ↗"
                                    div_ [id_ ("textbook-result-" <> tshow n), class_ "textbook-result mt-3"] mempty

tshow :: (Show a) => a -> Text
tshow = T.pack . show

consoleLink :: Text -> Text
consoleLink src = "/console?expr=" <> TE.decodeUtf8 (urlEncode True (TE.encodeUtf8 src))

introOf :: Text -> Text
introOf group = case group of
    "Arrays" -> "A vector is one value, and a verb applies to the whole vector at once. Start here to see lists, scans and array arithmetic."
    "The books" -> "Worked lines from The Little Learner and Dive Into Deep Learning: slopes, softmax, matrix products, batches and dropout, all run locally."
    "Gann" -> "Turns, square-of-nine levels, retracements, moving averages and an honest rule-versus-random backtest over seeded walks."
    "Boas" -> "Complex numbers by pairs, series for exp and sin, gradients, numerical integration and the special functions of Boas's textbook."
    "Turtle" -> "Logo's turtle: each list of turns walks a path. Squares, stars, circles and the golden spiral are all one line."
    "Trading" -> "Grouped queries over the sample trades: average price, volume-weighted price and a filtered day."
    "Ad auctions" -> "The bidding data in motion: win rates, random output, seeded walks and what-if questions over the auction table."
    "Simulated auctions" -> "Made-up markets from seeded randomness: walks, waves, bid spread and budget spent through the day."
    "Repeating and simulating" -> "Count, while and fixed-point repetitions; Monte Carlo, root finding and a stochastic spending process."
    "Statistics" -> "Weighted averages, correlation, moving averages, binning, regression and the shape of noisy data."
    "Learning from data" -> "The Little Learner's line and loss, exact gradients and descent, plus isotonic regression and table shapes."
    "Project Euler" -> "Small checked programs for classic number puzzles: sums, Fibonacci, factors, grids and paths."
    "Ciphers" -> "Text as vectors of character codes: Caesar shifts, every shift at once, a Vigenere cipher and letter counts."
    "Harmony" -> "Harmonics, just intervals, cents, the Lambdoma and Fourier ideas as waves, circles and grids."
    _ -> "Worked lines on one idea: run a line, read its mathematics, then open the explanation to see each phrase and value."
