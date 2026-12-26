module PuzzlesSpec (spec) where

import Array.Error
import Array.Lang (baseEnv, farDeadline, runText)
import Array.Puzzles
import Array.Store.Api (storeTables)
import Array.Store.DuckDB
import Control.Monad (forM_)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Text qualified as T
import SampleSpec (withSample)
import Test.Hspec

puzzle :: Int -> Puzzle
puzzle i = fromMaybe (error "no such puzzle") (findPuzzle i)

spec :: Spec
spec = do
    it "every reference answer evaluates and matches its own target" $ withSample $ \h ->
        forM_ puzzles $ \p ->
            checkAnswer (duckStore h) p (pzAnswer p) >>= \case
                Solved _ -> pure ()
                Wrong _ _ -> expectationFailure (T.unpack ("puzzle " <> T.pack (show (pzId p)) <> " does not match itself"))
                Failed e -> expectationFailure (T.unpack ("puzzle " <> T.pack (show (pzId p)) <> ": " <> pzAnswer p <> " failed: " <> renderError e))

    it "has seven chapters, numbered in order with no gaps" $ do
        map pzId puzzles `shouldBe` [1 .. length puzzles]
        length puzzles `shouldBe` 51
        [length (filter ((== c) . pzChapter) puzzles) | c <- chapters] `shouldBe` [10, 8, 8, 6, 6, 7, 6]

    it "gives every puzzle two different hints and every chapter a recap" $ do
        forM_ puzzles $ \p -> do
            pzHint2 p `shouldSatisfy` (not . T.null)
            pzHint2 p `shouldNotBe` pzHint p
        forM_ chapters $ \c -> do
            chapterWords c `shouldSatisfy` (not . null)
            chapterVariation c `shouldSatisfy` (not . T.null)

    it "runs every chapter's ungraded variation line" $ withSample $ \h ->
        forM_ chapters $ \c ->
            runText (duckStore h) farDeadline baseEnv (chapterVariation c) >>= \case
                Right _ -> pure ()
                Left e -> expectationFailure (T.unpack ("chapter " <> T.pack (show c) <> ": " <> chapterVariation c <> " failed: " <> renderError e))

    it "accepts a different expression with the same value, and rejects a different value" $ withSample $ \h -> do
        let store = duckStore h
        checkAnswer store (puzzle 4) "sum 1+til 100" >>= \case Solved _ -> pure (); _ -> expectationFailure "sum should solve the fold puzzle"
        checkAnswer store (puzzle 4) "+/til 100" >>= \case Wrong _ _ -> pure (); _ -> expectationFailure "4950 should be wrong"
        checkAnswer store (puzzle 1) "1 2 3 +" >>= \case Failed e -> errKind e `shouldBe` ParseErr; _ -> expectationFailure "should fail to parse"
        checkAnswer store (puzzle 19) "select rate: (sum won)%count won by exchange from auctions" >>= \case Solved _ -> pure (); _ -> expectationFailure "an equivalent win rate should pass"

    it "keeps a puzzle's setup out of the way of the next" $ withSample $ \h ->
        checkAnswer (duckStore h) (puzzle 1) "x" >>= \case Failed e -> errKind e `shouldBe` NameErr; _ -> expectationFailure "x should not be defined in puzzle 1"

    it "remembers tries and solutions" $ withSample $ \h -> do
        loadProgress h >>= (`shouldBe` M.empty)
        recordTry h 3 False
        recordTry h 3 False
        recordTry h 3 False
        loadProgress h >>= (`shouldBe` M.fromList [(3, Progress 3 False)])
        recordTry h 3 True
        recordTry h 3 False
        loadProgress h >>= (`shouldBe` M.fromList [(3, Progress 5 True)])

    it "resets only the puzzle progress" $ withSample $ \h -> do
        recordTry h 1 True
        resetProgress h
        loadProgress h >>= (`shouldBe` M.empty)
        tables <- storeTables (duckStore h)
        tables `shouldSatisfy` elem "trades"
        tables `shouldSatisfy` elem "sequences"

    it "opens a puzzle when the one before it in its chapter is solved" $ do
        isOpen M.empty (puzzle 1) `shouldBe` True
        isOpen M.empty (puzzle 2) `shouldBe` False
        isOpen (M.fromList [(1, Progress 1 True)]) (puzzle 2) `shouldBe` True
        isOpen M.empty (puzzle 11) `shouldBe` True
        isOpen M.empty (puzzle 19) `shouldBe` True
        isOpen (M.fromList [(1, Progress 4 False)]) (puzzle 2) `shouldBe` False
