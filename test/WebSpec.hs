module WebSpec (spec, withWebApp, postForm, bodyOf, getHx) where

import Array.Error
import Array.Eval (prelude)
import Array.Practice qualified as PR
import Array.Prim (prims)
import Array.Puzzles qualified as PZ
import Array.Sample
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Control.Concurrent.Async (mapConcurrently_)
import Control.Concurrent.MVar (readMVar)
import Control.Exception (AsyncException (..), ErrorCall (..), evaluate, throwIO)
import Control.Monad (forM_, unless)
import Data.ByteString (ByteString)
import Data.ByteString.Lazy qualified as BL
import Data.Char (isDigit)
import Data.List (nub)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, maybeToList)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Text.IO qualified as TIO
import Helpers (runWith, sampleTable)
import Network.HTTP.Types (methodGet, methodPost)
import Network.Wai (Application)
import Test.Hspec
import Test.Hspec.Wai
import Web.Assets (Asset (..), alpine, echarts, htmx, litewind, mathjax)
import Web.Coach (Advice (..), coach)
import Web.Companion (CompanionCell (..), CompanionFile (..), CompanionItem (..), CompanionSection (..), companionDocs, companionHref, companionSectionFor, parseCompanionFile)
import Web.Explain (phraseCount, sourceTeX)
import Web.Explore (Experiment (..), experiments, fillKnobs, fillWith, findExperiment, loadSheetCells, loadSheetSummaries)
import Web.Glossary (WordEntry (..), adverbs, glossary, queryWords)
import Web.Guide (Frame (..), Lesson (..), lessons, loadGuideProgress)
import Web.LessonFile (RawFrame (..), RawLesson (..), fileRaw, parseLessons)
import Web.Pages (MapEntry (..), booksSnippets, chapterMap, examples, quickStartProgram, quickStartSnippets)
import Web.Primer (PrimerExample (..), PrimerTrap (..), primerExamples, primerTraps)
import Web.Recursion (recursionExamples, recursionTraps)
import Web.Server

-- | The application over an in-memory database holding the five-row table @t@.
webApp :: IO (App, Application)
webApp = do
    h <- openStore ":memory:"
    _ <- storeSave (duckStore h) "t" sampleTable
    app <- mkApp h
    pure (app, application Nothing app)

-- | The application over the generated sample tables and the fixture titles.
sampleApp :: IO (App, Application)
sampleApp = do
    h <- openStore ":memory:"
    ensureSampleData h
    _ <- importMovies h "test/fixtures"
    app <- mkApp h
    pure (app, application Nothing app)

-- | The same application, gated behind a token.
tokenApp :: IO (App, Application)
tokenApp = (\(a, _) -> (a, application (Just "sesame") a)) <$> webApp

withTokenApp :: SpecWith (App, Application) -> Spec
withTokenApp = withState tokenApp

withWebApp :: SpecWith (App, Application) -> Spec
withWebApp = withState webApp

postForm :: ByteString -> [(Text, Text)] -> WaiSession st SResponse
postForm path fields =
    request methodPost path [("Content-Type", "application/x-www-form-urlencoded"), ("HX-Request", "true")] (BL.fromStrict (TE.encodeUtf8 body))
  where
    body = T.intercalate "&" [k <> "=" <> escape v | (k, v) <- fields]
    escape = T.concatMap (\c -> if c `elem` (['a' .. 'z'] <> ['A' .. 'Z'] <> ['0' .. '9']) then T.singleton c else T.pack (concatMap pct (BL.unpack (BL.fromStrict (TE.encodeUtf8 (T.singleton c))))))
    pct w = '%' : hex (w `div` 16) : [hex (w `mod` 16)]
    hex n = "0123456789ABCDEF" !! fromIntegral n

getHx :: ByteString -> WaiSession st SResponse
getHx path = request methodGet path [("HX-Request", "true")] ""

bodyOf :: SResponse -> Text
bodyOf = TE.decodeUtf8 . BL.toStrict . simpleBody

has, lacks :: Text -> SResponse -> WaiExpectation st
has needle r = liftIO (bodyOf r `shouldSatisfy` T.isInfixOf needle)
lacks needle r = liftIO (bodyOf r `shouldSatisfy` (not . T.isInfixOf needle))

-- | The JSON array the page posts for a sheet's cells.
cellsJson :: [Text] -> Text
cellsJson xs = "[" <> T.intercalate "," (map quote xs) <> "]"
  where
    quote x = "\"" <> T.concatMap esc x <> "\""
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc '\n' = "\\n"
    esc c = T.singleton c

practiceOf :: Text -> Int -> PR.Practice
practiceOf slug seed = fromMaybe (error ("no practice for " <> T.unpack slug)) (PR.findPractice slug seed)

practiceTargetOf :: App -> PR.Practice -> IO Value
practiceTargetOf app p =
    PR.practiceTarget (appStore app) p >>= \case
        Right v -> pure v
        Left e -> do
            expectationFailure (T.unpack (renderError e))
            error "unreachable"

postCells :: Text -> [Text] -> WaiSession st SResponse
postCells sheet cells = postForm "/explore/sheet" [("sheet", sheet), ("cells", cellsJson cells)]

-- | The stable sheet id a visit carries in its cells, hidden.
freshSheet :: WaiSession st Text
freshSheet = do
    r <- getHx "/explore"
    case sheetIdsOf (bodyOf r) of
        (s : _) -> pure s
        [] -> liftIO (throwIO (ErrorCall "the explore page carried no sheet id"))

-- The sheet ids a rendered explore page carries (its cells and its template).
sheetIdsOf :: Text -> [Text]
sheetIdsOf b = ["sheet" <> T.takeWhile isDigit p | p <- drop 1 (T.splitOn "value=\"sheet" b)]

-- | A small lesson file the parser test reads, exercising every field.
good :: Text
good =
    T.unlines
        [ "# 9: A test lesson"
        , "blurb: Made for the test."
        , "companion: learner.txt §3"
        , "## 1: A frame"
        , "> First paragraph with `code`."
        , "> Second paragraph."
        , "given: x: 1 2 3"
        , "open: x"
        , "task: Make 1 2 3."
        , "want: 1 2 3"
        , "answer: x"
        , "hint: It is already there."
        , "notice: A want is an expression."
        , "mayfail: 0b"
        , "## 2: The second"
        , "open: 1+1"
        , "want: 2"
        ]

{- | The companion files the chapter map walks. Every one of them is a check
file run by ScriptSpec too.
-}
companionFiles :: [Text]
companionFiles =
    [ "learner.txt"
    , "linear.txt"
    , "softmax.txt"
    , "softmax-wide.txt"
    , "softmax-fashion.txt"
    , "mlp.txt"
    , "mlp-fashion.txt"
    , "iris.txt"
    , "exact.txt"
    , "gann.txt"
    , "boas.txt"
    , "fourier.txt"
    , "kayser.txt"
    ]

assertCompanionFile :: Text -> CompanionFile -> Expectation
assertCompanionFile file cf = do
    src <- TIO.readFile (T.unpack ("examples/" <> file))
    let slug = T.takeWhile (/= '.') file
        parsed = parseCompanionFile slug src
        cells s = [c | CCheck c <- csItems s]
        sourceChecks =
            [ (T.strip (T.dropEnd 4 lhs), T.strip want)
            | raw <- T.lines src
            , let line = T.strip raw
            , not (T.null line)
            , not ("/" `T.isPrefixOf` line)
            , not ("#" `T.isPrefixOf` line)
            , let (lhs, want) = T.breakOnEnd " => " (line <> " ")
            , not (T.null lhs)
            ]
    cfSections parsed `shouldBe` cfSections cf
    [(ccCode c, ccWant c) | s <- cfSections cf, c <- cells s] `shouldBe` sourceChecks
    map csNo (cfSections cf) `shouldBe` [1 .. length (cfSections cf)]
    map csFile (cfSections cf) `shouldBe` replicate (length (cfSections cf)) slug
    forM_ (cfSections cf) $ \s ->
        map ccNo (cells s) `shouldBe` [0 .. length (cells s) - 1]

assertCompanionLinks :: Expectation
assertCompanionLinks =
    forM_ (concatMap snd chapterMap) $ \entry ->
        case companionSectionFor (meFile entry) of
            Just _ -> pure ()
            Nothing -> expectationFailure (T.unpack ("no companion section for " <> meFile entry))

{- | The headers a check file carries: its title (@# …@) and its notes'
first lines (@/ …@). Each is a section name the map may point at.
-}
headersOf :: Text -> [Text]
headersOf body =
    [T.strip (T.drop 2 line) | line <- T.lines body, isHeader (T.stripStart line)]
  where
    isHeader l = "# " `T.isPrefixOf` l || "/ " `T.isPrefixOf` l

eval' :: Text -> WaiSession st SResponse
eval' src = postForm "/eval" [("expr", src)]

evalPreview' :: Text -> WaiSession st SResponse
evalPreview' src = postForm "/preview" [("expr", src)]

htmlEsc :: Text -> Text
htmlEsc = T.concatMap esc
  where
    esc '&' = "&amp;"
    esc '<' = "&lt;"
    esc '>' = "&gt;"
    esc '"' = "&quot;"
    esc '\'' = "&#39;"
    esc c = T.singleton c

teachSetup :: WaiSession st Text
teachSetup = do
    _ <- postForm "/learn/1/check" [("expr", "11 12 13")]
    _ <- postForm "/guide/check" [("lesson", "1"), ("frame", "1"), ("expr", "2*3+4")]
    sheet <- freshSheet
    _ <- postForm "/explore/cell" [("expr", "t1: 777"), ("scope", "c1"), ("sheet", sheet), ("cells", cellsJson ["t1: 777"])]
    _ <- eval' "99+1"
    pure sheet

sampleTablesSurvive :: App -> Expectation
sampleTablesSurvive app = do
    tables <- storeTables (appStore app)
    forM_ ["trades", "syms", "auctions", "sequences"] $ \t ->
        (t `elem` tables) `shouldBe` True
    rows <- storeCount (appStore app) "trades" []
    rows `shouldSatisfy` (> 0)

spec :: Spec
spec = do
    withWebApp $ do
        it "sends the root to the console" $
            get "/" `shouldRespondWith` 302{matchHeaders = ["Location" <:> "/console"]}

        it "serves a whole page on a direct visit, with every library vendored locally and pinned" $ do
            r <- get "/console"
            liftIO (simpleStatus r `shouldBe` toEnum 200)
            has "<html" r
            mapM_
                (`has` r)
                [ "/assets/vendor/litewind-2.0.1.css"
                , "/assets/vendor/htmx-2.0.4.min.js"
                , "/assets/vendor/alpine-3.14.9.min.js"
                , "/assets/vendor/echarts-6.1.0.min.js"
                , "/assets/vendor/mathjax-4.1.3-tex-svg.js"
                , "integrity=\"sha384-vp/idfxhSZ9KDmnggIse3TSdm5J+HyE56Bwe2AG0+v1E4c/gdtZYXBHKxSJwMLha\""
                , "integrity=\"sha384-HGfztofotfshcF7+8n44JQL2oJmowVChPTg48S+jvZoztPfvwD79OC/LTtG6dMp+\""
                , "integrity=\"sha384-9Ax3MmS9AClxJyd5/zafcXXjxmwFhZCdsT6HJoJjarvCaAkJlk5QDzjLJm+Wdx5F\""
                , "integrity=\"sha384-C2iskrW/uPW46KzOjrvJIQo4YkV8lkD+QS0CrDN18IIPIpT/g2USu8bTP3nvmIAD\""
                , "integrity=\"sha384-my9P1jDckpHD+5LZsLQ0gaiCl/RMO32HaqwBtbo/25QIMVr6xXIUCg1jvdSRcvb4\""
                ]
            liftIO (T.count "integrity=\"sha384-" (bodyOf r) `shouldBe` 5)
            mapM_ (`lacks` r) ["cdn.jsdelivr.net", "cdn.html-first.com", "https://cdn.", "crossorigin="]

        it "serves only the view when htmx asks" $ getHx "/console" >>= lacks "<html"

        it "sets the security headers" $ do
            r <- get "/console"
            liftIO (simpleStatus r `shouldBe` toEnum 200)
            mapM_
                (\(name, value) -> liftIO (lookup name (simpleHeaders r) `shouldBe` Just value))
                [ ("X-Frame-Options", "DENY")
                , ("X-Content-Type-Options", "nosniff")
                , ("Cache-Control", "no-store")
                ]
            liftIO $ do
                let csp = TE.decodeUtf8 (fromMaybe "" (lookup "Content-Security-Policy" (simpleHeaders r)))
                csp `shouldSatisfy` (not . T.isInfixOf "cdn.")
                csp `shouldSatisfy` T.isInfixOf "script-src 'self' 'unsafe-inline' 'unsafe-eval'"
                csp `shouldSatisfy` T.isInfixOf "font-src 'self' data:"
                csp `shouldSatisfy` T.isInfixOf "worker-src 'self' blob:"

        it "serves its own assets" $ do
            get "/assets/app.js" `shouldRespondWith` 200
            get "/assets/app.css" `shouldRespondWith` 200
            get "/assets/theme.css" `shouldRespondWith` 200

        it "serves the vendored libraries locally with their content types and exact bytes"
            $ forM_
                ( [ (litewind, 1174346, "text/css", "tailwindcss v4.1.10")
                  , (htmx, 50917, "text/javascript", "htmx")
                  , (alpine, 44758, "text/javascript", "Alpine")
                  , (echarts, 1121883, "text/javascript", "Apache")
                  , (mathjax, 1849625, "text/javascript", "MathJax")
                  ] ::
                    [(Asset, Int, String, Text)]
                )
            $ \(asset, size, contentType, marker) -> do
                r <- get (TE.encodeUtf8 (assetPath asset))
                liftIO (simpleStatus r `shouldBe` toEnum 200)
                liftIO (lookup "Content-Type" (simpleHeaders r) `shouldSatisfy` maybe False (T.isPrefixOf (T.pack contentType) . TE.decodeUtf8))
                liftIO (lookup "Cache-Control" (simpleHeaders r) `shouldBe` Just "no-store")
                liftIO (BL.length (simpleBody r) `shouldBe` fromIntegral size)
                liftIO (simpleBody r `shouldBe` BL.fromStrict (assetBytes asset))
                has marker r

        it "evaluates an expression and says how long it took" $ do
            r <- eval' "1+til 3"
            has "1 2 3" r
            has " ms" r

        it "shows a table with a chart for a grouped result" $ do
            r <- eval' "select sum size by sym from t"
            mapM_ (`has` r) ["<th", "sym", "size", "chart-data", "renderChart"]

        it "shows a parse error as a card, not a failure" $ do
            r <- eval' "2 +* "
            liftIO (simpleStatus r `shouldBe` toEnum 200)
            has "parse" r

        it "does nothing with blank input" $ do
            _ <- eval' "1+1"
            r <- eval' "   "
            liftIO (simpleStatus r `shouldBe` toEnum 200)
            lacks "parse" r
            liftIO (bodyOf r `shouldBe` "")
            h <- getHx "/console"
            liftIO (T.count "data-expr=\"1+1\"" (bodyOf h) `shouldBe` 1)

        it "escapes markup in results, history and chart labels" $ do
            r <- eval' "\"<script>alert(1)</script>\""
            has "&lt;script&gt;" r
            lacks "<script>alert" r
            c <- eval' "(\"<b>\";\"<i>\")!1 2"
            lacks "<b>" c
            has "\\u003cb>" c

        it "puts the chart before the data and bounds every long value alike" $ do
            grouped <- eval' "select sum size by sym from t"
            let groupedBody = bodyOf grouped
            liftIO $ do
                let chartAt = T.length (fst (T.breakOn "id=\"chart\"" groupedBody))
                    dataAt = T.length (fst (T.breakOn "<table" groupedBody))
                chartAt `shouldSatisfy` (< dataAt)
            longVec <- eval' "1+til 300"
            mapM_ (`has` longVec) ["showing 200 of 300", "class=\"result-scroll\""]
            let vecBody = bodyOf longVec
            liftIO $ do
                let chartAt = T.length (fst (T.breakOn "id=\"chart\"" vecBody))
                    dataAt = T.length (fst (T.breakOn "showing 200 of 300" vecBody))
                chartAt `shouldSatisfy` (< dataAt)
            named <- eval' "1 2 3"
            has "class=\"result-scroll\"" named

        it "shows the first 200 of a long result" $ eval' "til 300" >>= has "showing 200 of 300"

        it "keeps the session between requests" $ do
            _ <- eval' "x: 5"
            eval' "x+1" >>= has ">6<"

        it "leaves the session unchanged after a failure" $ do
            _ <- eval' "y: 1+\"a\""
            eval' "y" >>= has "not defined"

        it "refuses a post that did not come from the page itself" $
            request methodPost "/eval" [("Content-Type", "application/x-www-form-urlencoded")] "expr=drop+t" `shouldRespondWith` 403

        it "refuses an oversized body" $
            request methodPost "/eval" [("Content-Type", "application/x-www-form-urlencoded"), ("Content-Length", "2000000")] "expr=1" `shouldRespondWith` 413

        it "answers requests addressed to this machine: loopback, the tailnet, ts.net" $ do
            request methodGet "/console" [("Host", "127.0.0.1:8080")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "localhost:8080")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "100.64.0.1:8080")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "100.127.255.254")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "box.tail1234.ts.net")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "box.tail1234.ts.net.")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "[fd7a:115c:a1e0:1::9]:8080")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "[FD7A:115C:A1E0:1::9]:8080")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "[fd7a:115c:a1e0ffee::1]:8080")] "" `shouldRespondWith` 403
            request methodGet "/console" [("Host", "100.064.0.1")] "" `shouldRespondWith` 200
            request methodGet "/console" [("Host", "evil.example")] "" `shouldRespondWith` 403
            request methodGet "/console" [("Host", "100.63.0.1")] "" `shouldRespondWith` 403
            request methodGet "/console" [("Host", "100.128.0.1")] "" `shouldRespondWith` 403
            request methodGet "/console" [("Host", "evil.ts.net.example.com")] "" `shouldRespondWith` 403
            request methodGet "/console" [("Host", "1..2.3")] "" `shouldRespondWith` 403

        it "serves the whole page when the browser restores history" $
            request methodGet "/console" [("HX-Request", "true"), ("HX-History-Restore-Request", "true")] "" >>= has "<html"

        it "puts the caret under the line the parse error is on" $ do
            r <- eval' ")1\n2"
            has ")1\n^" r
            lacks "2\n^" r

        it "keeps the examples on the page, outside the panel a result replaces" $ do
            r <- getHx "/console"
            mapM_
                (`has` r)
                [ "id=\"examples\""
                , "Simulated auctions"
                , "rand[7;500]"
                , "id=\"examples-data\""
                , "id=\"example-group\""
                , "id=\"example-list\""
                , "data-example-list"
                ]
            let body = bodyOf r
                (_, afterResult) = T.breakOn "id=\"result\"" body
                resultPanel = T.take 400 afterResult
            -- every example in the active subject is a visible runnable button;
            -- no pager hides the rest behind previous/next
            let firstGroup = case examples of
                    ((_, entries) : _) -> entries
                    [] -> []
            liftIO $ T.count "class=\"example-item" body `shouldBe` length firstGroup
            liftIO $ T.count "data-example-step" body `shouldBe` 0
            lacks "1 / " r
            mapM_ (\(label, _) -> has (htmlEsc label) r) firstGroup
            has "data-expr=\"1+til 10\"" r
            -- the examples stay outside the panel a result replaces; the
            -- fresh page's first-step invitation lives there by design, and
            -- a run replaces it
            liftIO (resultPanel `shouldSatisfy` (not . T.isInfixOf "example-item"))
            has "Ciphers" r
            has "Harmony" r
            -- the examples sit in the side column, ahead of the history, so a long result cannot push them away
            let (beforeHistory, _) = T.breakOn "id=\"history\"" body
            liftIO (beforeHistory `shouldSatisfy` T.isInfixOf "id=\"examples\"")
            liftIO (afterResult `shouldSatisfy` T.isInfixOf "id=\"examples\"")

        it "offers the whole example catalogue as visible subject chips and data" $ do
            r <- getHx "/console"
            let body = bodyOf r
            liftIO $ T.count "data-example-group-pick=\"" body `shouldBe` length examples
            mapM_ (`has` r) [group | (group, _) <- examples]

        it "keeps the result in a bounded HUD with every side tool visible" $ do
            r <- getHx "/console"
            mapM_
                (`has` r)
                [ "class=\"result-hud\""
                , "id=\"result\""
                , "class=\"hud-body\""
                , "class=\"side-dock\""
                , "id=\"panel-examples\""
                , "id=\"panel-history\""
                , "id=\"panel-glyphs\""
                , "id=\"panel-words\""
                , "class=\"dock-card gw-panel\""
                , "id=\"panel-examples\" class=\"dock-panel\" aria-label=\"Examples\""
                ]
            let body = bodyOf r
            liftIO $ T.count "role=\"tab\"" body `shouldBe` 0
            liftIO $ T.count "role=\"tabpanel\"" body `shouldBe` 0
            liftIO $ T.count "hidden=\"hidden\"" body `shouldBe` 0
            js <- get "/assets/app.js"
            mapM_
                (`has` js)
                [ "showExampleGroup"
                , "exampleCatalogue"
                , "examples-data"
                , "data-example-group-pick"
                , "data-example-list"
                , "list.textContent = ''"
                , "button.dataset.expr = src"
                , "button.append(labelNode, codeNode)"
                , "is-active"
                , "aria-current"
                ]
            lacks "data-example-step" js
            css <- get "/assets/app.css"
            mapM_
                (`has` css)
                [ ".result-hud"
                , ".hud-body"
                , "max-height: clamp"
                , ".side-dock"
                , ".dock-panel"
                , ".gw-panel"
                , ".gw-chip"
                , ".gw-tool-grid"
                , ":focus-visible"
                , ".example-list"
                , ".example-item"
                , ".history-list"
                ]

        it "offers result focus and compact density controls for the HUD" $ do
            r <- getHx "/console"
            mapM_
                (`has` r)
                [ "class=\"hud-title\""
                , "class=\"hud-meta\""
                , "class=\"hud-controls\""
                , "data-result-focus"
                , "data-result-density"
                , "class=\"gw-btn gw-btn-ghost gw-btn-sm\""
                , "type=\"button\""
                , "aria-pressed=\"false\""
                , "aria-label=\"Focus result\""
                , "aria-label=\"Compact table rows\""
                , ">Focus<"
                , ">Compact<"
                ]
            js <- get "/assets/app.js"
            mapM_
                (`has` js)
                [ "data-result-focus"
                , "data-result-density"
                , "is-focused"
                , "is-compact"
                , "aria-pressed"
                , "e.key !== 'Escape'"
                , "result-focus-open"
                , "Exit focus"
                ]
            css <- get "/assets/app.css"
            mapM_
                (`has` css)
                [ ".result-hud.is-focused"
                , "position: fixed"
                , "body.result-focus-open"
                , ".result-hud.is-compact .hud-body table"
                , ".result-hud.is-compact .hud-body th"
                , "font-size: 0.75rem"
                , "@media (max-width: 640px)"
                , "max-height: 8rem"
                , "@media print"
                ]
            let (_, printCss) = T.breakOn "@media print" (bodyOf css)
            liftIO $
                printCss
                    `shouldSatisfy` T.isInfixOf ".result-hud.is-focused { position: static"

        it "keeps the history panel swappable out of band inside the dock" $ do
            r <- eval' "1+1"
            mapM_ (`has` r) ["id=\"history\"", "hx-swap-oob=\"true\"", "class=\"history-list\""]
            h <- getHx "/console"
            mapM_ (`has` h) ["id=\"panel-history\"", "id=\"history\"", "class=\"dock-card gw-panel\""]
            liftIO $ T.count "hidden=\"hidden\"" (bodyOf h) `shouldBe` 0

        it "runs several lines as a script, defining names and then using them" $
            eval' "sq: {x*x}\ncube: {[n] n*sq n}\ncube 3" >>= has ">27<"

        it "keeps none of a script's names if one of its lines fails" $ do
            r <- eval' "q1: 1\nq1+nosuch"
            has "not defined" r
            eval' "q1" >>= has "not defined"

        it "shows the steps of an expression, folded away under the result" $ do
            r <- eval' "2*3+4"
            mapM_ (`has` r) ["Steps, right to left (2)", "3 + 4", "2 * 3 + 4"]
            eval' "5" >>= lacks "Steps, right to left"

        it "names each step's rule, carries its source span and lights the source on choice" $ do
            r <- eval' "2*3+4"
            mapM_
                (`has` r)
                [ "class=\"steps-source"
                , "data-step=\"0\""
                , "tabindex=\"0\""
                , "dyad + on two atoms, right side first"
                , "dyad * on two atoms, right side first"
                , "\"span\":[2,5]"
                ]
            js <- get "/assets/app.js"
            mapM_ (`has` js) ["showStep", "step-mark", "chooseStep", "Array.isArray(step.span)", "classList.toggle('step-current'"]
            css <- get "/assets/app.css"
            has ".step-mark" css

        it "explains every phrase with its meaning, value, source span and mathematics" $ do
            r <- eval' "2*3+4"
            mapM_
                (`has` r)
                [ "data-explainer"
                , "Explain this expression"
                , "mathtex-display"
                , "explainer-wrap"
                , "explain-row"
                , "data-explain-span=\"[0,5]\""
                , "data-explain-span=\"[2,5]\""
                , "multiply. The right side is worked out first"
                , ">14<"
                , ">7<"
                , "\\[2 \\times (3 + 4)\\]"
                , "evaluator: dyad * on two atoms, right side first"
                ]
            -- a single value still has mathematics and a phrase
            scalar <- eval' "5"
            mapM_ (`has` scalar) ["data-explainer", "\\[5\\]", "The whole number 5"]
            -- the repeat example reads as repetition, not as a mystery call
            rep <- eval' "{x*2}\\[5;1]"
            mapM_ (`has` rep) ["Repeat", "5 times", "starting from", "mathtex", "\\operatorname{trail}", "1 2 4 8 16 32"]
            -- til is the mathematical range, not an opaque function call
            til <- eval' "1+til 10"
            mapM_ (`has` til) ["\\left\\{0, 1, \\ldots, 9\\right\\}", "explain-tex", ">TeX source<"]
            -- MathJax is vendored offline; the source never needs a CDN
            css <- get "/assets/app.css"
            mapM_ (`has` css) [".mathtex-display", ".explain-list", ".explain-row-detail"]
            js <- get "/assets/app.js"
            mapM_ (`has` js) ["highlightSourceSpan", "chooseExplain", "dataset.explainSpan", ".explain-row", "MathJax.typesetPromise"]
            -- the explainer's pure helpers agree with the rendered page
            liftIO $ do
                phraseCount "2*3+4" `shouldBe` 5
                sourceTeX "2*3+4" `shouldBe` Just "2 \\times (3 + 4)"
                sourceTeX "1+til 10" `shouldBe` Just "1 + \\left\\{0, 1, \\ldots, 9\\right\\}"
                sourceTeX "2 xlog 8" `shouldBe` Just "\\log_{2}\\left(8\\right)"
                sourceTeX "2 xexp 10" `shouldBe` Just "2^{10}"
                sourceTeX "?[3<5;10;20]" `shouldBe` Just "\\begin{cases} 10, & \\text{if } (3 < 5) \\\\ 20, & \\text{otherwise} \\end{cases}"
                sourceTeX "3 mavg 10 20 30" `shouldBe` Just "\\operatorname{mavg}_{3}\\left(10,\\; 20,\\; 30\\right)"
                fmap (T.isInfixOf "\\begin{aligned}") (sourceTeX "a: 1; a+1") `shouldBe` Just True
                sourceTeX "2 +* " `shouldBe` Nothing

        it "runs a textbook page of worked examples, with mathematics and fresh-session explanations" $ do
            page <- getHx "/textbook"
            mapM_
                (`has` page)
                [ "class=\"textbook-page\""
                , "Examples, explained"
                , "data-textbook-example=\"0\""
                , "hx-post=\"/textbook/run\""
                , "mathtex-display"
                , "\\left\\{0, 1, \\ldots, 9\\right\\}"
                , "chapter-0"
                , "The books"
                , "Harmony"
                ]
            get "/textbook" >>= has "<html"
            nav <- get "/console"
            has "href=\"/textbook\"" nav
            -- a textbook line runs in a scratch session, keeping its scope
            _ <- eval' "keepme: 4321"
            result <- postForm "/textbook/run" [("expr", "{x*2}\\[5;1]"), ("scope", "tb-0")]
            mapM_ (`has` result) ["id=\"resulttb-0\"", "data-explainer", "Repeat", "1 2 4 8 16 32", "chart-tb-0"]
            eval' "keepme" >>= has "4321"
            -- a wrong scope is reduced to a plain word, never arbitrary markup
            scoped <- postForm "/textbook/run" [("expr", "1+1"), ("scope", "tb <script>")]
            has "id=\"resulttbscript\"" scoped
            -- blank input answers nothing
            blank <- postForm "/textbook/run" [("expr", "   ")]
            liftIO (bodyOf blank `shouldBe` "")

        it "draws a value the way it was asked to be looked at" $ do
            eval' "grid ((1 2);(3 4))" >>= has "\"kind\":\"heat\""
            eval' "waves ((1 2 3);(3 2 1))" >>= has "\"kind\":\"waves\""
            c <- eval' "circle (\"a\";\"b\")!0 0.5"
            mapM_ (`has` c) ["\"kind\":\"circle\"", "\"labels\":[\"a\",\"b\"]"]
            eval' "ruler 0.5 0.75" >>= has "\"kind\":\"ruler\""
            -- the value shown is the value itself, not the note about how to draw it
            eval' "grid ((1 2);(3 4))" >>= lacks "view"

        it "pre-fills the console from the address" $
            get "/console?expr=select%20from%20t" >>= has "select from t</textarea>"

        it "answers as it types, keeping nothing" $ do
            r <- evalPreview' "x: 5"
            has ">5<" r
            has "preview" r
            eval' "x" >>= has "not defined"
            h <- getHx "/console"
            lacks "x: 5" h

        it "lets a run take over from any pending or in-flight preview" $ do
            js <- get "/assets/app.js"
            let src = bodyOf js
                (_, cancelRest) = T.breakOn "function cancelPreview" src
                cancelBlock = T.take 320 cancelRest
                (_, submitRest) = T.breakOn "addEventListener('submit'" src
                submitHandler = T.take 320 submitRest
            liftIO $ T.isInfixOf "clearTimeout(previewTimer)" cancelBlock `shouldBe` True
            liftIO $ T.isInfixOf "previewSeq++" cancelBlock `shouldBe` True
            liftIO $ T.isInfixOf "previewController.abort()" cancelBlock `shouldBe` True
            liftIO $ T.isInfixOf "cancelPreview()" submitHandler `shouldBe` True
            mapM_
                (`has` js)
                [ "AbortController"
                , "htmx:beforeRequest"
                , "previewController === controller"
                ]

        it "stays quiet while a line is half typed" $
            evalPreview' "2 +* " >>= (\r -> liftIO (bodyOf r `shouldBe` ""))

        it "offers the numbers of the line for scrubbing" $ do
            r <- eval' "0.5+0.5"
            mapM_
                (`has` r)
                [ "data-nth=\"1\""
                , "data-start=\"4\""
                , "data-end=\"7\""
                , "data-scrub-widget"
                , "scrub-panel"
                , "data-scrub-range"
                , "data-scrub-input"
                , "data-scrub-fine"
                , "data-scrub-reset"
                , "gw-range"
                ]
            js <- get "/assets/app.js"
            mapM_
                (`has` js)
                [ "rewriteScrubSpan"
                , "initScrubWidget"
                , "parseNumberLiteral"
                , "scrubMetrics"
                , "updateScrubWidget"
                , "pointercancel"
                , "lostpointercapture"
                , "PageUp"
                , "gw-fill"
                ]
            lacks "replaceNth" js
        it "keeps negative literals whole and measures scrub spans in UTF-16" $ do
            neg <- eval' "-5+2"
            mapM_ (`has` neg) ["data-tok=\"-5\"", "data-start=\"0\"", "data-end=\"2\""]
            wide <- eval' "(count \"😀\"; 2.5)"
            mapM_ (`has` wide) ["data-tok=\"2.5\"", "data-start=\"13\"", "data-end=\"16\""]
        it "bounds a slider safely around large exponents" $ do
            r <- eval' "1.0e+30+1"
            mapM_ (`has` r) ["data-tok=\"1.0e+30\"", "data-start=\"0\"", "data-end=\"7\""]
            lacks "Infinity" r
            lacks "NaN" r

        it "marks numeric results for tweening and table cells for flashing" $ do
            scalar <- eval' "1+1"
            mapM_ (`has` scalar) ["data-gw-result", "data-gw-num=\"2\"", "data-gw-key=\"scalar\"", "data-gw-tween=\"true\""]
            tbl <- eval' "flip (\"sym\";\"price\")!(\"A\" \"B\";1 2.0)"
            mapM_ (`has` tbl) ["data-gw-num=\"1.0\"", "data-gw-num=\"2.0\"", "data-gw-key=\"t:1:0\""]

        it "offers to play the steps" $ eval' "2*3+4" >>= has "play-steps"

        it "draws a turtle's path" $ eval' "turtle 4#90" >>= has "\"kind\":\"turtle\""
        it "draws a list of points as a path, y against x" $ do
            eval' "(1 2;3 4;5 6)" >>= has "\"kind\":\"path\""
            eval' "{x,x*x}'0.2*til 26" >>= has "\"kind\":\"path\""
            -- a flat vector is a series against positions, not a path
            eval' "1 2 3" >>= has "\"kind\":\"line\""
        it "draws the descent's scan as the walk it is" $
            eval' "{x-0.01*grad[{+/x*x};x]}\\[50;1.0 1.0]" >>= has "\"kind\":\"path\""

        it "names its axes and gives a chart a description for a reader who cannot see it" $ do
            r <- eval' "1 2 3"
            mapM_ (`has` r) ["\"xName\":\"index\"", "\"yName\":\"value\"", "role=\"img\"", "aria-label=\"chart: line"]
            t <- eval' "flip (\"sym\";\"price\")!(\"A\" \"B\";1 2.0)"
            mapM_ (`has` t) ["\"kind\":\"bar\"", "\"xName\":\"sym\"", "\"yName\":\"price\""]
            h <- eval' "grid ((1 2);(3 4))"
            mapM_ (`has` h) ["\"xName\":\"column\"", "\"yName\":\"row\""]
            g <- eval' "grid ((\"data\";\"x\";\"y\";\"xName\";\"yName\")!((1 2;3 4);-1.0 1.0;2.0 1.0;\"re\";\"im\"))"
            mapM_ (`has` g) ["\"kind\":\"heat\"", "\"xName\":\"re\"", "\"yName\":\"im\"", "\"labels\":[\"-1.0\",\"1.0\"]", "\"yLabels\":[\"2.0\",\"1.0\"]"]

        it "keeps its charts honest about scale, origin, colour and zero-based indices" $ do
            js <- get "/assets/app.js"
            mapM_
                (`has` js)
                [ "squareGrid"
                , "equalGrid"
                , "_chartSpec"
                , "row ' + p.value[1] + ', column ' + p.value[0]"
                , "visualMap: { show: true"
                , "axisLabel: axisText"
                , "type: 'dashed'"
                , "spec.xName || 'index'"
                , "spec.yName || 'value'"
                , "point ' + p.dataIndex"
                ]
            lacks "'row ' + (p.value[1] + 1)" js

        it "keeps a chart alive across quick swaps and waits for ECharts and layout" $ do
            js <- get "/assets/app.js"
            mapM_
                (`has` js)
                [ "_chartRenderTimers"
                , "existing.resize()"
                , "existing.clear()"
                , "el._chartRetry"
                , "el.clientWidth === 0"
                , "requestAnimationFrame"
                ]
            lacks "existing.dispose()" js

    -- The word panel: the reference beside the console. Every name it lists
    -- must exist, and every value it quotes must be the value the example
    -- gives — a quoted value is a claim.
    describe "the word panel's names" $
        it "are all defined in the evaluator" $ do
            let known = M.keys prims <> map fst prelude <> adverbs <> queryWords
            forM_ glossary $ \e ->
                unless (wName e `elem` known) $
                    expectationFailure (T.unpack (wName e <> " is named by the panel but not defined in the evaluator"))

    describe "the word panel" $
        withState webApp $ do
            it "sits under the glyphs, filterable, with the vocabulary to hand" $ do
                r <- getHx "/console"
                mapM_ (`has` r) ["id=\"words\"", "word-filter", "word-row", "grad", "lsq", "trans", "dropout", "value", "select", "filter the words"]
                let body = bodyOf r
                liftIO $
                    T.length (fst (T.breakOn "Glyphs" body))
                        `shouldSatisfy` (< T.length (fst (T.breakOn "id=\"words\"" body)))

            it "runs every example and matches the value it quotes" $ do
                app <- getState
                liftIO $ forM_ glossary $ \e -> do
                    (r, _) <- evalLocked app (wTry e)
                    case r of
                        Left failure -> expectationFailure (T.unpack ("the example for " <> wName e <> " failed: " <> wTry e <> " gave " <> renderError failure))
                        Right v -> do
                            (w, _) <- evalLocked app (wGives e)
                            case w of
                                Left failure -> expectationFailure (T.unpack ("the quoted value for " <> wName e <> " does not run: " <> wGives e <> " gave " <> renderError failure))
                                Right target ->
                                    unless (matchValue v target) $
                                        expectationFailure (T.unpack (wName e <> ": " <> wTry e <> " gave " <> renderValue v <> ", but the panel quotes " <> wGives e <> " (" <> renderValue target <> ")"))

    -- Error coaching: a coaching line under the error, for the shapes the
    -- project is sure about, and never instead of the error itself.
    describe "error coaching" $
        withState webApp $ do
            it "suggests the nearest word for a mistyped name" $ do
                r <- eval' "flor 2.5"
                mapM_ (`has` r) ["Did you mean", ">floor</code>", "not defined"]
            it "says how to define a name when nothing is near" $
                eval' "zzzq 1" >>= has "name: expression"
            it "points at the store when a from-name is missing" $ do
                r <- eval' "select from nosuchtable"
                has "No table called" r
                has "not defined" r
            it "explains a lambda's arity" $ do
                r <- eval' "{[x;y] x+y} 1"
                mapM_ (`has` r) ["x, y, z", "takes 2 arguments, given 1"]
            it "says a verb takes one argument, or two with one on each side" $ do
                r <- eval' "+[1;2;3]"
                has "one on each side" r
            it "explains a shape mismatch" $ do
                r <- eval' "1 2 3+1 2"
                mapM_ (`has` r) ["same length", "3 against 2"]
            it "keeps each's sides in step" $ eval' "1 2 +'1 2 3" >>= has "Each wants both sides the same length"
            it "says what mm wants" $ eval' "1 2 mm 1 2 3.0" >>= has "inner sizes"
            it "says what reshape wants" $ eval' "2 3 reshape til 5" >>= has "multiplied"
            it "points at where for a text index" $ eval' "1 2 3@\"a\"" >>= has "Indexes are whole numbers"
            it "says an index is not a comparison" $ eval' "w: 100 200 300; w@0<150" >>= has "Say the index first"
            it "warns about the minus after a word" $ do
                _ <- eval' "x: 2.0"
                r <- eval' "exp -x"
                mapM_ (`has` r) ["function against float", "use the word", ">neg</code>"]
            it "coaches a query that lost its shape" $ eval' "select 2" >>= has "from names the table"
            it "coaches a definition waiting for its expression" $ eval' "t:" >>= has "after the colon"
            it "coaches a text left open" $ eval' "\"abc" >>= has "double quote"
            it "leaves unusual errors alone" $ eval' "1+\"a\"" >>= lacks "coach-note"
            it "says plus is not a sign when it has no one-argument meaning" $ do
                r <- eval' "+5"
                mapM_ (`has` r) ["coach-note", "add verb, not a sign", "negative number is written"]
            it "every line the coach offers runs" $ do
                app <- getState
                let failures =
                        [ ("flor 2.5", err NameErr "flor is not defined")
                        , ("zzzq 1", err NameErr "zzzq is not defined")
                        , ("select from nosuchtable", err NameErr "nosuchtable is not defined")
                        , ("{[x;y] x+y} 1", err RankErr "{}: takes 2 arguments, given 1")
                        , ("+[1;2;3]", err RankErr "+: takes one or two arguments")
                        , ("1 2 3+1 2", err LengthErr "+: 3 against 2")
                        , ("1 2 +'1 2 3", err LengthErr "': 2 against 3")
                        , ("1 2 mm 1 2 3.0", err LengthErr "mm: 2 against 3")
                        , ("2 3 reshape til 5", err LengthErr "reshape: 6 against 5")
                        , ("1 2 3@\"a\"", err TypeErr "@: ints indexed by text")
                        , ("w@0<150", err TypeErr "@: ints indexed by boolean")
                        , ("exp -x", err TypeErr "-: function against float")
                        , ("select 2", err ParseErr "unexpected end of input; expecting \"by\", ''', ',', '/', '[', '\\', or from")
                        , ("t:", err ParseErr "unexpected end of input; expecting '(', '{', literal, name, or verb")
                        , ("\"abc", err ParseErr "unexpected end of input; expecting '\"' or '\\'")
                        ]
                liftIO $ forM_ failures $ \(src, e) ->
                    forM_ (maybeToList (coach src e)) $ \a ->
                        forM_ (adviceTry a) $ \line -> do
                            (r, _) <- evalLocked app line
                            case r of
                                Left err2 -> expectationFailure (T.unpack ("the coach's try line " <> line <> " failed: " <> renderError err2))
                                Right _ -> pure ()

    -- The limits' coaching is pure, so it is said without a console.
    describe "what the coach says about a limit" $ do
        it "says what running out of time means" $
            case coach "" (err LimitErr "took longer than 10 seconds") of
                Just a -> adviceLine a `shouldSatisfy` T.isInfixOf "time limit"
                Nothing -> expectationFailure "no coaching for running out of time"
        it "says what a wide point means to grad" $
            case coach "grad[{+/x*x};til 20000]" (err LimitErr "grad: more than 10,000 numbers to vary") of
                Just a -> adviceLine a `shouldSatisfy` T.isInfixOf "derive the slope by hand"
                Nothing -> expectationFailure "no coaching for a wide point"

    -- A grad that falls back from the exact chain to nudging says so,
    -- naming the word that broke it, in one quiet line under the value.
    describe "when grad falls back to nudging" $
        withState webApp $ do
            it "names the severing word and says the gradient was measured" $ do
                r <- eval' "grad[{sum distinct x};1.0 2.0 3.0]"
                mapM_ (`has` r) ["coach-note", "could not carry the chain through", ">?</code>", "nudging", "finite-difference estimate", "1.0 1.0 1.0"]
            it "stays quiet when the exact chain holds" $ do
                r <- eval' "grad[{x*x};3]"
                has "6.0" r
                lacks "coach-note" r

    -- The console's first steps: an invitation on a fresh page, and a way to
    -- keep or send a line once it is worth keeping.
    describe "the console's first steps" $
        withState webApp $ do
            it "invites a first run on a fresh console" $ do
                r <- getHx "/console"
                mapM_ (`has` r) ["First steps", "data-expr=\"2*3+4\"", "data-expr=\"1 2 3+10\"", "Take the Guide"]
            it "keeps the invitation quiet once something has run" $ do
                _ <- eval' "1+1"
                h <- getHx "/console"
                lacks "First steps" h
                has "Results appear here" h
            it "steps aside when a line is already waiting" $
                getHx "/console?expr=1+1" >>= lacks "First steps"
            it "offers to share the line and save it as a script" $ do
                r <- getHx "/console?expr=a%0A1%20%2B%202"
                mapM_ (`has` r) ["data-share", "data-download"]
                -- the rendered share link carries the text, encoded
                has "console?expr=a%0A1%20%2B%202" r

    -- The room's map: the ways in, with progress read from the tables and
    -- a next step, on the console's empty state and on Quick start.
    describe "the room's map" $
        withState sampleApp $ do
            it "offers the ways in on a fresh console with progress and next steps" $ do
                r <- getHx "/console"
                mapM_
                    (`has` r)
                    [ "data-room-map"
                    , "Ways in"
                    , "Learn the language"
                    , "Take the Guide"
                    , "0 of 91 checked"
                    , "href=\"/guide/1/1\""
                    , "Start with Lesson 1, frame 1: No precedence"
                    , "Practise"
                    , "0 of 51 solved"
                    , "href=\"/learn/1\""
                    , "Start with puzzle 1: Add to every item"
                    , "Explore and play"
                    , "href=\"/explore\""
                    , "Open the experiment shelf"
                    , "Use it on a book"
                    , "href=\"/books\""
                    , "Open the chapter map"
                    , "More in the room"
                    , "href=\"/primer\""
                    , "href=\"/recursion\""
                    , "href=\"/tables\""
                    ]
                get "/guide/1/1" `shouldRespondWith` 200
                get "/learn/1" `shouldRespondWith` 200
                get "/explore" `shouldRespondWith` 200
                get "/books" `shouldRespondWith` 200
            it "shows the same map on Quick start" $ do
                r <- getHx "/start"
                mapM_
                    (`has` r)
                    [ "Quick start"
                    , "data-room-map"
                    , "Ways in"
                    , "0 of 91 checked"
                    , "0 of 51 solved"
                    , "href=\"/guide/1/1\""
                    , "href=\"/learn/1\""
                    , "href=\"/explore\""
                    , "href=\"/books\""
                    , "More in the room"
                    ]
            it "reads progress from the existing tables and points at the next step" $ do
                _ <- postForm "/guide/check" [("lesson", "1"), ("frame", "1"), ("expr", "2*3+4")]
                _ <- postForm "/learn/1/check" [("expr", "1 2 3+10")]
                console <- getHx "/console"
                mapM_
                    (`has` console)
                    [ "1 of 91 checked"
                    , "Pick up at Lesson 1, frame 2: Parentheses make the order"
                    , "href=\"/guide/1/2\""
                    , "1 of 51 solved"
                    , "Continue with puzzle 2: Right to left"
                    , "href=\"/learn/2\""
                    ]
                start <- getHx "/start"
                mapM_
                    (`has` start)
                    [ "1 of 91 checked"
                    , "Pick up at Lesson 1, frame 2: Parentheses make the order"
                    , "href=\"/guide/1/2\""
                    , "1 of 51 solved"
                    , "Continue with puzzle 2: Right to left"
                    , "href=\"/learn/2\""
                    ]
                get "/guide/1/2" `shouldRespondWith` 200
                get "/learn/2" `shouldRespondWith` 200
            it "leaves the console session untouched" $ do
                _ <- getHx "/start"
                _ <- getHx "/console"
                _ <- eval' "keepme: 4321"
                _ <- getHx "/start"
                _ <- getHx "/console"
                eval' "keepme" >>= has "4321"

    -- The shared interface layer: grouped navigation and reusable components
    -- on the tool surfaces, with the component rules in the stylesheet.
    describe "the shared design system" $
        withState sampleApp $ do
            it "groups the navigation by purpose and marks the current page" $ do
                r <- get "/console"
                mapM_
                    (`has` r)
                    [ "class=\"site-header\""
                    , "class=\"site-nav"
                    , "class=\"skip-link\""
                    , "Skip to content"
                    , "class=\"nav-group\""
                    , ">Work<"
                    , ">Learn<"
                    , ">Reference<"
                    , "aria-current=\"page\""
                    , "href=\"/console\""
                    , "href=\"/explore\""
                    , "href=\"/start\""
                    , "href=\"/guide\""
                    , "href=\"/learn\""
                    , "href=\"/books\""
                    , "href=\"/primer\""
                    , "href=\"/recursion\""
                    , "href=\"/tables\""
                    ]
            it "uses the shared page, panel, card and button components on the console" $ do
                r <- getHx "/console"
                mapM_
                    (`has` r)
                    [ "class=\"gw-page-head\""
                    , "class=\"gw-eyebrow\""
                    , "class=\"gw-page-title\""
                    , "class=\"gw-card\""
                    , "class=\"dock-card gw-panel\""
                    , "class=\"gw-btn gw-btn-primary run-btn\""
                    , "class=\"gw-chip\""
                    ]
            it "uses the shared components and a visible index on Explore" $ do
                r <- getHx "/explore"
                mapM_
                    (`has` r)
                    [ "class=\"gw-page-head\""
                    , "class=\"gw-experiment-index\""
                    , "class=\"gw-section-bar\""
                    , "class=\"gw-experiment-list\""
                    , "class=\"gw-btn gw-btn-secondary\""
                    , "class=\"gw-btn gw-btn-ghost\""
                    , "gw-cell"
                    , "class=\"gw-disclosure"
                    ]
                let body = bodyOf r
                    (beforeExperiments, _) = T.breakOn "id=\"experiments-title\"" body
                liftIO $ T.count "class=\"gw-experiment-index-link\"" body `shouldBe` length experiments
                liftIO $ beforeExperiments `shouldSatisfy` T.isInfixOf "gw-experiment-index"
            it "defines the tokens and component classes in the stylesheets" $ do
                css <- get "/assets/app.css"
                mapM_
                    (`has` css)
                    [ ":focus-visible"
                    , ".skip-link"
                    , ".site-nav"
                    , ".nav-link.is-active"
                    , ".gw-page-head"
                    , ".gw-card"
                    , ".gw-panel"
                    , ".gw-btn"
                    , ".gw-btn-primary"
                    , ".gw-chip"
                    , ".gw-tool-grid"
                    , ".gw-experiment-index"
                    , ".gw-experiment-body"
                    , ".gw-cell"
                    ]
                theme <- get "/assets/theme.css"
                mapM_
                    (`has` theme)
                    [ "--surface:"
                    , "--border:"
                    , "--text:"
                    , "--radius:"
                    , "--shadow-sm:"
                    , "--focus-ring:"
                    ]

    -- The microworld: experiments with named knobs, and a worksheet whose
    -- cells share the sheet's one session, the way the script it saves is
    -- one session. Nothing here touches the console.
    describe "the explore page" $
        withState sampleApp $ do
            it "is in the nav, with its experiment index, shells and worksheet" $ do
                nav <- get "/console"
                has "href=\"/explore\"" nav
                r <- getHx "/explore"
                mapM_
                    (`has` r)
                    [ "Explore"
                    , "gw-page-head"
                    , "gw-experiment-index"
                    , "Experiments"
                    , "The worksheet"
                    , "Add a cell"
                    , "Save as script"
                    , "id=\"cell-template\""
                    , "data-template=\"o: {[x] +/x*x}; o&#39;{x-"
                    , "type=\"range\""
                    , "hx-target=\"#cell-result-c1\""
                    , "id=\"cell-result-c1\""
                    ]
                forM_ experiments $ \x -> do
                    has ("id=\"experiment-" <> xId x <> "\"") r
                    has ("href=\"#experiment-" <> xId x <> "\"") r
                    has ("data-exp=\"" <> xId x <> "\"") r
                    has ("id=\"result-panel-" <> xId x <> "\"") r
                    has ("hx-get=\"/explore/experiment/" <> xId x <> "\"") r
                    has "hx-trigger=\"load\"" r
                    has (htmlEsc (xTitle x)) r
                    has (htmlEsc (fillKnobs x)) r
            it "renders experiment shells without precomputing every default" $ do
                r <- getHx "/explore"
                let b = bodyOf r
                liftIO $ do
                    T.isInfixOf "experiment-waiting" b `shouldBe` True
                    T.isInfixOf "chart-data" b `shouldBe` False
                    forM_ experiments $ \x -> do
                        T.isInfixOf ("hx-get=\"/explore/experiment/" <> xId x <> "\"") b `shouldBe` True
                        T.isInfixOf ("data-scope=\"" <> xId x <> "\"") b `shouldBe` False
                        T.isInfixOf ("id=\"result" <> xId x <> "\"") b `shouldBe` False
                        T.isInfixOf ("id=\"chart-" <> xId x <> "\"") b `shouldBe` False
            it "serves each experiment's default on its own scoped request" $ do
                forM_ experiments $ \x -> do
                    r <- getHx (TE.encodeUtf8 ("/explore/experiment/" <> xId x))
                    mapM_
                        (`has` r)
                        [ "data-scope=\"" <> xId x <> "\""
                        , "id=\"result" <> xId x <> "\""
                        , "id=\"chart-" <> xId x <> "\""
                        , "renderChart('chart-" <> xId x <> "'"
                        ]
                getHx "/explore/experiment/no-such-experiment" `shouldRespondWith` 404
            it "runs every experiment at its default and at an alternate" $ do
                app <- getState
                let alternates =
                        [ ("x-descent", [("alpha", "0.04"), ("steps", "100")])
                        , ("x-turtle", [("turns", "12"), ("angle", "30")])
                        , ("x-mavg", [("n", "5")])
                        , ("x-dropout", [("p", "0.0")])
                        , ("x-shade", [("cut", "0.25")])
                        , ("x-comma", [("n", "7")])
                        , ("x-lambdoma", [("n", "5")])
                        , ("x-spiral", [("legs", "7"), ("angle", "144")])
                        , ("x-net", [("alpha", "0.1"), ("steps", "40")])
                        , ("x-mandel", [("span", "0.8"), ("steps", "20")])
                        , ("x-gann-trend", [("seed", "10"), ("window", "20"), ("size", "0.5")])
                        , ("x-gann-retrace", [("retrace", "0.5"), ("window", "10"), ("size", "2")])
                        ]
                liftIO $
                    forM_ experiments $ \x ->
                        forM_ ([[]] <> [alts | (name, alts) <- alternates, name == xId x]) $ \alts -> do
                            (r, _) <- evalLocked app (fillWith x alts)
                            case r of
                                Left failure -> expectationFailure (T.unpack (xId x <> " failed on " <> fillWith x alts <> ": " <> renderError failure))
                                Right _ -> pure ()
            it "shows its sliders at the documented defaults" $ do
                r <- getHx "/explore"
                mapM_ (`has` r) ["value=\"0.01\"", "value=\"89\"", "value=\"25\"", "data-knob=\"cut\"", "data-knob=\"retrace\"", "data-knob=\"size\""]
            it "runs the Gann strategy shelf in the worksheet with a bar comparison" $ do
                sheet <- freshSheet
                let trend = fromMaybe (error "x-gann-trend missing") (findExperiment "x-gann-trend")
                    retrace = fromMaybe (error "x-gann-retrace missing") (findExperiment "x-gann-retrace")
                postForm "/explore/cell" [("expr", fillKnobs trend), ("scope", "c1"), ("sheet", sheet)]
                    >>= \r -> mapM_ (`has` r) ["data-scope=\"c1\"", "\"kind\":\"bar\"", "data-gw-result"]
                postForm "/explore/cell" [("expr", fillKnobs retrace), ("scope", "c2"), ("sheet", sheet)]
                    >>= \r -> mapM_ (`has` r) ["data-scope=\"c2\"", "\"kind\":\"bar\""]
            it "aligns the Gann shelf's signals with the next day's return" $ do
                app <- getState
                let trend = fromMaybe (error "x-gann-trend missing") (findExperiment "x-gann-trend")
                    retrace = fromMaybe (error "x-gann-retrace missing") (findExperiment "x-gann-retrace")
                (tr, _) <- liftIO (evalLocked app (fillKnobs trend))
                (rr, _) <- liftIO (evalLocked app (fillKnobs retrace))
                liftIO $ do
                    fmap renderValue tr `shouldBe` Right "(\"rule\" \"random\")!(0.4947706 0.4967522)"
                    fmap renderValue rr `shouldBe` Right "(\"rule\" \"random\")!(0.01786927 0.01578439)"
            it "runs a cell in the sheet's session and keeps the console clean" $ do
                sheet <- freshSheet
                _ <- postForm "/explore/cell" [("expr", "n: 5"), ("scope", "c1"), ("sheet", sheet)]
                eval' "n" >>= has "not defined"
                h <- getHx "/console"
                lacks "data-expr=\"n: 5\"" h
            it "lets one cell's names reach the next" $ do
                sheet <- freshSheet
                _ <- postForm "/explore/cell" [("expr", "q1: 1234567"), ("scope", "c1"), ("sheet", sheet)]
                postForm "/explore/cell" [("expr", "q1"), ("scope", "c2"), ("sheet", sheet)] >>= has "1234567"
            it "starts a sheet from the prelude" $ do
                sheet <- freshSheet
                postForm "/explore/cell" [("expr", "sum 1234 4321"), ("scope", "c1"), ("sheet", sheet)] >>= has "5555"
            it "keeps one sheet's names out of another" $ do
                _ <- postForm "/explore/cell" [("expr", "q2: 2468"), ("scope", "c1"), ("sheet", "sheetA")]
                postForm "/explore/cell" [("expr", "q2"), ("scope", "c2"), ("sheet", "sheetB")] >>= has "not defined"
            it "a cell that fails leaves the sheet as it was" $ do
                sheet <- freshSheet
                _ <- postForm "/explore/cell" [("expr", "w1: 414141"), ("scope", "c1"), ("sheet", sheet)]
                postForm "/explore/cell" [("expr", "w1: 42; 1 2+1 2 3"), ("scope", "c2"), ("sheet", sheet)] >>= has "length"
                postForm "/explore/cell" [("expr", "w1"), ("scope", "c3"), ("sheet", sheet)] >>= has "414141"
            it "an experiment's run and the sheet keep apart" $ do
                sheet <- freshSheet
                _ <- postForm "/explore/run" [("expr", "k1: 4"), ("scope", "x-t")]
                postForm "/explore/cell" [("expr", "k1"), ("scope", "c1"), ("sheet", sheet)] >>= has "not defined"
                _ <- postForm "/explore/cell" [("expr", "k2: 5"), ("scope", "c1"), ("sheet", sheet)]
                postForm "/explore/run" [("expr", "k2"), ("scope", "x-t")] >>= has "not defined"
            it "answers a knob move under its own scope" $
                postForm "/explore/run" [("expr", "1 2 3"), ("scope", "x-t")]
                    >>= \r -> mapM_ (`has` r) ["id=\"chart-x-t\"", "data-scope=\"x-t\""]
            it "serves the knob drag as an animated swap of the living chart" $
                get "/assets/app.js" >>= \js ->
                    mapM_
                        (`has` js)
                        [ "swapResult"
                        , "replaceLivingChart"
                        , "drawSpec(oldBox.id, spec, animate !== false)"
                        , "captureResultState"
                        , "restoreResultState"
                        , "tweenNumber"
                        , "animateNumericChanges"
                        ]
            it "shows a touch-friendly knob with endpoints, reset and presets" $ do
                r <- getHx "/explore"
                mapM_
                    (`has` r)
                    [ "gw-knob"
                    , "gw-knob-label"
                    , "gw-knob-reset"
                    , "data-default=\"0.01\""
                    , "data-knob-reset=\"alpha\""
                    , "gw-knob-end"
                    , "gw-knob-presets"
                    , "data-knob-preset=\"cut\""
                    , "data-gw-busy=\"\""
                    , "gw-range"
                    ]
            it "keeps motion tokens, touch sizing and reduced motion in the stylesheet" $ do
                css <- get "/assets/app.css"
                mapM_
                    (`has` css)
                    [ ".gw-range::-webkit-slider-runnable-track"
                    , ".gw-range::-moz-range-thumb"
                    , ".gw-knob-row"
                    , ".gw-knob-presets"
                    , "@media (pointer: coarse)"
                    , ".scrub-panel"
                    , ".scrub-widget.is-open"
                    , ".gw-result-enter"
                    , ".gw-num-flash"
                    , ".result-hud.is-busy"
                    , "view-transition-name: gw-view"
                    , "::view-transition-old(gw-view)"
                    , "@media (prefers-reduced-motion: reduce)"
                    ]
                theme <- get "/assets/theme.css"
                mapM_ (`has` theme) ["--motion-fast", "--motion-base", "--ease-out-ui"]
                js <- get "/assets/app.js"
                mapM_
                    (`has` js)
                    [ "globalViewTransitions = true"
                    , "htmx:beforeTransition"
                    , "prefersReducedMotion() || !id"
                    , "el._chartKind !== spec.kind"
                    , "document.getElementById(elId) !== el"
                    , "text: st.defaultTok"
                    , "toExponential"
                    , "state.focus"
                    , "preventScroll: true"
                    , "applyFocusInert"
                    , "e.key === 'Tab'"
                    , "!resp.ok"
                    , "sheet save failed"
                    ]
            it "keeps knob moves ahead of lazily loaded defaults" $ do
                js <- get "/assets/app.js"
                mapM_ (`has` js) ["retryExperimentDefault", "htmx:beforeSwap", "_knobMoved", "htmx:abort"]
                css <- get "/assets/app.css"
                mapM_ (`has` css) [".experiment-result", ".experiment-result.htmx-request", ".experiment-waiting"]
            it "answers with a chart under the cell's own scope" $ do
                sheet <- freshSheet
                r <- postForm "/explore/cell" [("expr", "1 2 3"), ("scope", "c7"), ("sheet", sheet)]
                mapM_ (`has` r) ["id=\"chart-c7\"", "data-scope=\"c7\"", "renderChart('chart-c7'"]
            it "believes a scope only as far as it is a plain word" $
                postForm "/explore/cell" [("expr", "1+1"), ("scope", "../../evil"), ("sheet", "s1")] >>= has "data-scope=\"evil\""
            it "believes a sheet only as far as it is a plain word" $ do
                _ <- postForm "/explore/cell" [("expr", "m1: 313131"), ("scope", "c1"), ("sheet", "a b/c")]
                postForm "/explore/cell" [("expr", "m1"), ("scope", "c2"), ("sheet", "abc")] >>= has "313131"
            it "keeps one stable sheet id across reloads" $ do
                r1 <- getHx "/explore"
                r2 <- getHx "/explore"
                let ids1 = nub (sheetIdsOf (bodyOf r1))
                    ids2 = nub (sheetIdsOf (bodyOf r2))
                liftIO $ do
                    ids1 `shouldSatisfy` ((== 1) . length)
                    ids1 `shouldBe` ids2
            it "resumes saved cells and their order across a reload" $ do
                sheet <- freshSheet
                _ <- postCells sheet ["a: 11", "b: a+1\nb", ""]
                r <- getHx "/explore"
                let b = bodyOf r
                liftIO $ do
                    T.isInfixOf "a: 11" b `shouldBe` True
                    T.isInfixOf "b: a+1" b `shouldBe` True
                    let (_, afterA) = T.breakOn "a: 11" b
                    T.isInfixOf "b: a+1" afterA `shouldBe` True
                has "Forget this sheet" r
            it "saves cells from a successful run and leaves them alone on a failing cell" $ do
                app <- getState
                sheet <- freshSheet
                _ <- postForm "/explore/cell" [("expr", "x: 5"), ("scope", "c1"), ("sheet", sheet), ("cells", cellsJson ["x: 5", "x+1"])]
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` ["x: 5", "x+1"]))
                _ <- postForm "/explore/cell" [("expr", "1 2+1 2 3"), ("scope", "c2"), ("sheet", sheet), ("cells", cellsJson ["bad"])]
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` ["x: 5", "x+1"]))
                postForm "/explore/cell" [("expr", "x"), ("scope", "c3"), ("sheet", sheet)] >>= has "5"
            it "Forget this sheet clears only that sheet's cells and names" $ do
                app <- getState
                sheet <- freshSheet
                _ <- postCells sheet ["a: 1"]
                _ <- postForm "/explore/cell" [("expr", "a: 41"), ("scope", "c1"), ("sheet", sheet)]
                _ <- postForm "/explore/cell" [("expr", "o: 9"), ("scope", "c1"), ("sheet", "other"), ("cells", cellsJson ["o: 9"])]
                postForm "/explore/reset" [("sheet", sheet)] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/explore"]}
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` []))
                liftIO (loadSheetCells (appHandle app) "other" >>= (`shouldBe` ["o: 9"]))
                postForm "/explore/cell" [("expr", "a"), ("scope", "c1"), ("sheet", sheet)] >>= has "not defined"
                postForm "/explore/cell" [("expr", "o"), ("scope", "c1"), ("sheet", "other")] >>= has "9"
            it "saves the worksheet in the page's script" $ do
                js <- get "/assets/app.js"
                mapM_ (`has` js) ["sheetCells", "/explore/sheet", "htmx:configRequest"]
            it "registers body listeners only after the DOM exists" $ do
                js <- get "/assets/app.js"
                let (beforeReady, _) = T.breakOn "DOMContentLoaded" (bodyOf js)
                liftIO $ T.isInfixOf "document.body.addEventListener" beforeReady `shouldBe` False
            it "keeps only the newest few sheets" $ do
                app <- getState
                _ <- postForm "/explore/cell" [("expr", "e1: 1"), ("scope", "c1"), ("sheet", "s1"), ("cells", cellsJson ["e1: 1"])]
                forM_ ["2", "3", "4", "5"] $ \n -> do
                    _ <- postForm "/explore/cell" [("expr", "e" <> n <> ": 1"), ("scope", "c1"), ("sheet", "s" <> n), ("cells", cellsJson ["e" <> n <> ": 1"])]
                    pure ()
                postForm "/explore/cell" [("expr", "e1"), ("scope", "c9"), ("sheet", "s1")] >>= has "not defined"
                postForm "/explore/cell" [("expr", "e5*11111"), ("scope", "c9"), ("sheet", "s5")] >>= has "11111"
                sheets <- liftIO (loadSheetSummaries (appHandle app))
                liftIO $ do
                    length sheets `shouldBe` 4
                    map fst sheets `shouldBe` ["s5", "s4", "s3", "s2"]
            it "serves the wrong turns as a lesson" $ do
                r <- get "/guide/6/1"
                has "swallowed by a product" r
                get "/guide/6/5" >>= has "atom is not a one-item vector"

    -- The lector's page: one local view of progress in each area, with
    -- separate resets that clear only their own state.
    describe "the lector's page" $
        withState sampleApp $ do
            it "is linked quietly from the console and lists every area accurately" $ do
                get "/console" >>= has "href=\"/teach\""
                sheet <- teachSetup
                r <- getHx "/teach"
                mapM_
                    (`has` r)
                    [ "Teaching"
                    , "Puzzles: 1 of 51 solved"
                    , "Guide: 1 of"
                    , "1 saved sheet"
                    , sheet
                    , "Recent console history"
                    , "99+1"
                    , "Reset puzzle progress"
                    , "Reset guide progress"
                    , "Reset worksheet sheets"
                    , "/print/primer"
                    , "/books"
                    ]
            it "resets puzzle progress only" $ do
                app <- getState
                sheet <- teachSetup
                postForm "/teach/reset/puzzles" [] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/teach"]}
                liftIO (PZ.loadProgress (appHandle app) >>= (`shouldBe` M.empty))
                guide <- liftIO (loadGuideProgress (appHandle app))
                liftIO (M.null guide `shouldBe` False)
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` ["t1: 777"]))
                liftIO (sampleTablesSurvive app)
            it "resets guide progress only" $ do
                app <- getState
                sheet <- teachSetup
                postForm "/teach/reset/guide" [] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/teach"]}
                liftIO (loadGuideProgress (appHandle app) >>= (`shouldBe` M.empty))
                p <- liftIO (PZ.loadProgress (appHandle app))
                liftIO (M.member 1 p `shouldBe` True)
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` ["t1: 777"]))
                liftIO (sampleTablesSurvive app)
            it "resets worksheet sheets only" $ do
                app <- getState
                sheet <- teachSetup
                postForm "/teach/reset/sheets" [] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/teach"]}
                liftIO (loadSheetCells (appHandle app) sheet >>= (`shouldBe` []))
                liftIO (loadSheetSummaries (appHandle app) >>= (`shouldBe` []))
                p <- liftIO (PZ.loadProgress (appHandle app))
                liftIO (M.member 1 p `shouldBe` True)
                guide <- liftIO (loadGuideProgress (appHandle app))
                liftIO (M.null guide `shouldBe` False)
                liftIO (sampleTablesSurvive app)
            it "does not disturb the console session" $ do
                _ <- eval' "keepme: 4321"
                _ <- getHx "/teach"
                eval' "keepme" >>= has "4321"

    -- Paper: a student copy with writing space, an answer key that differs
    -- only by the revealed answers, and reference booklets that print.
    describe "the printed workbook" $
        withState sampleApp $ do
            it "offers Print this lesson and Print this section from the live pages" $ do
                guide <- getHx "/guide/1/1"
                mapM_ (`has` guide) ["Print this lesson", "/print/guide/1", "/print/guide/1/answers"]
                companion <- getHx "/companion/learner/1"
                mapM_ (`has` companion) ["Print this section", "/print/companion/learner/1", "/print/companion/learner/1/answers"]
            it "prints every Guide frame's values on the key and blanks on the student copy" $
                forM_ lessons $ \l -> do
                    let base = "/print/guide/" <> T.pack (show (leNo l))
                    student <- getHx (TE.encodeUtf8 base)
                    key <- getHx (TE.encodeUtf8 (base <> "/answers"))
                    let sb = bodyOf student
                        kb = bodyOf key
                    liftIO $ do
                        T.isInfixOf "write-space" sb `shouldBe` True
                        T.isInfixOf "Answer:" sb `shouldBe` False
                        forM_ (leFrames l) $ \f -> do
                            T.isInfixOf (htmlEsc (frExpr f)) sb `shouldBe` True
                            T.isInfixOf (htmlEsc (frExpr f)) kb `shouldBe` True
                            forM_ (frExpected f) $ \w -> T.isInfixOf (htmlEsc w) kb `shouldBe` True
                            forM_ (frAnswer f) $ \a -> T.isInfixOf (htmlEsc a) kb `shouldBe` True
            it "prints every companion check's value on the key and a blank on the student copy" $
                forM_ companionDocs $ \cf -> forM_ (cfSections cf) $ \sec -> do
                    let base = "/print/companion/" <> cfSlug cf <> "/" <> T.pack (show (csNo sec))
                    student <- getHx (TE.encodeUtf8 base)
                    key <- getHx (TE.encodeUtf8 (base <> "/answers"))
                    let sb = bodyOf student
                        kb = bodyOf key
                        checks = [c | CCheck c <- csItems sec]
                    liftIO $
                        forM_ checks $ \c -> do
                            T.isInfixOf (htmlEsc (ccCode c)) sb `shouldBe` True
                            T.isInfixOf (htmlEsc (ccCode c)) kb `shouldBe` True
                            T.isInfixOf (htmlEsc (ccWant c)) kb `shouldBe` True
                            T.isInfixOf "write-space" sb `shouldBe` True
            it "prints the reference booklets and styles paper deliberately" $ do
                getHx "/primer" >>= has "/print/primer"
                getHx "/recursion" >>= has "/print/recursion"
                getHx "/print/primer" >>= \r -> mapM_ (`has` r) ["Reference booklet", "read from the right"]
                getHx "/print/recursion" >>= has "Recursion in Goodward"
                css <- get "/assets/app.css"
                mapM_ (`has` css) ["@media print", ".write-space", ".print-hide"]

    -- The lesson-file format: guide lessons as plain text, parsed at
    -- startup, checked by the same loop that checks every frame.
    describe "the lesson files" $ do
        it "parses a lesson file into lessons and frames" $
            case parseLessons good of
                Left (n, why) -> expectationFailure ("line " <> show n <> ": " <> T.unpack why)
                Right ls -> case ls of
                    (l : _) -> do
                        rlNo l `shouldBe` 9
                        rlTitle l `shouldBe` "A test lesson"
                        rlBlurb l `shouldBe` "Made for the test."
                        rlCompanion l `shouldBe` Just "learner.txt §3"
                        length (rlFrames l) `shouldBe` 2
                        case rlFrames l of
                            (f1 : f2 : _) -> do
                                rfBody f1 `shouldBe` ["First paragraph with `code`.", "Second paragraph."]
                                rfGiven f1 `shouldBe` ["x: 1 2 3"]
                                rfMayFail f1 `shouldBe` False
                                rfOpen f2 `shouldBe` "1+1"
                                rfTask f2 `shouldBe` Nothing
                            _ -> expectationFailure "two frames were expected"
                    [] -> expectationFailure "no lesson"
        it "fails loudly, with the line and the reason" $ do
            case parseLessons "hello there" of
                Left (n, why) -> do
                    n `shouldBe` 1
                    why `shouldSatisfy` T.isInfixOf "unknown"
                Right _ -> expectationFailure "a bare line parsed"
            case parseLessons "# 1: L\nblurb: b\n## 1: F\n> prose\n" of
                Left (n, why) -> do
                    n `shouldBe` 3
                    why `shouldSatisfy` T.isInfixOf "open"
                Right _ -> expectationFailure "a frame without an open parsed"

    describe "the lesson files on the page" $
        withState sampleApp $ do
            it "the shipped lesson files parse and land on the guide" $ do
                liftIO (fileRaw `shouldSatisfy` not . null)
                liftIO $ do
                    length lessons `shouldBe` 17
                    case filter ((== 7) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 9
                        [] -> expectationFailure "the series lesson did not land"
                    case filter ((== 8) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 8
                        [] -> expectationFailure "the functions lesson did not land"
                    case filter ((== 9) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 7
                        [] -> expectationFailure "the derivatives lesson did not land"
                    case filter ((== 10) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 6
                        [] -> expectationFailure "the sine lesson did not land"
                    case filter ((== 11) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 6
                        [] -> expectationFailure "the your-own-data lesson did not land"
                    case filter ((== 12) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 9
                        [] -> expectationFailure "the series sequel lesson did not land"
                    case filter ((== 13) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 6
                        [] -> expectationFailure "the complex numbers lesson did not land"
                    case filter ((== 14) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 5
                        [] -> expectationFailure "the escape-time lesson did not land"
                    case filter ((== 15) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 6
                        [] -> expectationFailure "the loss lesson did not land"
                    case filter ((== 16) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 7
                        [] -> expectationFailure "the reading-a-chart lesson did not land"
                    case filter ((== 17) . leNo) lessons of
                        (l : _) -> length (leFrames l) `shouldBe` 6
                        [] -> expectationFailure "the groups-and-joins lesson did not land"
                r <- getHx "/guide"
                has "A series of integers" r
                has "Functions, inside and out" r
                has "Derivatives, hand and machine" r
                has "Build sin from nothing" r
                has "Your own data" r
                has "The sequel to A series of integers" r
                has "Complex numbers, by pairs" r
                has "Escape time, a set drawn by a function" r
                has "The loss, beside The Little Learner" r
                has "Reading a chart" r
                has "Groups and joins" r
            it "links every lesson's companion field to a readable section" $ do
                let linked = [(l, target) | l <- lessons, Just target <- [leCompanion l]]
                liftIO $ null linked `shouldBe` False
                forM_ linked $ \(l, target) ->
                    case companionSectionFor target of
                        Nothing -> liftIO (expectationFailure (T.unpack ("unresolved companion link: " <> target)))
                        Just sec -> do
                            let href = companionHref (csFile sec) (csNo sec)
                                path = "/guide/" <> T.pack (show (leNo l)) <> "/1"
                            page <- getHx (TE.encodeUtf8 path)
                            has ("href=\"" <> href <> "\"") page
                            has "The whole chapter in the companion reader" page
                            get (TE.encodeUtf8 href) `shouldRespondWith` 200
            it "draws the escape-time picture as a heat grid with its real and imaginary axes" $ do
                let target = [(l, f) | l <- lessons, leNo l == 14, f <- leFrames l, frNo f == 4]
                case target of
                    [(_, f)] -> do
                        r <- postForm "/guide/check" [("lesson", "14"), ("frame", "4"), ("expr", frExpr f)]
                        mapM_ (`has` r) ["data-guide-verdict=\"explore\"", "\"kind\":\"heat\"", "\"xName\":\"re\"", "\"yName\":\"im\"", "\"labels\":[\"-2.0\",\"-1.75\"", "\"yLabels\":[\"2.0\",\"1.75\""]
                    _ -> liftIO (expectationFailure "lesson 14 frame 4 was not found")
            it "draws the reading-a-chart lesson's examples with the rules it teaches" $ do
                let target n = [(l, f) | l <- lessons, leNo l == 16, f <- leFrames l, frNo f == n]
                    checks =
                        [ (1, ["\"kind\":\"line\"", "\"xName\":\"index\"", "\"yName\":\"value\""])
                        , (2, ["\"kind\":\"bar\"", "\"xName\":\"day\"", "\"yName\":\"sales\""])
                        , (3, ["\"kind\":\"line\"", "\"values\":[-2,-1,0,1,2]"])
                        , (4, ["\"kind\":\"path\"", "\"xName\":\"x\"", "\"yName\":\"y\""])
                        , (5, ["\"kind\":\"turtle\""])
                        , (6, ["\"kind\":\"heat\"", "\"xName\":\"column\"", "\"yName\":\"row\""])
                        , (7, ["\"kind\":\"waves\"", "\"yName\":\"wave\""])
                        ]
                forM_ checks $ \(n, needles) ->
                    case target n of
                        [(_, f)] -> do
                            let src = fromMaybe (frExpr f) (frAnswer f)
                            r <- postForm "/guide/check" [("lesson", "16"), ("frame", T.pack (show n)), ("expr", src)]
                            has "data-guide-verdict=\"yes\"" r
                            mapM_ (`has` r) needles
                        _ -> liftIO (expectationFailure ("lesson 16 frame " <> show n <> " was not found"))

    describe "guarded" $
        it "keeps an unexpected exception as a reported failure" $ do
            guarded (pure (1 :: Int)) >>= \case
                Right 1 -> pure ()
                _ -> expectationFailure "the happy path was not Right 1"
            guarded (evaluate (error "boom")) >>= \case
                Left _ -> pure ()
                Right _ -> expectationFailure "the exception was swallowed"
            guarded (throwIO UserInterrupt) `shouldThrow` (== UserInterrupt)
            guarded (throwIO ThreadKilled) `shouldThrow` (== ThreadKilled)

    describe "a token worth having" $
        it "is not empty and carries only characters a cookie value can" $ do
            usableToken "sesame" `shouldBe` True
            usableToken "" `shouldBe` False
            usableToken "a b" `shouldBe` False
            usableToken "a;b" `shouldBe` False
            usableToken "a,b" `shouldBe` False
            usableToken "a\"b" `shouldBe` False
            usableToken "a\\b" `shouldBe` False

    describe "a token, when set" $
        withTokenApp $ do
            it "refuses a request with no token" $ get "/console" `shouldRespondWith` 401
            it "answers a post that lacks the token before the console sees it, leaving the session alone" $ do
                request methodPost "/eval" [("Content-Type", "application/x-www-form-urlencoded"), ("HX-Request", "true")] "expr=x: 5" `shouldRespondWith` 401
                h <- request methodGet "/console" [("Cookie", "goodward_token=sesame")] ""
                liftIO (bodyOf h `shouldSatisfy` (not . T.isInfixOf "data-expr=\"x: 5\""))
            it "serves a request that carries the cookie" $
                request methodGet "/console" [("Cookie", "goodward_token=sesame")] "" `shouldRespondWith` 200
            it "serves the vendored assets to a request that carries the cookie" $
                request methodGet "/assets/vendor/htmx-2.0.4.min.js" [("Cookie", "goodward_token=sesame")] "" `shouldRespondWith` 200
            it "serves a request that carries the bearer header" $
                request methodGet "/console" [("Authorization", "Bearer sesame")] "" `shouldRespondWith` 200
            it "reads the bearer scheme without regard to case" $
                request methodGet "/console" [("Authorization", "bearer sesame")] "" `shouldRespondWith` 200
            it "turns a matching ?token= into a cookie and a redirect" $ do
                r <- request methodGet "/console?token=sesame" [] ""
                liftIO (simpleStatus r `shouldBe` toEnum 303)
                liftIO (lookup "Set-Cookie" (simpleHeaders r) `shouldSatisfy` maybe False (("goodward_token=sesame" `T.isInfixOf`) . TE.decodeUtf8))
            it "does not evaluate a post that only has ?token=" $
                request methodPost "/eval?token=sesame" [("Content-Type", "application/x-www-form-urlencoded")] "expr=drop t" `shouldRespondWith` 303
            it "refuses a wrong token" $ get "/console?token=nope" `shouldRespondWith` 401

    describe "tables and the game" $ withState sampleApp $ do
        it "lists stored tables with their size and columns, and not the program's own" $ do
            _ <- postForm "/learn/1/check" [("expr", "1")]
            r <- getHx "/tables"
            mapM_ (`has` r) ["trades", "1,000,000 rows", "price", "float", "auctions", "titles", "sequences", "Query it"]
            lacks "_progress" r

        it "shows the chapters and which puzzles are open" $ do
            r <- getHx "/learn"
            mapM_ (`has` r) ["Arrays", "A trading day", "An ad exchange day", "The movie database", "Number sequences", "Open", "Locked", "Reset progress", "/learn/reset", "Teacher mode: off"]

        it "reads the series table in the Learn chapter" $ do
            get "/learn/46" >>= has "The table of series"
            solved <- postForm "/learn/46/check" [("expr", "select value from sequences where name=\"fib\"")]
            has "Solved." solved

        it "keeps a puzzle shut until the one before it is solved" $ do
            get "/learn/2" `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/learn"]}
            wrong <- postForm "/learn/1/check" [("expr", "1 2 3+1")]
            mapM_ (`has` wrong) ["You got", "Target", "2 3 4", "11 12 13"]
            get "/learn/2" `shouldRespondWith` 303
            solved <- postForm "/learn/1/check" [("expr", "11 12 13")]
            has "Solved." solved
            has "/learn/2" solved
            get "/learn/2" `shouldRespondWith` 200

        it "shows a puzzle with its target and gives a hint on request" $ do
            r <- getHx "/learn/11"
            mapM_ (`has` r) ["Volume by symbol", "Target", "ALFA"]
            postForm "/learn/11/hint" [] >>= has "select"

        it "offers an answer after three misses, and escapes what was typed" $ do
            _ <- postForm "/learn/19/check" [("expr", "1")]
            _ <- postForm "/learn/19/check" [("expr", "\"<b>\"")]
            second <- postForm "/learn/19/check" [("expr", "\"<b>\"")]
            has "Show an answer" second
            lacks "<b>" second
            first <- postForm "/learn/11/check" [("expr", "nosuch")]
            has "not defined" first
            lacks "Show an answer" first

        it "walks the hint ladder from a first hint to a concrete second hint before the answer" $ do
            first <- postForm "/learn/1/check" [("expr", "1")]
            mapM_ (`has` first) ["Hint:", "A number next to a vector"]
            lacks "A stronger hint" first
            lacks "Show an answer" first
            second <- postForm "/learn/1/check" [("expr", "1")]
            has "A stronger hint" second
            has "Put the vector on the left" second
            lacks "Show an answer" second
            third <- postForm "/learn/1/check" [("expr", "1")]
            has "Show an answer" third

        it "ends a chapter with a recap of its words and an ungraded variation" $ do
            app <- getState
            let mine = filter ((== PZ.Ciphers) . PZ.pzChapter) PZ.puzzles
            responses <-
                mapM
                    (\p -> postForm (TE.encodeUtf8 ("/learn/" <> T.pack (show (PZ.pzId p)) <> "/check")) [("expr", PZ.pzAnswer p)])
                    mine
            let lastResponse = last responses
            mapM_ (`has` lastResponse) ["Chapter complete: Ciphers", "Words used", "vs", "ord", "Try your own variation:", "/console?expr=", "Back to the chapters"]
            progressBefore <- liftIO (PZ.loadProgress (appHandle app))
            get "/console?expr=1%2B1" `shouldRespondWith` 200
            progressAfter <- liftIO (PZ.loadProgress (appHandle app))
            liftIO $ progressAfter `shouldBe` progressBefore

        it "holds the answer back in teacher mode until the teacher asks" $ do
            page <- getHx "/learn?teacher=1"
            mapM_ (`has` page) ["Teacher mode: on", "Answers are held back", "/learn/1?teacher=1"]
            puzzle <- getHx "/learn/19?teacher=1"
            mapM_ (`has` puzzle) ["Teacher mode: on", "Reveal answer", "Turn off"]
            first <- postForm "/learn/19/check" [("expr", "1"), ("teacher", "1")]
            second <- postForm "/learn/19/check" [("expr", "1"), ("teacher", "1")]
            third <- postForm "/learn/19/check" [("expr", "1"), ("teacher", "1")]
            has "A stronger hint" second
            mapM_
                (\r -> lacks "Show an answer" r >> lacks "select rate: avg won by exchange from auctions" r)
                [first, second, third]
            revealed <- postForm "/learn/19/reveal?teacher=1" []
            has "select rate: avg won by exchange from auctions" revealed

        it "resets only puzzle progress from Learn, leaving guide progress and sample tables alone" $ do
            app <- getState
            _ <- postForm "/guide/check" [("lesson", "1"), ("frame", "1"), ("expr", "2*3+4")]
            _ <- postForm "/learn/1/check" [("expr", "1 2 3+10")]
            liftIO (PZ.loadProgress (appHandle app) >>= \p -> M.member 1 p `shouldBe` True)
            liftIO (loadGuideProgress (appHandle app) >>= \g -> M.null g `shouldBe` False)
            postForm "/learn/reset" [] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/learn"]}
            liftIO (PZ.loadProgress (appHandle app) >>= (`shouldBe` M.empty))
            liftIO (loadGuideProgress (appHandle app) >>= \g -> M.null g `shouldBe` False)
            tables <- liftIO (storeTables (appStore app))
            liftIO (tables `shouldSatisfy` elem "trades")
            rows <- liftIO (storeCount (appStore app) "trades" [])
            liftIO (rows `shouldSatisfy` (> 0))
            get "/learn/2" `shouldRespondWith` 303

        it "says what to run when a chapter's data is missing" $ do
            _ <- postForm "/eval" [("expr", "drop titles")]
            _ <- postForm "/eval" [("expr", "drop trades")]
            r <- getHx "/learn"
            mapM_ (`has` r) ["just fetch-movies", "just reset-data"]
            get "/learn/11" `shouldRespondWith` 303
            get "/learn/27" `shouldRespondWith` 303

        it "runs every example on the console page without an error" $ do
            app <- getState
            liftIO $ forM_ (concatMap snd examples) $ \(_, src) -> do
                (r, _) <- evalLocked app src
                case r of
                    Right _ -> pure ()
                    Left e -> expectationFailure (T.unpack (src <> " failed: " <> renderError e))

        it "has a quick start page that takes one program apart, every piece opening in the console" $ do
            r <- getHx "/start"
            mapM_ (`has` r) ["Quick start", "a day&#39;s bidding report", "Open in the console", "If you know SQL", "/console?expr="]
            get "/start" >>= has "<html"

        it "has a language and syntax primer, every example opening in the console" $ do
            r <- getHx "/primer"
            mapM_ (`has` r) ["Language and syntax primer", "read from the right", "A verb&#39;s meaning depends on its left", "Corner cases worth knowing", "Open in the console", "/console?expr="]
            get "/primer" >>= has "<html"
            get "/console" >>= has "href=\"/primer\""
            get "/guide" >>= has "/primer"

        it "runs every primer example and checks the value it gives" $ do
            app <- getState
            liftIO $ forM_ primerExamples $ \e -> do
                got <- runWith (appStore app) (peNeeds e <> [peCode e])
                want <- runWith (appStore app) (peNeeds e <> [peGives e])
                case (got, want) of
                    (Left why, _) -> expectationFailure (T.unpack (peCode e <> " failed: " <> renderError why))
                    (_, Left why) -> expectationFailure (T.unpack (peGives e <> " failed: " <> renderError why))
                    (Right v, Right w) ->
                        matchValue v w `shouldBe` True

        it "the primer's corner cases are really corner cases" $ do
            app <- getState
            liftIO $ forM_ primerTraps $ \t -> do
                right <- runWith (appStore app) (ptNeeds t <> [ptRight t])
                wrong <- runWith (appStore app) (ptNeeds t <> [ptWrong t])
                case right of
                    Left e -> expectationFailure (T.unpack (ptRight t <> " failed: " <> renderError e))
                    Right rv -> case wrong of
                        Left _ -> pure ()
                        Right wv -> matchValue wv rv `shouldBe` False

        it "has a recursion guide, every example opening in the console" $ do
            r <- getHx "/recursion"
            mapM_ (`has` r) ["Recursion in Goodward", "The Rosetta stone", "Shape 1", "Shape 2", "Corner cases worth knowing", "Open in the console", "/console?expr="]
            get "/recursion" >>= has "<html"
            get "/console" >>= has "href=\"/recursion\""
            get "/primer" >>= has "/recursion"
            get "/guide" >>= has "/recursion"

        it "runs every recursion guide example and checks the value it gives" $ do
            app <- getState
            liftIO $ forM_ recursionExamples $ \e -> do
                got <- runWith (appStore app) (peNeeds e <> [peCode e])
                want <- runWith (appStore app) (peNeeds e <> [peGives e])
                case (got, want) of
                    (Left why, _) -> expectationFailure (T.unpack (peCode e <> " failed: " <> renderError why))
                    (_, Left why) -> expectationFailure (T.unpack (peGives e <> " failed: " <> renderError why))
                    (Right v, Right w) -> matchValue v w `shouldBe` True

        it "the recursion guide's corner cases are really corner cases" $ do
            app <- getState
            liftIO $ forM_ recursionTraps $ \t -> do
                right <- runWith (appStore app) (ptNeeds t <> [ptRight t])
                wrong <- runWith (appStore app) (ptNeeds t <> [ptWrong t])
                case right of
                    Left e -> expectationFailure (T.unpack (ptRight t <> " failed: " <> renderError e))
                    Right rv -> case wrong of
                        Left _ -> pure ()
                        Right wv -> matchValue wv rv `shouldBe` False

        it "runs the quick start's program and every piece of it" $ do
            app <- getState
            liftIO $ forM_ ((drop 1 quickStartProgram, "report") : [(needs, line) | (needs, line) <- quickStartSnippets]) $ \(needs, line) -> do
                (r, _) <- evalLocked app (T.intercalate "\n" (needs <> [line]))
                case r of
                    Right _ -> pure ()
                    Left e -> expectationFailure (T.unpack (line <> " failed: " <> renderError e))

        it "has a books page that walks the learning path, every piece opening in the console" $ do
            r <- getHx "/books"
            mapM_ (`has` r) ["The books", "The Little Learner", "Dive into Deep Learning", "Open in the console", "Three readings", "/console?expr="]
            -- the chapter map comes first, with the book's chapter beside the companion line
            mapM_ (`has` r) ["The chapter map", "1. A line", "learner.txt §1", "3. The loss", "33.21", "2. Linear regression", "linear.txt"]
            get "/books" >>= has "<html"

        it "runs the books page's snippets" $ do
            app <- getState
            liftIO $ forM_ booksSnippets $ \(needs, line) -> do
                (r, _) <- evalLocked app (T.intercalate "\n" (needs <> [line]))
                case r of
                    Right _ -> pure ()
                    Left e -> expectationFailure (T.unpack (line <> " failed: " <> renderError e))

        it "parses every companion file into sections from its own => lines" $ do
            getHx "/companion/learner" >>= has "Learning from data"
            liftIO $ do
                length companionDocs `shouldBe` length companionFiles
                forM_ (zip companionFiles companionDocs) (uncurry assertCompanionFile)
                case companionDocs of
                    (learner : _) -> do
                        length (cfSections learner) `shouldBe` 13
                        map csTitle (cfSections learner) `shouldSatisfy` ("1. A line" `elem`)
                    [] -> expectationFailure "no companion files parsed"
                assertCompanionLinks

        it "renders a companion section and checks its cells with the definitions in order" $ do
            r <- getHx "/companion/learner"
            mapM_ (`has` r) ["Learning from data", "1. A line", "13. Choosing among several", "/companion/learner/13"]
            get "/companion/learner/1" >>= has "<html"
            page <- getHx "/companion/learner/1"
            mapM_ (`has` page) ["A line", "(line 7.3) 1.0 0.0", "7.3", "/companion/learner/1/check"]
            -- a later section carries its earlier definitions in the code shown
            getHx "/companion/learner/3" >>= \p3 -> mapM_ (`has` p3) ["l2: {[target]", "obj: (l2 line)", "33.21"]
            ok <- postForm "/companion/learner/1/check" [("cell", "0"), ("expr", "(line 7.3) 1.0 0.0")]
            has "data-guide-verdict=\"yes\"" ok
            has "7.3" ok
            -- each check cell gets its own chart/data scope, so two cells can both draw
            chartCell <- postForm "/companion/learner/1/check" [("cell", "1"), ("expr", "(line 2 1 4 3.0) 1.0 0.5")]
            mapM_
                (`has` chartCell)
                [ "data-guide-verdict=\"yes\""
                , "id=\"chart-1-1\""
                , "renderChart('chart-1-1'"
                , "id=\"chart-data-1-1\""
                ]
            lacks "id=\"chart\"" chartCell
            miss <- postForm "/companion/learner/1/check" [("cell", "0"), ("expr", "1+1")]
            has "data-guide-verdict=\"not-yet\"" miss
            -- a check in section 3 needs the definitions from sections 1 and 3
            ok3 <- postForm "/companion/learner/3/check" [("cell", "0"), ("expr", "obj 0 0.0")]
            has "data-guide-verdict=\"yes\"" ok3
            has "33.21" ok3
            miss3 <- postForm "/companion/learner/3/check" [("cell", "0"), ("expr", "1")]
            has "data-guide-verdict=\"not-yet\"" miss3
            get "/companion/nope/1" `shouldRespondWith` 404
            get "/companion/learner/999" `shouldRespondWith` 404
            postForm "/companion/learner/1/check" [("cell", "999"), ("expr", "1")] `shouldRespondWith` 404

        it "serves the Fourier companion as four checked sections by pairs" $ do
            index <- getHx "/companion/fourier"
            mapM_
                (`has` index)
                [ "Fourier analysis by pairs, a checked companion"
                , "1. A tone and its transform"
                , "2. Inverse and energy"
                , "3. Two tones and beating"
                , "4. A square wave from partial sines"
                , "/companion/fourier/4"
                ]
            get "/companion/fourier/1" >>= has "<html"
            section <- getHx "/companion/fourier/1"
            mapM_
                (`has` section)
                [ "A tone and its transform"
                , "cos omega*n"
                , "shape z"
                , "8 2"
                , "/companion/fourier/1/check"
                ]
            ok <- postForm "/companion/fourier/1/check" [("cell", "5"), ("expr", "shape z")]
            has "data-guide-verdict=\"yes\"" ok
            has "8 2" ok
            miss <- postForm "/companion/fourier/1/check" [("cell", "5"), ("expr", "1+1")]
            has "data-guide-verdict=\"not-yet\"" miss

        it "serves the Kayser companion as four checked harmonic sections" $ do
            index <- getHx "/companion/kayser"
            mapM_
                (`has` index)
                [ "harmonic analysis, as checked lines"
                , "1. The overtone series and intervals"
                , "2. The Lambdoma"
                , "3. Harmonic proportions and combination tones"
                , "4. Scales, tempering and beats"
                , "/companion/kayser/4"
                ]
            get "/companion/kayser/1" >>= has "<html"
            section <- getHx "/companion/kayser/1"
            mapM_
                (`has` section)
                [ "The overtone series and intervals"
                , "h: 1+til 8"
                , "cents: {[r] 1200*2 xlog r}"
                , "1 2 3 4 5 6 7 8"
                , "/companion/kayser/1/check"
                ]
            ok <- postForm "/companion/kayser/1/check" [("cell", "0"), ("expr", "h")]
            has "data-guide-verdict=\"yes\"" ok
            has "1 2 3 4 5 6 7 8" ok
            miss <- postForm "/companion/kayser/1/check" [("cell", "0"), ("expr", "1+1")]
            has "data-guide-verdict=\"not-yet\"" miss

        it "links the books page to the companion reader" $ do
            r <- getHx "/books"
            mapM_ (`has` r) ["Read a companion section", "/companion/learner/1", "Read this section", "learner (13 sections)"]
            page <- getHx "/companion/learner/1"
            mapM_ (`has` page) ["← The books", "/companion/learner/2"]

        it "shows the Fashion-MNIST companions with the fetch recipe until the data arrives" $ do
            books <- getHx "/books"
            has "softmax-fashion (5 sections)" books
            has "mlp-fashion (7 sections)" books
            index <- getHx "/companion/softmax-fashion"
            mapM_ (`has` index) ["Softmax regression on real Fashion-MNIST pixels", "just fetch-fashion", "1. The real data"]
            section <- getHx "/companion/softmax-fashion/1"
            mapM_ (`has` section) ["just fetch-fashion", "count t", "=&gt; ", "600"]
            lacks "/companion/softmax-fashion/1/check" section
            stale <- postForm "/companion/softmax-fashion/1/check" [("cell", "0"), ("expr", "count t")]
            has "just fetch-fashion" stale
            lacks "data-guide-verdict" stale

        it "maps every chapter to a line the companion file checks, and runs it" $ do
            app <- getState
            files <- liftIO $ mapM (\f -> (,) f <$> TIO.readFile (T.unpack ("examples/" <> f))) companionFiles
            liftIO $ forM_ (concatMap snd chapterMap) $ \entry -> do
                let (file, want) = (T.takeWhile (/= ' ') (meFile entry), meExpected entry)
                    src = T.intercalate "\n" (meNeeds entry <> [meLine entry])
                case lookup file files of
                    Nothing -> expectationFailure (T.unpack ("no companion file " <> file))
                    Just body -> do
                        body `shouldSatisfy` T.isInfixOf ("=> " <> want)
                        -- the section the map names is a header the file itself carries
                        let section = T.strip (T.dropWhile (/= '§') (meFile entry))
                            hs = headersOf body
                            loc = T.drop 1 section
                        case (T.stripPrefix "§" section, T.all isDigit (T.takeWhile (/= '.') loc)) of
                            (Just _, True) -> hs `shouldSatisfy` any (T.isPrefixOf (T.takeWhile (/= '.') loc <> "."))
                            (Just _, False) -> hs `shouldSatisfy` any (loc `T.isInfixOf`)
                            _ -> expectationFailure "no section in the file field"
                (r, _) <- evalLocked app src
                case r of
                    Left e -> expectationFailure (T.unpack (src <> " failed: " <> renderError e))
                    Right v -> do
                        -- the line gives the value the file's own `=>` line states, by value and shape
                        want' <- runWith (appStore app) (meNeeds entry <> [meExpected entry])
                        case want' of
                            Left e -> expectationFailure (T.unpack ("expected " <> meExpected entry <> " failed: " <> renderError e))
                            Right w -> matchValue v w `shouldBe` True

        it "has a guide page that walks the frames, every piece opening in the console" $ do
            r <- getHx "/guide"
            mapM_ (`has` r) ["Guide", "The rule of the room", "Run &amp; check", "Open in the console", "id=\"guide-result\"", "Parentheses make the order"]
            get "/guide" >>= has "<html"
            get "/guide/2/1" >>= has "Whole arrays at a time"
            get "/guide/9/9" `shouldRespondWith` 404
            getHx "/console" >>= has "Try the Guide"

        it "runs every guide frame and checks its reference answer" $
            forM_ lessons $ \l ->
                forM_ (leFrames l) $ \f -> do
                    let fields = [("lesson", T.pack (show (leNo l))), ("frame", T.pack (show (frNo f)))]
                    run <- postForm "/guide/check" (fields <> [("expr", frExpr f)])
                    has "data-guide-verdict" run
                    -- a wrong turn is met on purpose: its opening line may
                    -- fail, and the lesson is in the fixing
                    unless (frMayFail f) $ lacks "data-guide-verdict=\"error\"" run
                    case frAnswer f of
                        Just ans -> do
                            ok <- postForm "/guide/check" (fields <> [("expr", ans)])
                            has "data-guide-verdict=\"yes\"" ok
                        Nothing -> pure ()

        it "shows a guide frame's hint on a miss and the next link on success" $ do
            wrong <- postForm "/guide/check" [("lesson", "1"), ("frame", "2"), ("expr", "2*3+4")]
            has "data-guide-verdict=\"not-yet\"" wrong
            has "Hint" wrong
            yes <- postForm "/guide/check" [("lesson", "1"), ("frame", "2"), ("expr", "(2*3)+4")]
            has "data-guide-verdict=\"yes\"" yes
            has "Next:" yes
            has "/guide/1/3" yes

        it "ticks a frame when its check says yes, and a miss leaves it unticked" $ do
            app <- getState
            wrong <- postForm "/guide/check" [("lesson", "1"), ("frame", "2"), ("expr", "2*3+4")]
            has "data-guide-verdict=\"not-yet\"" wrong
            liftIO (loadGuideProgress (appHandle app) >>= (`shouldBe` M.empty))
            yes <- postForm "/guide/check" [("lesson", "1"), ("frame", "2"), ("expr", "(2*3)+4")]
            has "data-guide-verdict=\"yes\"" yes
            liftIO (loadGuideProgress (appHandle app) >>= (`shouldBe` M.fromList [((1, 2), True)]))
            r <- getHx "/guide"
            has "1. The rule of the room 1/3" r
            has "✓ " r

        it "offers to continue from the frame after the one that said yes" $ do
            _ <- postForm "/guide/check" [("lesson", "1"), ("frame", "2"), ("expr", "(2*3)+4")]
            r <- getHx "/guide/1/2"
            has "Continue: A word takes its whole right side" r

        it "the reset clears only the guide's progress" $ do
            app <- getState
            _ <- postForm "/guide/check" [("lesson", "1"), ("frame", "1"), ("expr", "2*3+4")]
            _ <- postForm "/learn/1/check" [("expr", "1 2 3+10")]
            postForm "/guide/reset" [] `shouldRespondWith` 303{matchHeaders = ["Location" <:> "/guide"]}
            liftIO (loadGuideProgress (appHandle app) >>= (`shouldBe` M.empty))
            -- the puzzle's own progress is not the guide's to reset
            get "/learn/2" `shouldRespondWith` 200
            fresh <- getHx "/guide"
            lacks "✓" fresh

        it "says so when every frame is checked" $ do
            forM_ lessons $ \l ->
                forM_ (leFrames l) $ \f ->
                    forM_ (maybeToList (frAnswer f)) $ \ans -> do
                        _ <- postForm "/guide/check" [("lesson", T.pack (show (leNo l))), ("frame", T.pack (show (frNo f))), ("expr", ans)]
                        pure ()
            r <- getHx "/guide"
            has "well walked" r
            lacks "Continue:" r

        it "answers a guide frame while typing, keeping nothing and quiet on half-lines" $ do
            r <- postForm "/guide/preview" [("lesson", "1"), ("frame", "2"), ("expr", "(2*3)+4")]
            has "data-guide-verdict=\"preview\"" r
            has ">10<" r
            half <- postForm "/guide/preview" [("lesson", "1"), ("frame", "2"), ("expr", "2 +* ")]
            liftIO (bodyOf half `shouldBe` "")

        it "answers an unknown puzzle with not found" $ get "/learn/999" `shouldRespondWith` 404

    describe "practice variations" $ withState sampleApp $ do
        it "links to practice variations from Learn" $ do
            r <- getHx "/learn"
            mapM_ (`has` r) ["Practice variations", "/learn/practice?concept=add-to-vector"]

        it "renders the default concept, seed, setup and target directly and through htmx" $ do
            app <- getState
            let p = practiceOf "add-to-vector" 1
            target <- liftIO (practiceTargetOf app p)
            let targetText = renderValue target
            direct <- get "/learn/practice"
            liftIO (simpleStatus direct `shouldBe` toEnum 200)
            has "<html" direct
            mapM_
                (`has` direct)
                [ "Practice"
                , PR.prcTitle p
                , "data-practice-seed=\"1\""
                , "Seed"
                , "New variation"
                , "Given"
                , "Target"
                , targetText
                , "Your answer"
                , "Check"
                , "never changes your puzzle"
                , "hx-post=\"/learn/practice/check\""
                , "hx-target=\"#practice-result\""
                ]
            mapM_ ((`has` direct) . snd) PR.practiceConcepts
            hxView <- getHx "/learn/practice"
            lacks "<html" hxView
            mapM_ (`has` hxView) [PR.prcTitle p, "data-practice-seed=\"1\"", targetText]

        it "switches concept and seed through query parameters" $ do
            app <- getState
            let keep = practiceOf "keep-above" 2
            keepTarget <- liftIO (practiceTargetOf app keep)
            keepPage <- getHx "/learn/practice?concept=keep-above&seed=2"
            mapM_
                (`has` keepPage)
                [ PR.prcTitle keep
                , "data-practice-seed=\"2\""
                , "Keep only the items of x that are greater than"
                , "x:"
                , "Target"
                , renderValue keepTarget
                ]
            let shift = practiceOf "caesar-shift" 3
            shiftPage <- getHx "/learn/practice?concept=caesar-shift&seed=3"
            mapM_
                (`has` shiftPage)
                [ PR.prcTitle shift
                , "data-practice-seed=\"3\""
                , "Shift every letter of the word"
                , "caesar: {"
                , "word:"
                , "k:"
                , "Target"
                ]

        it "accepts a correct answer, shows the target on a miss, and stays quiet on a blank answer" $ do
            app <- getState
            let p = practiceOf "keep-above" 3
                fields = [("concept", "keep-above"), ("seed", "3")]
            target <- liftIO (practiceTargetOf app p)
            solved <- postForm "/learn/practice/check" (fields <> [("expr", PR.prcAnswer p)])
            mapM_ (`has` solved) ["Solved.", "Notes are not recorded", "Try another seed", "concept=keep-above", "seed=4"]
            wrong <- postForm "/learn/practice/check" (fields <> [("expr", "0")])
            mapM_ (`has` wrong) ["Not yet", "You got", "Target", renderValue target]
            failed <- postForm "/learn/practice/check" (fields <> [("expr", "nosuch")])
            has "not defined" failed
            blank <- postForm "/learn/practice/check" (fields <> [("expr", "   ")])
            liftIO (bodyOf blank `shouldBe` "")

        it "handles an unknown concept with 404 and a missing or bad seed by falling back to 1" $ do
            get "/learn/practice?concept=no-such-concept&seed=1" `shouldRespondWith` 404
            getHx "/learn/practice?concept=no-such-concept" `shouldRespondWith` 404
            postForm "/learn/practice/check" [("concept", "no-such-concept"), ("seed", "1"), ("expr", "1")] `shouldRespondWith` 404
            fallback <- getHx "/learn/practice?concept=harmonics&seed=not-a-number"
            mapM_ (`has` fallback) ["data-practice-seed=\"1\"", "Harmonics"]
            missing <- getHx "/learn/practice?seed=4"
            mapM_ (`has` missing) ["data-practice-seed=\"4\"", "Add to every item"]

        it "leaves the console session, puzzle progress and tables untouched" $ do
            app <- getState
            _ <- postForm "/eval" [("expr", "marker: 4242")]
            historyBefore <- liftIO (sHistory <$> readMVar (appSession app))
            tablesBefore <- liftIO (storeTables (appStore app))
            liftIO (tablesBefore `shouldSatisfy` notElem ("_progress" :: T.Text))
            let p = practiceOf "running-total" 2
                fields = [("concept", "running-total"), ("seed", "2")]
            _ <- getHx "/learn/practice?concept=running-total&seed=2"
            solved <- postForm "/learn/practice/check" (fields <> [("expr", PR.prcAnswer p)])
            has "Solved." solved
            wrong <- postForm "/learn/practice/check" (fields <> [("expr", "0")])
            has "Not yet" wrong
            historyAfter <- liftIO (sHistory <$> readMVar (appSession app))
            liftIO (historyAfter `shouldBe` historyBefore)
            tablesAfter <- liftIO (storeTables (appStore app))
            liftIO (tablesAfter `shouldBe` tablesBefore)
            liftIO (tablesAfter `shouldSatisfy` notElem ("_progress" :: T.Text))
            (r, _) <- liftIO (evalLocked app "marker")
            liftIO (fmap renderValue r `shouldBe` Right "4242")
            (leak, _) <- liftIO (evalLocked app "x")
            liftIO (either errKind (const ParseErr) leak `shouldBe` NameErr)
            get "/learn/1" >>= has "Add to every item"
            learnSolved <- postForm "/learn/1/check" [("expr", "1 2 3+10")]
            has "Solved." learnSolved
            progress <- liftIO (PZ.loadProgress (appHandle app))
            liftIO (progress `shouldSatisfy` M.member 1)

    describe "one evaluation at a time" $ do
        it "runs concurrent requests one after another" $ do
            (app, _) <- webApp
            _ <- evalLocked app "n: 0"
            mapConcurrently_ (\_ -> evalLocked app "n: n+1") [1 .. 20 :: Int]
            (r, _) <- evalLocked app "n"
            fmap renderValue r `shouldBe` Right "20"

        it "stops a slow evaluation and carries on" $ do
            (app0, _) <- webApp
            let app = app0{appTimeout = 0.05}
            (slow, _) <- evalLocked app "{x+y}/til 3000000"
            either errKind (const ParseErr) slow `shouldBe` LimitErr
            (next, _) <- evalLocked app "1+1"
            fmap renderValue next `shouldBe` Right "2"

        it "stops a single slow primitive, not only a slow loop" $ do
            (app0, _) <- webApp
            let app = app0{appTimeout = 0.05}
            (slow, _) <- evalLocked app "^|til 20000000"
            either errKind (const ParseErr) slow `shouldBe` LimitErr
            (next, _) <- evalLocked app "1+1"
            fmap renderValue next `shouldBe` Right "2"
