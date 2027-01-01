module ScriptSpec (spec) where

import Array.Error
import Array.Lang
import Array.Sample (ensureSampleData, ensureSequencesData)
import Array.Script
import Array.Store.Api (StoreApi (..))
import Array.Store.DuckDB (closeStore, duckStore, openStore)
import Array.Value
import Control.Exception (displayException, finally, try)
import Data.Maybe (fromMaybe)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Data.Vector.Unboxed qualified as U
import Helpers
import System.Directory (doesFileExist)
import System.Environment (lookupEnv)
import Test.Hspec
import Web.Companion qualified as C
import Web.LessonFile (LessonFailure (..), LessonSummary (..), RawFrame (..), RawLesson (..), checkLessons, parseLessons, renderLessonFailure)

withFashionStore :: (StoreApi -> Expectation) -> Expectation
withFashionStore use = do
    path <- fromMaybe "data/goodward.duckdb" <$> lookupEnv "GOODWARD_DATA"
    exists <- doesFileExist path
    if not exists
        then pendingWith "Fashion-MNIST data not present; run just fetch-fashion"
        else
            try (openStore path) >>= \case
                Left e@SqlError{} ->
                    pendingWith
                        ( "the store could not be opened, so the real-pixel checks yield"
                            <> " — a running console holds the file: "
                            <> displayException e
                        )
                Right h -> do
                    let store = duckStore h
                    tables <- storeTables store
                    if "fashion" `notElem` tables
                        then closeStore h >> pendingWith "fashion table not imported; run just fetch-fashion"
                        else use store `finally` closeStore h

spec :: Spec
spec = do
    describe "statements" $ do
        it "takes one statement a line, skipping blanks and comments" $
            statements "x: 1 2 3\n\n/ a comment\nsum x\n" `shouldBe` [(1, "x: 1 2 3"), (4, "sum x")]
        it "joins an indented line on to the statement above it" $
            statements "select sum size\n  by sym\n  from t\ncount t" `shouldBe` [(1, "select sum size by sym from t"), (4, "count t")]
        it "continues a statement with an unclosed delimiter over unindented lines" $
            statements "(\n (1 2 3);\n (4 5 6)\n)+10\nx: 1"
                `shouldBe` [(1, "( (1 2 3); (4 5 6)\n)+10"), (5, "x: 1")]
        it "handles nested parentheses, brackets and braces across lines" $
            statements "f: {\n[a;b]\na+(\nb\n)\n}\nf[1;2]"
                `shouldBe` [(1, "f: {\n[a;b]\na+(\nb\n)\n}"), (7, "f[1;2]")]
        it "ignores delimiters and escaped quotes inside strings" $
            statements "x: \"([{\"\ny: \"a\\\"(\"\nz: 1"
                `shouldBe` [(1, "x: \"([{\""), (2, "y: \"a\\\"(\""), (3, "z: 1")]
        it "skips blank and comment lines inside an open delimiter" $
            statements "(\n\n/ a note\n1+2\n)\nx: 3"
                `shouldBe` [(1, "(\n1+2\n)"), (6, "x: 3")]

    describe "runScript" $ do
        it "prints what each statement gives, except a definition" $ do
            store <- sampleStore
            r <- runScript store baseEnv "x: 1 2 3\nsum x\ncount t\n"
            fmap fst r `shouldBe` Right ["6", "5"]
        it "prints the last of several statements on a line, unless it is a definition" $ do
            store <- sampleStore
            r <- runScript store baseEnv "a: 1; a+1\nb: 2; c: 3\n"
            fmap fst r `shouldBe` Right ["2"]
        it "keeps the session for whatever runs next" $ do
            store <- sampleStore
            Right (_, env) <- runScript store baseEnv "x: 41"
            r <- runScript store env "x+1"
            fmap fst r `shouldBe` Right ["42"]
        it "stops at the first failure and says which line" $ do
            store <- sampleStore
            r <- runScript store baseEnv "x: 1\n\nx+nosuch\nx+1"
            case r of
                Left (line, e) -> (line, errKind e) `shouldBe` (3, NameErr)
                Right _ -> expectationFailure "should have failed"
        it "runs a multiline expression closed by an unindented line" $ do
            store <- sampleStore
            r <- runScript store baseEnv "(\n (1 2 3);\n (4 5 6)\n)+10\n"
            fmap fst r `shouldBe` Right ["(11 12 13;14 15 16)"]
        it "runs a multiline definition with nested delimiters" $ do
            store <- sampleStore
            r <- runScript store baseEnv "f: {\n[a;b]\na+(\nb*2\n)\n}\nf[1;3]\n"
            fmap fst r `shouldBe` Right ["7"]
        it "ignores brackets and escaped quotes inside strings" $ do
            store <- sampleStore
            r <- runScript store baseEnv "x: \"a\\\"([{\"\nx\n"
            fmap fst r `shouldBe` Right ["a\"([{"]
        it "keeps the line number after a multiline statement" $ do
            store <- sampleStore
            r <- runScript store baseEnv "(\n1+\n2\n)\nmissing\n"
            case r of
                Left (line, e) -> (line, errKind e) `shouldBe` (5, NameErr)
                Right _ -> expectationFailure "should have failed"

    describe "the conformance file" $ do
        it "does not split => inside a quoted string" $ do
            store <- sampleStore
            let src = T.unlines ["\"a => b\" => \"a => b\"", "x: \"c => d\"", "x => \"c => d\""]
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 2
        it "holds on every line" $ do
            store <- sampleStore
            src <- TIO.readFile "spec/conformance.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 120)
        it "the Project Euler catalogue gives every published answer" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/euler.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 17
        it "the learning companion reaches what it says at every step" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/learner.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 23
        it "the RankBoost comparison comes out as its notes say" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/rankboost.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 10
        it "the linear-regression companion works d2l's second chapter" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/linear.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 4)
        it "the softmax companion works d2l's third chapter" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/softmax.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 5)
        it "the wide softmax works d2l's third chapter at the width of Fashion-MNIST" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/softmax-wide.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 5)
        it "the iris capstone trains to the book's accuracy" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/iris.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 5)
        it "the chapter-4 MLP trains with dropout, momentum and weight decay" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/mlp.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 13
        it "the real-pixel softmax trains on Fashion-MNIST" $ withFashionStore $ \store -> do
            src <- TIO.readFile "examples/softmax-fashion.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 12
        it "the real-pixel MLP trains on Fashion-MNIST with dropout and momentum" $ withFashionStore $ \store -> do
            src <- TIO.readFile "examples/mlp-fashion.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 10
        it "the Fashion-MNIST companion reader section runs a sample check with the data present" $ withFashionStore $ \store -> do
            let found =
                    [ c
                    | cf <- C.companionDocs
                    , C.cfSlug cf == "softmax-fashion"
                    , sec <- C.cfSections cf
                    , C.csNo sec == 1
                    , C.CCheck c <- C.csItems sec
                    ]
            case found of
                (c : _) -> do
                    got <- runWith store (C.ccSetup c <> [C.ccCode c])
                    want <- runWith store (C.ccSetup c <> [C.ccWant c])
                    case (got, want) of
                        (Right g, Right w) -> matchValue g w `shouldBe` True
                        (Left e, _) -> expectationFailure (T.unpack ("sample check failed: " <> renderError e))
                        (_, Left e) -> expectationFailure (T.unpack ("sample want failed: " <> renderError e))
                [] -> expectationFailure "softmax-fashion section 1 had no check cell"
        it "the exact slope agrees with the nudge and passes it where it can" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/exact.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 10)
        it "the Gann companion checks the square of nine, cycles and the honest backtest" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/gann.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 20)
        it "the Boas companion checks complex numbers, series, partials, quadrature, ODEs and probability" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/boas.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 39
        it "the Fourier companion checks tones, inverse, Parseval, beating and the square wave by pairs" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/fourier.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 34
        it "the Kayser companion checks the overtone series, Lambdoma, proportions, scales and beats" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/kayser.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 43
        it "the heritage companion checks APL/BQN ideas and names the remaining gaps" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/heritage.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 36
        it "the combinator companion checks both valences, choose, the prelude and the limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/combinators.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 48
        it "the undo/under companion checks the inverse table, computational Under and the limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/undo-under.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 36
        it "the structural-under companion checks extended inverses, selection, placement and the limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/structural-under.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 45
        it "the cells companion checks vectors, lists, tables, errors and the limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/cells.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 18
        it "the rank-depth companion checks levels, ragged branches, dictionaries, errors and the limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/rank-depth.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 24
        it "the valences companion checks two-body lambdas, statements and the arity limits" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/valences.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldBe` 14
        it "skips notes inside a section without starting a new one" $ do
            store <- sampleStore
            (n, failures) <- checkConformance store "# One\nx: 1\n/ a note\nx => 1\n"
            (n, failures) `shouldBe` (1, [])
        it "reports a line that does not hold, and a wrong kind of error" $ do
            store <- sampleStore
            (n, failures) <- checkConformance store "# Sums\nx: 1 2\nsum x => 3\nsum x => 4\n1+\"a\" => !length\n# Fresh\nx => !name\n"
            n `shouldBe` 4
            map failLine failures `shouldBe` [4, 5]
        it "allows a check and its arrow to wrap across lines" $ do
            store <- sampleStore
            let src =
                    T.unlines
                        [ "# Wrapped"
                        , "sum"
                        , "  1 2 3"
                        , "  => 1 + 2 + 3"
                        , "(sum"
                        , "1 2 3) => (1 +"
                        , "2 + 3)"
                        ]
            (n, failures) <- checkConformance store src
            n `shouldBe` 2
            failures `shouldBe` []
        it "reports and times a wrapped check at its first physical line" $ do
            store <- sampleStore
            let src =
                    T.unlines
                        [ "# Wrapped"
                        , "(sum"
                        , "1 2 3)"
                        , "  => 7"
                        , "1+1 => 2"
                        ]
            (n, failures, spent) <- checkConformanceTimed store src
            n `shouldBe` 2
            map failLine failures `shouldBe` [2]
            map failText failures `shouldBe` ["(sum 1 2 3) => 7"]
            map (\(line, _, _) -> line) spent `shouldBe` [2, 5]

    describe "the companion reader" $ do
        it "parses wrapped code and check cells" $ do
            let src =
                    T.unlines
                        [ "# Wrapped companion"
                        , ""
                        , "x: 1"
                        , "  2 3"
                        , "sum x"
                        , "  => 6"
                        , "(sum"
                        , "x) => (1 +"
                        , "2 + 3)"
                        ]
                cf = C.parseCompanionFile "wrapped" src
            case C.cfSections cf of
                [sec] -> do
                    let sectionItems = C.csItems sec
                        codes = [code | C.CCode code <- sectionItems]
                        cells = [cell | C.CCheck cell <- sectionItems]
                    codes `shouldBe` ["x: 1 2 3"]
                    map (\c -> (C.ccCode c, C.ccWant c)) cells
                        `shouldBe` [("sum x", "6"), ("(sum x)", "(1 + 2 + 3)")]
                    map C.ccSetup cells
                        `shouldBe` [["x: 1 2 3"], ["x: 1 2 3"]]
                _ -> expectationFailure "one companion section was expected"

    describe "the lesson checker" $ do
        let check src = do
                store <- sampleStore
                checkLessons store "test-lesson.txt" src
            lessonLine header body =
                T.unlines
                    [ "# 1: A lesson"
                    , "blurb: Made for the test."
                    , header
                    , body
                    ]
        it "passes a good lesson and counts its lessons and frames" $ do
            s <-
                check $
                    T.unlines
                        [ "# 9: A test lesson"
                        , "blurb: Made for the test."
                        , "## 1: A frame"
                        , "given: x: 1 2 3"
                        , "open: x"
                        , "task: Make 1 2 3."
                        , "want: 1 2 3"
                        , "answer: x"
                        , "## 2: Another"
                        , "open: 1+1"
                        , "want: 2"
                        ]
            lsLessons s `shouldBe` 1
            lsFrames s `shouldBe` 2
            lsFailures s `shouldBe` []
        it "parses and checks wrapped open, want and answer fields" $ do
            let src =
                    T.unlines
                        [ "# 8: Wrapped fields"
                        , "blurb: Made for the test."
                        , "## 1: A wrapped frame"
                        , "given: x: 1 2 3"
                        , "open: sum"
                        , "  x"
                        , "want: (1 +"
                        , "2 + 3)"
                        , "answer: (sum"
                        , "x)"
                        ]
            case parseLessons src of
                Left (n, why) -> expectationFailure ("line " <> show n <> ": " <> T.unpack why)
                Right [l] -> case rlFrames l of
                    [f] -> do
                        rfOpen f `shouldBe` "sum x"
                        rfWant f `shouldBe` Just "(1 + 2 + 3)"
                        rfAnswer f `shouldBe` Just "(sum x)"
                    _ -> expectationFailure "one frame was expected"
                Right _ -> expectationFailure "one lesson was expected"
            s <- check src
            lsLessons s `shouldBe` 1
            lsFrames s `shouldBe` 1
            lsFailures s `shouldBe` []
        it "checks a shipped guide lesson file" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/guide/derivatives.txt"
            s <- checkLessons store "examples/guide/derivatives.txt" src
            lsLessons s `shouldBe` 1
            lsFrames s `shouldBe` 7
            lsFailures s `shouldBe` []
            lossSrc <- TIO.readFile "examples/guide/the-loss.txt"
            loss <- checkLessons store "examples/guide/the-loss.txt" lossSrc
            lsLessons loss `shouldBe` 1
            lsFrames loss `shouldBe` 6
            lsFailures loss `shouldBe` []
            chartSrc <- TIO.readFile "examples/guide/reading-a-chart.txt"
            chart <- checkLessons store "examples/guide/reading-a-chart.txt" chartSrc
            lsLessons chart `shouldBe` 1
            lsFrames chart `shouldBe` 7
            lsFailures chart `shouldBe` []
        it "checks a shipped lesson that loads a CSV fixture" $ do
            h <- openStore ":memory:"
            src <- TIO.readFile "examples/guide/your-own-data.txt"
            s <-
                checkLessons (duckStore h) "examples/guide/your-own-data.txt" src
                    `finally` closeStore h
            lsLessons s `shouldBe` 1
            lsFrames s `shouldBe` 6
            lsFailures s `shouldBe` []
        it "checks shipped lessons that query the sample tables" $ do
            h <- openStore ":memory:"
            src <- TIO.readFile "examples/guide/series-sequel.txt"
            groupsSrc <- TIO.readFile "examples/guide/groups-and-joins.txt"
            (s, groups) <-
                ( do
                    ensureSampleData h
                    s <- checkLessons (duckStore h) "examples/guide/series-sequel.txt" src
                    groups <- checkLessons (duckStore h) "examples/guide/groups-and-joins.txt" groupsSrc
                    pure (s, groups)
                )
                    `finally` closeStore h
            lsLessons s `shouldBe` 1
            lsFrames s `shouldBe` 9
            lsFailures s `shouldBe` []
            lsLessons groups `shouldBe` 1
            lsFrames groups `shouldBe` 6
            lsFailures groups `shouldBe` []
        it "still seeds the sequences table alone for the lightweight checker" $ do
            h <- openStore ":memory:"
            src <- TIO.readFile "examples/guide/series-sequel.txt"
            s <-
                ( do
                    ensureSequencesData h
                    checkLessons (duckStore h) "examples/guide/series-sequel.txt" src
                )
                    `finally` closeStore h
            lsFailures s `shouldBe` []
        it "fails a malformed file naming the file, line and reason" $ do
            s <- check "hello there\n"
            case lsFailures s of
                (f : _) -> do
                    lfFile f `shouldBe` "test-lesson.txt"
                    lfLine f `shouldBe` Just 1
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "test-lesson.txt:1: unknown marker"
                [] -> expectationFailure "one failure was expected"
        it "fails a frame without an open line, naming its frame line and reason" $ do
            s <-
                check $
                    T.unlines
                        [ "# 1: A lesson"
                        , "blurb: Made for the test."
                        , "## 1: A frame"
                        , "want: 1"
                        ]
            case lsFailures s of
                (f : _) -> do
                    lfLine f `shouldBe` Just 3
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "test-lesson.txt:3:"
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "has no open:"
                [] -> expectationFailure "one failure was expected"
        it "catches a want the opening line does not give" $ do
            s <-
                check $
                    lessonLine "## 1: A frame" "open: 1+1\nwant: 3"
            case lsFailures s of
                (f : _) -> do
                    lfLesson f `shouldBe` Just 1
                    lfFrame f `shouldBe` Just 1
                    let msg = renderLessonFailure f
                    msg `shouldSatisfy` T.isInfixOf "lesson 1 frame 1 (A frame)"
                    msg `shouldSatisfy` T.isInfixOf "gave 2"
                    msg `shouldSatisfy` T.isInfixOf "wanted 3"
                [] -> expectationFailure "one failure was expected"
        it "checks the answer, not the opening line, when a frame has one" $ do
            s <-
                check $
                    lessonLine "## 1: A frame" "open: 1+1\nwant: 3\nanswer: 1+2"
            lsFailures s `shouldBe` []
        it "catches a wrong reference answer" $ do
            s <-
                check $
                    lessonLine "## 1: A frame" "open: 1+1\nwant: 3\nanswer: 1+1"
            case lsFailures s of
                (f : _) -> do
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "answer `1+1` gave 2, wanted 3"
                [] -> expectationFailure "one failure was expected"
        it "forgives an opening error when mayfail is 1b" $ do
            s <-
                check $
                    lessonLine
                        "## 1: A frame"
                        "given: x: 1.0\nopen: exp -x\nwant: exp neg 1.0\nanswer: exp neg x\nmayfail: 1b"
            lsFailures s `shouldBe` []
        it "reports an opening error when mayfail is not set" $ do
            s <-
                check $
                    lessonLine
                        "## 1: A frame"
                        "given: x: 1.0\nopen: exp -x\nwant: exp neg 1.0\nanswer: exp neg x"
            case lsFailures s of
                (f : _) -> do
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "open `exp -x` failed"
                [] -> expectationFailure "one failure was expected"
        it "checks the opening line against want when there is no answer" $ do
            good <- check $ lessonLine "## 1: A frame" "open: 1+1\nwant: 2"
            lsFailures good `shouldBe` []
            bad <- check $ lessonLine "## 1: A frame" "open: 1+1\nwant: 3"
            case lsFailures bad of
                (f : _) ->
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "gave 2, wanted 3"
                [] -> expectationFailure "one failure was expected"
        it "reports an answer with no want, since it cannot be checked" $ do
            s <- check $ lessonLine "## 1: A frame" "open: 1+1\nanswer: 1+1"
            case lsFailures s of
                (f : _) ->
                    renderLessonFailure f `shouldSatisfy` T.isInfixOf "answer: is set but want: is not"
                [] -> expectationFailure "one failure was expected"
        it "carries given definitions into open, want and answer" $ do
            s <-
                check $
                    lessonLine
                        "## 1: A frame"
                        "given: f: {x*x}\ngiven: y: 3\nopen: f y\nwant: 9\nanswer: f y"
            lsFailures s `shouldBe` []
        it "reports every failing frame, not just the first" $ do
            s <-
                check $
                    T.unlines
                        [ "# 1: A lesson"
                        , "blurb: Made for the test."
                        , "## 1: First"
                        , "open: 1"
                        , "want: 2"
                        , "## 2: Second"
                        , "open: 1"
                        , "want: 3"
                        ]
            length (lsFailures s) `shouldBe` 2

    describe "displayValue" $ do
        it "shows the first rows of a long table and says how many there are" $ do
            let t = VTable (Table [("n", CInt (U.enumFromN 0 1000))])
                shown = displayValue 5 t
            length (T.lines shown) `shouldBe` 8
            shown `shouldSatisfy` T.isInfixOf "1,000 rows"
        it "shows the first items of a long vector" $
            displayValue 3 (VVec (CInt (U.enumFromN 0 10))) `shouldBe` "0 1 2 … 10 items"
        it "leaves a short value as it is" $
            displayValue 5 (VVec (CInt (U.fromList [1, 2]))) `shouldBe` "1 2"
