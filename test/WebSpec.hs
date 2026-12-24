module WebSpec (spec, withWebApp, postForm, bodyOf, getHx) where

import Array.Error
import Array.Sample
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Control.Concurrent.Async (mapConcurrently_)
import Control.Exception (AsyncException (..), evaluate, throwIO)
import Control.Monad (forM_)
import Data.ByteString (ByteString)
import Data.ByteString.Lazy qualified as BL
import Data.Char (isDigit)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Text.IO qualified as TIO
import Helpers (runWith, sampleTable)
import Network.HTTP.Types (methodGet, methodPost)
import Network.Wai (Application)
import Test.Hspec
import Test.Hspec.Wai
import Web.Guide (Frame (..), Lesson (..), lessons)
import Web.Pages (MapEntry (..), booksSnippets, chapterMap, examples, quickStartProgram, quickStartSnippets)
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

{- | The companion files the chapter map walks. Every one of them is a check
file run by ScriptSpec too.
-}
companionFiles :: [Text]
companionFiles =
    [ "learner.txt"
    , "linear.txt"
    , "softmax.txt"
    , "softmax-wide.txt"
    , "mlp.txt"
    , "iris.txt"
    , "exact.txt"
    , "gann.txt"
    , "boas.txt"
    ]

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

spec :: Spec
spec = do
    withWebApp $ do
        it "sends the root to the console" $
            get "/" `shouldRespondWith` 302{matchHeaders = ["Location" <:> "/console"]}

        it "serves a whole page on a direct visit, with every CDN asset pinned" $ do
            r <- get "/console"
            liftIO (simpleStatus r `shouldBe` toEnum 200)
            has "<html" r
            mapM_ (`has` r) ["litewind-2.0.1.css", "htmx.org@2.0.4", "alpinejs@3.14.9", "echarts@6.1.0"]
            liftIO (T.count "integrity=\"sha384-" (bodyOf r) `shouldBe` 4)

        it "serves only the view when htmx asks" $ getHx "/console" >>= lacks "<html"

        it "sets the security headers" $
            get "/console" `shouldRespondWith` 200{matchHeaders = ["X-Frame-Options" <:> "DENY", "X-Content-Type-Options" <:> "nosniff", "Cache-Control" <:> "no-store"]}

        it "serves its own assets" $ do
            get "/assets/app.js" `shouldRespondWith` 200
            get "/assets/app.css" `shouldRespondWith` 200
            get "/assets/theme.css" `shouldRespondWith` 200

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
            mapM_ (`has` r) ["id=\"examples\"", "Simulated auctions", "rand[7;500]"]
            let (_, afterResult) = T.breakOn "id=\"result\"" (bodyOf r)
                resultPanel = T.take 400 afterResult
            liftIO (resultPanel `shouldSatisfy` (not . T.isInfixOf "data-expr"))
            has "Ciphers" r
            has "Harmony" r
            -- the examples sit in the side column, ahead of the history, so a long result cannot push them away
            let (beforeHistory, _) = T.breakOn "id=\"history\"" (bodyOf r)
            liftIO (beforeHistory `shouldSatisfy` T.isInfixOf "id=\"examples\"")
            liftIO (afterResult `shouldSatisfy` T.isInfixOf "id=\"examples\"")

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

        it "stays quiet while a line is half typed" $
            evalPreview' "2 +* " >>= (\r -> liftIO (bodyOf r `shouldBe` ""))

        it "offers the numbers of the line for scrubbing" $
            eval' "0.5+0.5" >>= has "data-nth=\"1\""

        it "offers to play the steps" $ eval' "2*3+4" >>= has "play-steps"

        it "draws a turtle's path" $ eval' "turtle 4#90" >>= has "\"kind\":\"turtle\""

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
            mapM_ (`has` r) ["trades", "1,000,000 rows", "price", "float", "auctions", "titles", "Query it"]
            lacks "_progress" r

        it "shows the chapters and which puzzles are open" $ do
            r <- getHx "/learn"
            mapM_ (`has` r) ["Arrays", "A trading day", "An ad exchange day", "The movie database", "Open", "Locked"]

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
                    lacks "data-guide-verdict=\"error\"" run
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

        it "answers a guide frame while typing, keeping nothing and quiet on half-lines" $ do
            r <- postForm "/guide/preview" [("lesson", "1"), ("frame", "2"), ("expr", "(2*3)+4")]
            has "data-guide-verdict=\"preview\"" r
            has ">10<" r
            half <- postForm "/guide/preview" [("lesson", "1"), ("frame", "2"), ("expr", "2 +* ")]
            liftIO (bodyOf half `shouldBe` "")

        it "answers an unknown puzzle with not found" $ get "/learn/999" `shouldRespondWith` 404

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
