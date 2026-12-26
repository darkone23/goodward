{-# LANGUAGE OverloadedStrings #-}

{- | The lector's page: one local, single-user view of where the learner is
and a clean place to reset each kind of state without touching the rest.
No accounts, no network sessions — the token gate and the tailnet rule are
unchanged.
-}
module Web.Teach (
    teachView,
) where

import Array.Puzzles (Progress (..), puzzles)
import Array.Puzzles qualified as PZ
import Control.Monad (forM_)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Lucid
import Web.Guide (Frame (..), Lesson (..), lessons)
import Web.Pages (hx)

teachView :: M.Map Int Progress -> M.Map (Int, Int) Bool -> [(Text, Int)] -> Text -> [Text] -> Html ()
teachView progress guide sheets sheetId history = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Teaching"
    p_ [class_ "text-sm text-gray-700 mt-2"] "A local, single-user view for the person teaching: where the learner is, and separate resets that clear only their own state. Nothing here touches the sample tables, and there are no accounts or network sessions."
    section "Puzzles" puzzleLine [("puzzles", "Reset puzzle progress", "Forgets puzzle progress only; guide ticks, worksheet cells and sample tables stay.")]
    section "Guide" guideLine [("guide", "Reset guide progress", "Forgets which Guide frames are checked; puzzle progress, worksheet cells and sample tables stay.")]
    section "Worksheet" sheetLine [("sheets", "Reset worksheet sheets", "Forgets every saved sheet's cells and names; puzzle and guide progress and sample tables stay.")]
    h3_ [class_ "text-lg font-light text-gray-500 mt-6"] "Print and companions"
    p_ [class_ "text-sm text-gray-700 mt-2"] $ do
        "Assemble a session on paper or screen from the "
        a_ [href_ "/print/primer", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "printed reference booklet"
        ", a "
        a_ [href_ "/guide", hx "get" "/guide", hx "target" "#view", hx "push-url" "true", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Guide lesson"
        " (each has a Print this lesson link), or the "
        a_ [href_ "/books", hx "get" "/books", hx "target" "#view", hx "push-url" "true", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "companion index"
        "."
    h3_ [class_ "text-lg font-light text-gray-500 mt-6"] "Recent console history"
    if null history
        then p_ [class_ "text-sm text-gray-500 mt-2"] "No console history yet."
        else ol_ [class_ "mt-2 space-y-1 text-sm"] $
            forM_ (take 10 history) $ \line ->
                li_ [class_ "mono text-gray-700 whitespace-pre-wrap"] (toHtml line)
  where
    section :: Text -> Text -> [(Text, Text, Text)] -> Html ()
    section title line actions = do
        h3_ [class_ "text-lg font-light text-gray-500 mt-6"] (toHtml title)
        p_ [class_ "text-sm text-gray-900 mt-2"] (toHtml line)
        div_ [class_ "mt-2 flex flex-wrap gap-4 items-center"] $
            forM_ actions $ \(path, label, tip) ->
                form_ [hx "post" ("/teach/reset/" <> path), hx "target" "#view", hx "swap" "innerHTML", title_ tip] $
                    button_ [type_ "submit", class_ "text-xs text-gray-400 hover:text-bad-500 hover:underline"] (toHtml label)

    puzzleTotal = length puzzles
    solvedPuzzles = length [() | p <- puzzles, maybe False prSolved (M.lookup (PZ.pzId p) progress)]
    tries = sum [prTries p | p <- M.elems progress]
    puzzleLine =
        "Puzzles: "
            <> T.pack (show solvedPuzzles)
            <> " of "
            <> T.pack (show puzzleTotal)
            <> " solved · "
            <> T.pack (show (length progress))
            <> " tried · "
            <> T.pack (show tries)
            <> " tries"

    guideTotal = length [() | l <- lessons, f <- leFrames l, isJust (frExpected f)]
    guideSolved = length [() | (_, True) <- M.toList guide]
    guideLine =
        "Guide: "
            <> T.pack (show guideSolved)
            <> " of "
            <> T.pack (show guideTotal)
            <> " checkable frames checked"

    sheetLine =
        "Current sheet: "
            <> sheetId
            <> " · "
            <> T.pack (show (length sheets))
            <> " saved "
            <> (if length sheets == 1 then "sheet" else "sheets")
            <> ( if null sheets
                    then ""
                    else ": " <> T.intercalate ", " [name <> " (" <> T.pack (show n) <> " cells)" | (name, n) <- sheets]
               )
