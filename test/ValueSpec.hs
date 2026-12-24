module ValueSpec (spec) where

import Array.Error
import Array.Value
import Data.Either (isLeft)
import Data.Int (Int64)
import Data.Text qualified as T
import Data.Vector.Unboxed qualified as U
import Hedgehog
import Hedgehog.Gen qualified as Gen
import Hedgehog.Range qualified as Range
import Test.Hspec
import Test.Hspec.Hedgehog (hedgehog)

vec :: [Int64] -> Value
vec = VVec . CInt . U.fromList

tbl :: [(String, [Int64])] -> Value
tbl cs = either (error . show) VTable (mkTable [(T.pack n, CInt (U.fromList xs)) | (n, xs) <- cs])

genAtom :: Gen Value
genAtom =
    Gen.choice
        [ VInt <$> Gen.int64 (Range.linear (-1000) 1000)
        , VFloat <$> Gen.double (Range.linearFrac (-1000) 1000)
        , VBool <$> Gen.bool
        , VText <$> Gen.text (Range.linear 0 5) Gen.alpha
        , pure (VInt nullInt)
        , pure (VFloat nullFloat)
        ]

genValue :: Gen Value
genValue =
    Gen.recursive
        Gen.choice
        [genAtom, vec <$> Gen.list (Range.linear 0 8) (Gen.int64 (Range.linear (-50) 50))]
        [mkList <$> Gen.list (Range.linear 0 4) genValue]

spec :: Spec
spec = do
    describe "matchValue" $ do
        it "an integer matches a float of the same value" $
            matchValue (VInt 3) (VFloat 3.0) `shouldBe` True
        it "floats match within a relative 1e-9" $ do
            matchValue (VFloat 1.0) (VFloat (1.0 + 1e-12)) `shouldBe` True
            matchValue (VFloat 1.0) (VFloat 1.001) `shouldBe` False
        it "order matters in a vector" $
            matchValue (vec [1, 2, 3]) (vec [3, 2, 1]) `shouldBe` False
        it "an int vector matches a float vector of the same values" $
            matchValue (VVec (CInt (U.fromList [1, 2]))) (VVec (CFloat (U.fromList [1, 2]))) `shouldBe` True
        it "nulls match nulls" $ do
            matchValue (VInt nullInt) (VInt nullInt) `shouldBe` True
            matchValue (VFloat nullFloat) (VFloat nullFloat) `shouldBe` True
        it "column order matters in a table" $
            matchValue (tbl [("a", [1]), ("b", [2])]) (tbl [("b", [2]), ("a", [1])]) `shouldBe` False
        it "an atom does not match a one-element vector" $
            matchValue (VInt 1) (vec [1]) `shouldBe` False
        it "is reflexive" $ hedgehog $ do
            v <- forAll genValue
            assert (matchValue v v)
        it "is symmetric" $ hedgehog $ do
            a <- forAll genValue
            b <- forAll genValue
            matchValue a b === matchValue b a
    describe "mkTable" $
        it "refuses ragged columns with a length error" $ do
            let r = mkTable [("a", CInt (U.fromList [1, 2])), ("b", CInt (U.fromList [1]))]
            r `shouldSatisfy` isLeft
            either errKind (const ParseErr) r `shouldBe` LengthErr
    describe "indexing" $
        it "out of range gives a null" $
            isNullAtom (colIndex (CInt (U.fromList [7, 8, 9])) 5) `shouldBe` True
    describe "renderValue" $ do
        it "writes a date" $ renderValue (VDate 20458) `shouldBe` "2026.01.05"
        it "writes a time" $ renderValue (VTime 34200000) `shouldBe` "09:30:00.000"
        it "writes vectors and nulls" $ do
            renderValue (vec [1, 2, 3]) `shouldBe` "1 2 3"
            renderValue (VInt nullInt) `shouldBe` "0N"
            renderValue (VFloat 3.5) `shouldBe` "3.5"
            renderValue (VFloat 0.015625) `shouldBe` "0.015625"
            renderValue (VFloat 467.43712012) `shouldBe` "467.4371"
            renderValue (VFloat (1 / 3)) `shouldBe` "0.3333333"
            renderValue (VFloat 2) `shouldBe` "2.0"
            renderValue (VVec (CBool (U.fromList [True, False, True]))) `shouldBe` "101b"
