module PracticeSpec (spec) where

import Array.Error (ErrKind (..), errKind, renderError)
import Array.Practice
import Array.Puzzles (CheckResult (..))
import Array.Store.Api (StoreApi, storeTables)
import Array.Store.DuckDB (duckStore)
import Array.Value (Value, matchValue, renderValue)
import Control.Monad (forM_)
import Data.List (nub)
import Data.Maybe (fromMaybe, isJust)
import Data.Text qualified as T
import SampleSpec (withSample)
import Test.Hspec

practiceAt :: T.Text -> Int -> Practice
practiceAt slug seed = fromMaybe (error ("no practice for " <> T.unpack slug)) (findPractice slug seed)

targetVia :: StoreApi -> Practice -> IO Value
targetVia store p =
    practiceTarget store p >>= \case
        Right v -> pure v
        Left e -> expectationFailure (T.unpack (prcConcept p <> ": " <> renderError e)) >> error "unreachable"

spec :: Spec
spec = do
    it "has unique concepts and every reference answer matches its target at seeds 1 to 5" $ withSample $ \h -> do
        let slugs = map fst practiceConcepts
            titles = map snd practiceConcepts
        length practiceConcepts `shouldSatisfy` (>= 5)
        slugs `shouldBe` nub slugs
        titles `shouldBe` nub titles
        forM_ practiceConcepts $ \(slug, _) ->
            forM_ [1 .. 5] $ \seed -> case findPractice slug seed of
                Nothing -> expectationFailure ("missing practice " <> T.unpack slug <> " seed " <> show seed)
                Just p -> do
                    prcSeed p `shouldBe` seed
                    prcConcept p `shouldBe` slug
                    prcPrompt p `shouldSatisfy` (not . T.null)
                    prcAnswer p `shouldSatisfy` (not . T.null)
                    checkPractice (duckStore h) p (prcAnswer p) >>= \case
                        Solved _ -> pure ()
                        Wrong mine target ->
                            expectationFailure . T.unpack $
                                slug
                                    <> " seed "
                                    <> T.pack (show seed)
                                    <> " answered "
                                    <> prcAnswer p
                                    <> ": got "
                                    <> renderValue mine
                                    <> ", wanted "
                                    <> renderValue target
                        Failed e ->
                            expectationFailure . T.unpack $
                                slug <> " seed " <> T.pack (show seed) <> ": " <> renderError e

    it "is deterministic for any seed and changes with the seed" $ withSample $ \h -> do
        let store = duckStore h
        forM_ practiceConcepts $ \(slug, _) -> do
            practiceAt slug 7 `shouldBe` practiceAt slug 7
            forM_ [0, -1, minBound, maxBound] $ \seed -> do
                let p = practiceAt slug seed
                prcSeed p `shouldBe` seed
                checkPractice store p (prcAnswer p) >>= \case
                    Solved _ -> pure ()
                    Wrong _ _ -> expectationFailure (T.unpack slug <> " did not match itself at seed " <> show seed)
                    Failed e -> expectationFailure (T.unpack (slug <> ": " <> renderError e))
            let ps = map (practiceAt slug) [1 .. 5]
            ts <- mapM (targetVia store) ps
            let changed a b = prcPrompt a /= prcPrompt b || prcAnswer a /= prcAnswer b
            and (zipWith (\(a, ta) (b, tb) -> changed a b || not (matchValue ta tb)) (zip ps ts) (zip (drop 1 ps) (drop 1 ts)))
                `shouldBe` True

    it "returns Nothing for an unknown concept" $ do
        findPractice "no-such-concept" 1 `shouldBe` Nothing
        findPractice "" 1 `shouldBe` Nothing
        forM_ practiceConcepts $ \(slug, _) -> findPractice slug 1 `shouldSatisfy` isJust
        nextPracticeSeed 4 `shouldBe` 5
        nextPracticeSeed maxBound `shouldBe` minBound

    it "accepts an equivalent expression and rejects wrong or broken ones" $ withSample $ \h -> do
        let store = duckStore h
            p = practiceAt "add-to-vector" 1
        checkPractice store p (prcAnswer p <> "+0") >>= \case
            Solved _ -> pure ()
            Wrong _ _ -> expectationFailure "an equivalent expression should pass"
            Failed e -> expectationFailure (T.unpack ("equivalent failed: " <> renderError e))
        checkPractice store p "0" >>= \case
            Wrong _ _ -> pure ()
            Solved _ -> expectationFailure "0 should be wrong for an add-to-vector practice"
            Failed e -> expectationFailure (T.unpack ("0 failed: " <> renderError e))
        checkPractice store p "1 2 +" >>= \case
            Failed e -> errKind e `shouldBe` ParseErr
            _ -> expectationFailure "a broken expression should fail"

    it "never creates or changes _progress or the store's tables" $ withSample $ \h -> do
        let store = duckStore h
        tablesBefore <- storeTables store
        tablesBefore `shouldSatisfy` notElem ("_progress" :: T.Text)
        forM_ practiceConcepts $ \(slug, _) -> do
            let p = practiceAt slug 3
            _ <- practiceTarget store p
            _ <- checkPractice store p (prcAnswer p)
            _ <- checkPractice store p "0"
            _ <- checkPractice store p "1 2 +"
            pure ()
        tablesAfter <- storeTables store
        tablesAfter `shouldBe` tablesBefore
        tablesAfter `shouldSatisfy` notElem ("_progress" :: T.Text)
