{-# LANGUAGE OverloadedStrings #-}

{- | Paper: printable student and lector copies of a Guide lesson or a
companion section, built from the same parsed source as the live pages so a
printed value cannot drift from the checked file. Server-rendered; no
JavaScript is needed to print.
-}
module Web.Print (
    printGuideView,
    printCompanionView,
    printReferenceView,
) where

import Control.Monad (forM_)
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Lucid
import Web.Companion (CompanionCell (..), CompanionFile (..), CompanionItem (..), CompanionSection (..))
import Web.Guide (Frame (..), Lesson (..))
import Web.Render (codeSpans)

{- | A Guide lesson on paper: the same frames, prose and setup; every check
line ends in a writing blank on the student copy, or its answer on the
lector's key.
-}
printGuideView :: Bool -> Lesson -> Html ()
printGuideView answers l = div_ [class_ "prose-column print-sheet"] $ do
    printActions (Just ("/print/guide/" <> T.pack (show (leNo l))))
    p_ [class_ "text-xs uppercase tracking-wide text-gray-500"] "Goodward · Guide lesson"
    h2_ [class_ "text-xl font-medium text-gray-900 mt-1"] (toHtml ("Lesson " <> T.pack (show (leNo l)) <> ": " <> leTitle l))
    p_ [class_ "text-sm text-gray-700 mt-2"] (codeSpans (leBlurb l))
    forM_ (leCompanion l) $ \target ->
        p_ [class_ "text-xs text-gray-500 mt-1"] (toHtml ("Companion section: " <> target))
    forM_ (leFrames l) $ \f ->
        div_ [class_ "print-frame mt-5 border-t border-gray-200 pt-3"] $ do
            p_ [class_ "text-xs text-gray-500"] (toHtml ("Frame " <> T.pack (show (frNo f))))
            h3_ [class_ "text-base font-medium text-gray-900"] (toHtml (frTitle f))
            forM_ (frBody f) $ \p ->
                p_ [class_ "text-sm text-gray-700 mt-2"] (codeSpans p)
            if null (frSetup f)
                then pure ()
                else div_ [class_ "bg-muted-50 rounded p-3 mt-2"] $ do
                    p_ [class_ "text-xs font-medium text-gray-700"] "Given"
                    forM_ (frSetup f) $ \s ->
                        pre_ [class_ "mono text-sm text-gray-800"] (toHtml s)
            forM_ (frGoal f) $ \g ->
                p_ [class_ "text-sm text-gray-900 mt-2"] $ do
                    span_ [class_ "font-medium"] "Task: "
                    codeSpans g
            p_ [class_ "text-sm text-gray-900 mt-2"] $ do
                span_ [class_ "font-medium"] "Line: "
                code_ [class_ "mono"] (toHtml (frExpr f))
            if answers
                then do
                    forM_ (frExpected f) $ \w ->
                        p_ [class_ "text-sm text-gray-900 mt-2"] $ do
                            span_ [class_ "font-medium"] "Answer: "
                            code_ [class_ "mono"] (toHtml w)
                    forM_ (frAnswer f) $ \a ->
                        p_ [class_ "text-sm text-gray-700 mt-1"] $ do
                            span_ [class_ "font-medium"] "Reference: "
                            code_ [class_ "mono"] (toHtml a)
                    if isJust (frExpected f) || isJust (frAnswer f)
                        then pure ()
                        else p_ [class_ "text-sm text-gray-500 mt-2"] "Explore — no fixed answer."
                else div_ [class_ "write-space mt-2"] mempty
            forM_ (frHint f) $ \h ->
                p_ [class_ "text-sm text-gray-600 mt-2"] $ do
                    span_ [class_ "font-medium"] "Hint: "
                    codeSpans h
            forM_ (frNotice f) $ \n ->
                p_ [class_ "text-sm text-gray-600 mt-1"] $ do
                    span_ [class_ "font-medium"] "Notice: "
                    codeSpans n

{- | A companion section on paper: prose, definitions and each check line
with its blank (student) or its own @=>@ value (key).
-}
printCompanionView :: Bool -> CompanionFile -> CompanionSection -> Html ()
printCompanionView answers cf sec = div_ [class_ "prose-column print-sheet"] $ do
    printActions (Just ("/print/companion/" <> cfSlug cf <> "/" <> T.pack (show (csNo sec))))
    p_ [class_ "text-xs uppercase tracking-wide text-gray-500"] (toHtml ("Goodward · " <> cfTitle cf))
    forM_ (csChapter sec) $ \ch ->
        p_ [class_ "text-xs uppercase tracking-wide text-gray-500 mt-2"] (toHtml ch)
    h2_ [class_ "text-xl font-medium text-gray-900 mt-1"] (toHtml (csTitle sec))
    p_ [class_ "text-xs text-gray-500"] (toHtml ("Section " <> T.pack (show (csNo sec)) <> " of " <> T.pack (show (length (cfSections cf)))))
    forM_ (csItems sec) $ \case
        CProse p -> p_ [class_ "text-sm text-gray-700 mt-3"] (codeSpans p)
        CCode c -> pre_ [class_ "mono text-sm bg-white rounded-lg shadow p-3 mt-2 whitespace-pre-wrap"] (toHtml c)
        CCheck c ->
            div_ [class_ "print-check mt-3"] $ do
                pre_ [class_ "mono text-sm bg-white rounded-lg shadow p-3 whitespace-pre-wrap"] (toHtml (ccCode c))
                if answers
                    then p_ [class_ "text-sm text-gray-900 mt-2"] $ do
                        "=> "
                        code_ [class_ "mono"] (toHtml (ccWant c))
                    else div_ [class_ "write-space mt-2"] mempty

{- | Reference booklets: the Primer and Recursion guide already read as
prose; this wrapper marks the sheet for deliberate paper printing.
-}
printReferenceView :: Text -> Html () -> Html ()
printReferenceView title body = div_ [class_ "prose-column print-sheet"] $ do
    printActions Nothing
    p_ [class_ "text-xs uppercase tracking-wide text-gray-500"] (toHtml ("Goodward · " <> title))
    body

-- | Identical on both copies; only the answer blocks below differ.
printActions :: Maybe Text -> Html ()
printActions base =
    div_ [class_ "print-actions print-hide flex flex-wrap gap-3 items-center text-xs text-gray-500 mt-2"] $ do
        forM_ base $ \b -> do
            a_ [href_ b, class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Student copy"
            a_ [href_ (b <> "/answers"), class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Answer key"
        span_ "Use your browser's Print command to put this sheet on paper."
