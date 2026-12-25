module ScriptSpec (spec) where

import Array.Error
import Array.Lang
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

    describe "the conformance file" $ do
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
        it "the Boas companion checks series, partials, quadrature, ODEs and probability" $ do
            store <- sampleStore
            src <- TIO.readFile "examples/boas.txt"
            (n, failures) <- checkConformance store src
            failures `shouldBe` []
            n `shouldSatisfy` (> 20)
        it "skips notes inside a section without starting a new one" $ do
            store <- sampleStore
            (n, failures) <- checkConformance store "# One\nx: 1\n/ a note\nx => 1\n"
            (n, failures) `shouldBe` (1, [])
        it "reports a line that does not hold, and a wrong kind of error" $ do
            store <- sampleStore
            (n, failures) <- checkConformance store "# Sums\nx: 1 2\nsum x => 3\nsum x => 4\n1+\"a\" => !length\n# Fresh\nx => !name\n"
            n `shouldBe` 4
            map failLine failures `shouldBe` [4, 5]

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
