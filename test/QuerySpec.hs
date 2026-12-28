module QuerySpec (spec, genTable, genQuery, agrees) where

import Array.Error
import Array.Eval (scanWeight)
import Array.Lang
import Array.Parse (parseExpr)
import Array.Query
import Array.Store.Api
import Array.Store.Memory
import Array.Value
import Data.IORef
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Hedgehog
import Hedgehog.Gen qualified as Gen
import Hedgehog.Range qualified as Range
import Helpers
import Test.Hspec
import Test.Hspec.Hedgehog (hedgehog)

tbl :: Text -> Text
tbl body = "flip " <> body

planOf :: [(Text, ColType)] -> Text -> Plan
planOf schema src = case parseExpr src of
    Right (EQuery q) -> planQuery (Just ("t", schema)) q
    other -> error ("not a query: " <> show other)

schemaT :: [(Text, ColType)]
schemaT = [("sym", TText), ("price", TFloat), ("size", TInt), ("d", TDate)]

-- | A table with nulls in every column.
genTable :: Gen Table
genTable = do
    n <- Gen.int (Range.linear 0 40)
    a <- Gen.list (Range.singleton n) (Gen.frequency [(5, Gen.int64 (Range.linear (-5) 5)), (1, pure nullInt)])
    b <- Gen.list (Range.singleton n) (Gen.frequency [(5, Gen.double (Range.linearFrac (-5) 5)), (1, pure nullFloat)])
    s <- Gen.list (Range.singleton n) (Gen.element ["A", "B", "C", ""])
    d <- Gen.list (Range.singleton n) (Gen.frequency [(5, Gen.int32 (Range.linear 20458 20462)), (1, pure nullDate)])
    pure (Table [("a", CInt (U.fromList a)), ("b", CFloat (U.fromList b)), ("s", CText (V.fromList s)), ("d", CDate (U.fromList d))])

genClause :: Gen Text
genClause = do
    k <- Gen.int (Range.linear (-5) 5)
    op <- Gen.element ["=", "<>", "<", ">", "<=", ">="]
    let n = T.pack (show k)
        neg t = if k < 0 then "(" <> t <> ")" else t
    Gen.element
        [ "a" <> op <> n
        , neg n <> op <> "a"
        , "b" <> op <> n <> ".5"
        , "b" <> op <> n
        , "s=\"A\""
        , "s<>\"B\""
        , "d" <> op <> "2026.01.0" <> T.pack (show (5 + abs k `mod` 5))
        , "0<a*a"
        , "s like \"?\""
        ]

genQuery :: Gen Text
genQuery = do
    clauses <- Gen.list (Range.linear 0 3) genClause
    let wh = if null clauses then "" else " where " <> T.intercalate ", " clauses
    form <-
        Gen.element
            [ "select from t"
            , "select a, s from t"
            , "select sum a, n: count a by s from t"
            , "select avg b, sum a, count b by s from t"
            , "select sum a by s, d from t"
            , "select sum b, avg a, min b, max b from t"
            , "select hi: max b, lo: min a from t"
            , "select count b by d from t"
            , "select last b by s, d from t"
            ]
    pure (form <> wh)

{- | The same query against the table in a store (filters applied by the
store) and against the table bound in the session (nothing handed over).
-}
agrees :: (Table -> IO StoreApi) -> Table -> Text -> PropertyT IO ()
agrees mkStore table q = do
    store <- evalIO (mkStore table)
    viaStore <- evalIO (runText store farDeadline baseEnv q)
    empty <- evalIO (memoryStore <$> newIORef M.empty)
    inMemory <- evalIO (runText empty farDeadline (M.insert "t" (VTable table) baseEnv) q)
    annotate (T.unpack q)
    annotate (T.unpack (renderValue (VTable table)))
    case (viaStore, inMemory) of
        (Right (a, _), Right (b, _)) -> do
            annotate (T.unpack (renderValue a))
            annotate (T.unpack (renderValue b))
            assert (matchValue a b)
        (Left a, Left b) -> errKind a === errKind b
        (a, b) -> do
            annotateShow (fmap (renderValue . fst) a, fmap (renderValue . fst) b)
            failure

spec :: Spec
spec = do
    describe "select" $ do
        it "sums by a key, keys ascending" $
            "select sum size by sym from t" `shouldEvalTo` tbl "(\"sym\";\"size\")!(\"A\" \"B\";9 6)"
        it "names a computed column" $
            "select vwap: (sum price*size)%sum size by sym from t" `shouldEvalTo` tbl "(\"sym\";\"vwap\")!(\"A\" \"B\";(350%9),200%6)"
        it "applies where clauses left to right" $
            "select from t where size>2, sym=\"A\"" `shouldEvalTo` tbl "(\"sym\";\"price\";\"size\";\"d\")!(\"A\" \"A\";30 50.0;3 5;2026.01.05 2026.01.06)"
        it "an aggregate with no key gives one row" $
            "select sum size from t" `shouldEvalTo` tbl "(,\"size\")!,,15"
        it "several aggregates over a filtered day" $
            "select hi: max price, lo: min price from t where d=2026.01.06" `shouldEvalTo` tbl "(\"hi\";\"lo\")!(,50.0;,40.0)"
        it "plain columns" $
            "select size, sym from t where size<3" `shouldEvalTo` tbl "(\"size\";\"sym\")!(1 2;\"A\" \"B\")"
        it "two keys" $
            "select sum size by sym, d from t" `shouldEvalTo` tbl "(\"sym\";\"d\";\"size\")!(\"A\" \"A\" \"B\" \"B\";2026.01.05 2026.01.06 2026.01.05 2026.01.06;4 5 2 4)"
        it "a computed key" $
            "select n: count size by big: size>2 from t" `shouldEvalTo` tbl "(\"big\";\"n\")!(01b;2 3)"
        it "repeated column names are numbered" $
            "cols select max price, min price from t" `shouldEvalTo` "(\"price\";\"price1\")"
        it "a query is a value" $ "count select from t where size>2" `shouldEvalTo` "3"
        it "a table in the session can be queried" $
            givenThat ["u: select from t where sym=\"B\""] "select sum size from u" (tbl "(,\"size\")!,,6")
        it "a language word in function position is not shadowed by a column of that name" $
            givenThat ["u: flip (\"sum\";\"size\")!(1 2;3 4)"] "first (select sum size from u)@\"sum\"" "7"
        it "makes result column names unique even when a suffixed name already exists" $
            givenThat ["u: flip (\"x\";\"x1\")!(1 2;3 4)"] "cols select x, x1, x from u" "(\"x\";\"x1\";\"x2\")"
        it "no matching rows gives an empty table" $ "count select from t where size>99" `shouldEvalTo` "0"
        it "no matching rows keeps the columns of a grouped result" $ do
            "cols select sum size by sym from t where size>99" `shouldEvalTo` "(\"sym\";\"size\")"
            "count select sum size by sym from t where size>99" `shouldEvalTo` "0"
        it "an in clause after a clause that keeps no rows still works" $
            "count select from t where sym=\"NOPE\", sym in (\"A\";\"B\")" `shouldEvalTo` "0"
        it "a text column weighs eight cells against the read limit" $
            scanWeight [("a", TText), ("b", TInt), ("c", TFloat)] ["a", "b"] `shouldBe` 9
        it "a column that is not an aggregate cannot be grouped" $ "select price by sym from t" `shouldFailWith` RankErr
        it "an unknown column is a name error" $ "select nosuch from t" `shouldFailWith` NameErr
        it "from must be a table" $ "select from 1 2 3" `shouldFailWith` TypeErr

    describe "update" $ do
        it "adds a column" $
            "(update notional: price*size from t)@\"notional\"" `shouldEvalTo` "10 40 90 160 250.0"
        it "changes only the rows a where keeps" $
            "(update size: 0 from t where sym=\"B\")@\"size\"" `shouldEvalTo` "1 0 3 0 5"
        it "a new column is null on the other rows" $
            "null (update flag: 1 from t where sym=\"B\")@\"flag\"" `shouldEvalTo` "10101b"
        it "does not change the stored table" $
            givenThat ["update size: 0 from t"] "sum t@\"size\"" "15"

    describe "planning" $ do
        let p = planOf schemaT "select avg price by sym from t where d=2026.01.05, size>2, sym like \"x\", size<9"
        it "reads only the columns mentioned" $
            planColumns p `shouldMatchList` ["sym", "price", "size", "d"]
        it "hands the store the leading comparisons with constants" $
            [(pCol x, pOp x) | x <- planPushed p] `shouldBe` [("d", OpEq), ("size", OpGt)]
        it "keeps everything after the first other clause" $
            length (planResidual p) `shouldBe` 2
        it "a constant on the left is turned round" $
            [(pCol x, pOp x) | x <- planPushed (planOf schemaT "select from t where 3<size")] `shouldBe` [("size", OpGt)]
        it "a text column is handed over only for = and <>" $
            length (planPushed (planOf schemaT "select from t where sym<\"B\"")) `shouldBe` 0
        it "a query naming no columns reads them all" $
            planColumns (planOf schemaT "select from t") `shouldBe` ["sym", "price", "size", "d"]
        it "an update hands nothing over" $
            length (planPushed (planOf schemaT "update size: 0 from t where size>2")) `shouldBe` 0
        it "explain prints the plan" $ do
            r <- run "explain select avg price by sym from t where d=2026.01.05, size>100"
            fmap renderPlain r
                `shouldBe` Right
                    "scan t\n  columns: sym, price, size, d\n  in DuckDB: d = 2026.01.05, size > 100\n  in Haskell: (none)\n  group by: sym\n  group in DuckDB: avg(price) as price"
        it "explain shows a global aggregate pushed to the store" $ do
            r <- run "explain select sum size, avg price from t"
            fmap renderPlain r
                `shouldBe` Right
                    "scan t\n  columns: price, size\n  in DuckDB: (none)\n  in Haskell: (none)\n  group in DuckDB: sum(size) as size, avg(price) as price"
        it "explain leaves complex aggregates and residual filters in Haskell" $ do
            r <- run "explain select sum price*size by sym from t where size>1"
            fmap renderPlain r
                `shouldBe` Right
                    "scan t\n  columns: sym, price, size\n  in DuckDB: size > 1\n  in Haskell: (none)\n  group by: sym"
        it "explain shows a clause the evaluator keeps" $ do
            r <- run "explain select sym from t where sym like \"A*\", size>1"
            fmap renderPlain r
                `shouldBe` Right
                    "scan t\n  columns: sym, size\n  in DuckDB: (none)\n  in Haskell: sym like \"A*\", size > 1"

    describe "the same answer with and without the store's filters" $
        it "holds for generated tables and queries" $
            hedgehog $ do
                table <- forAll genTable
                q <- forAll genQuery
                agrees (\t -> memoryStore <$> newIORef (M.fromList [("t", t)])) table q
  where
    renderPlain = \case VText t -> t; v -> renderValue v
