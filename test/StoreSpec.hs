module StoreSpec (spec) where

import Array.Error
import Array.Eval (baseEnv, farDeadline)
import Array.Lang (runText)
import Array.Store.Api
import Array.Store.DuckDB
import Array.Store.Memory
import Array.Value
import Control.Monad (forM_)
import Data.IORef (newIORef)
import Data.Map.Strict qualified as M
import Data.Text qualified as T
import Data.Time.Clock (diffUTCTime, getCurrentTime)
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Hedgehog (forAll)
import QuerySpec (agrees, genQuery, genTable)
import System.FilePath ((</>))
import System.IO.Temp (withSystemTempDirectory)
import Test.Hspec
import Test.Hspec.Hedgehog (hedgehog, modifyMaxSuccess)

withStore :: (FilePath -> StoreHandle -> IO a) -> IO a
withStore use = withSystemTempDirectory "goodward" $ \dir -> do
    h <- openStore (dir </> "nested" </> "t.duckdb")
    r <- use dir h
    closeStore h
    pure r

millis :: IO a -> IO (a, Double)
millis act = do
    t0 <- getCurrentTime
    r <- act
    t1 <- r `seq` getCurrentTime
    pure (r, realToFrac (diffUTCTime t1 t0) * 1000)

-- | One column of every type, with a null in each that has one.
everyType :: Table
everyType =
    Table
        [ ("i", CInt (U.fromList [1, nullInt, 3]))
        , ("f", CFloat (U.fromList [1.5, nullFloat, -2]))
        , ("b", CBool (U.fromList [True, False, True]))
        , ("s", CText (V.fromList ["a", "", "a longer text than twelve bytes"]))
        , ("d", CDate (U.fromList [20458, nullDate, 0]))
        , ("t", CTime (U.fromList [34200000, nullTime, 1]))
        ]

isErr :: ErrKind -> Either EvalError a -> Bool
isErr k = either ((== k) . errKind) (const False)

spec :: Spec
spec = do
    it "round-trips a million rows through a DuckDB file in bulk" $ withStore $ \_ h -> do
        let n = 1000000 :: Int
            store = duckStore h
            big =
                Table
                    [ ("a", CInt (U.generate n fromIntegral))
                    , ("b", CFloat (U.generate n (\i -> fromIntegral i / 2)))
                    , ("s", CText (V.generate n (\i -> if even i then "even" else "a longer text value, odd")))
                    ]
        (_, writeMs) <- millis (storeSave store "big" big)
        (Table cols, readMs) <- millis $ do
            t@(Table cs) <- storeScan store "big" ["a", "b"] []
            forM_ cs $ \case (_, CInt v) -> U.sum v `seq` pure (); (_, CFloat v) -> U.sum v `seq` pure (); _ -> pure ()
            pure t
        (Table scols, textMs) <- millis (storeScan store "big" ["s"] [])
        putStrLn ("    write 3 columns: " <> show (round writeMs :: Int) <> " ms; read 2 numeric: " <> show (round readMs :: Int) <> " ms; read text: " <> show (round textMs :: Int) <> " ms")
        case cols of
            [("a", CInt a), ("b", CFloat b)] -> (U.sum a, U.length b) `shouldBe` (499999500000, n)
            other -> expectationFailure ("unexpected columns: " <> show (map fst other))
        case scols of
            [("s", CText s)] -> (V.length s, s V.! 1) `shouldBe` (n, "a longer text value, odd")
            other -> expectationFailure ("unexpected columns: " <> show (map fst other))
        readMs `shouldSatisfy` (< 400)

    it "keeps every type and its null through a save and a scan" $ withStore $ \_ h -> do
        let store = duckStore h
        storeSave store "every" everyType >>= (`shouldBe` Right ())
        got <- storeScan store "every" (tableCols everyType) []
        matchValue (VTable got) (VTable everyType) `shouldBe` True
        storeSchema store "every" >>= (`shouldBe` Just [("i", TInt), ("f", TFloat), ("b", TBool), ("s", TText), ("d", TDate), ("t", TTime)])

    it "scans only the columns asked for and only the rows that pass" $ withStore $ \_ h -> do
        let store = duckStore h
        _ <- storeSave store "every" everyType
        Table got <- storeScan store "every" ["f"] [Pushed "i" OpGt (VInt 2)]
        matchValue (VTable (Table got)) (VTable (Table [("f", CFloat (U.fromList [-2]))])) `shouldBe` True
        storeCount store "every" [Pushed "i" OpGt (VInt 0)] >>= (`shouldBe` 2)

    it "agrees with the language's own comparison on every operator, nulls included" $ withStore $ \_ h -> do
        let store = duckStore h
        _ <- storeSave store "every" everyType
        forM_ [OpEq, OpNe, OpLt, OpGt, OpLe, OpGe] $ \op ->
            forM_ [Pushed "i" op (VInt 1), Pushed "f" op (VFloat 1.5), Pushed "f" op (VInt 0), Pushed "d" op (VDate 20458), Pushed "t" op (VTime 5)] $ \p -> do
                got <- storeScan store "every" (tableCols everyType) [p]
                matchValue (VTable got) (VTable (applyPushed [p] everyType)) `shouldBe` True
        forM_ [OpEq, OpNe] $ \op -> do
            let p = Pushed "s" op (VText "a")
            got <- storeScan store "every" (tableCols everyType) [p]
            matchValue (VTable got) (VTable (applyPushed [p] everyType)) `shouldBe` True

    it "keeps a column name with letters outside ASCII" $ withStore $ \_ h -> do
        let store = duckStore h
        _ <- storeSave store "films" (Table [("título", CText (V.fromList ["x"]))])
        got <- storeScan store "films" ["título"] []
        tableCols got `shouldBe` ["título"]
        schema <- storeSchema store "films"
        fmap (map fst) schema `shouldBe` Just ["título"]

    it "keeps tables across closing and reopening the file" $ withSystemTempDirectory "goodward" $ \dir -> do
        let path = dir </> "keep.duckdb"
        h1 <- openStore path
        _ <- storeSave (duckStore h1) "every" everyType
        closeStore h1
        h2 <- openStore path
        storeTables (duckStore h2) >>= (`shouldBe` ["every"])
        closeStore h2

    it "hides the program's own tables" $ withStore $ \_ h -> do
        runSql h "CREATE TABLE _progress(puzzle_id BIGINT)" []
        _ <- storeSave (duckStore h) "mine" everyType
        storeTables (duckStore h) >>= (`shouldBe` ["mine"])

    it "refuses names it cannot take" $ withStore $ \_ h -> do
        let store = duckStore h
        forM_ ["_progress", "select", "Bad Name", "sum", "tables", ""] $ \name ->
            storeSave store name everyType >>= (`shouldSatisfy` isErr NameErr)
        storeDrop store "nosuch" >>= (`shouldSatisfy` isErr NameErr)
        storeDrop store "_progress" >>= (`shouldSatisfy` isErr NameErr)

    it "replaces a table saved twice, and drops it" $ withStore $ \_ h -> do
        let store = duckStore h
        _ <- storeSave store "every" everyType
        _ <- storeSave store "every" (Table [("i", CInt (U.fromList [9]))])
        storeCount store "every" [] >>= (`shouldBe` 1)
        storeDrop store "every" >>= (`shouldBe` Right ())
        storeSchema store "every" >>= (`shouldBe` Nothing)

    describe "load" $ do
        it "reads a local CSV file" $ withStore $ \dir h -> do
            let path = dir </> "x.csv"
            writeFile path "n,price,name,day\n1,1.5,ant,2026-01-05\n2,2.5,bee,2026-01-06\n"
            r <- storeLoadFile (duckStore h) path
            case r of
                Right t ->
                    matchValue
                        (VTable t)
                        ( VTable
                            ( Table
                                [ ("n", CInt (U.fromList [1, 2]))
                                , ("price", CFloat (U.fromList [1.5, 2.5]))
                                , ("name", CText (V.fromList ["ant", "bee"]))
                                , ("day", CDate (U.fromList [20458, 20459]))
                                ]
                            )
                        )
                        `shouldBe` True
                Left e -> expectationFailure (T.unpack (renderError e))
        it "fails on a column type the language lacks, naming the column" $ withStore $ \dir h -> do
            let path = dir </> "ts.csv"
            writeFile path "n,seen\n1,2026-01-05 10:00:00\n"
            r <- storeLoadFile (duckStore h) path
            r `shouldSatisfy` isErr TypeErr
            either errMessage (const "") r `shouldSatisfy` T.isInfixOf "column seen"
        it "takes one local file only" $ withStore $ \dir h -> do
            let store = duckStore h
            storeLoadFile store "https://example.com/x.parquet" >>= (`shouldSatisfy` isErr NameErr)
            storeLoadFile store (dir </> "*.csv") >>= (`shouldSatisfy` isErr NameErr)
            storeLoadFile store (dir </> "missing.csv") >>= (`shouldSatisfy` isErr NameErr)
            storeLoadFile store (dir </> "notes.txt") >>= (`shouldSatisfy` isErr NameErr)

    it "normalizes empty text, NaN floats and null bools in group pushdown" $ withStore $ \_ h -> do
        runSql h "CREATE TABLE ext(s VARCHAR, f DOUBLE, b BOOLEAN)" []
        runSql h "INSERT INTO ext VALUES ('', NULL, NULL), (NULL, 'NaN'::DOUBLE, NULL), ('A', 1.5, TRUE), ('', 0.5, FALSE)" []
        let ext =
                Table
                    [ ("s", CText (V.fromList ["", "", "A", ""]))
                    , ("f", CFloat (U.fromList [nullFloat, nullFloat, 1.5, 0.5]))
                    , ("b", CBool (U.fromList [False, False, True, False]))
                    ]
        empty <- memoryStore <$> newIORef M.empty
        forM_
            [ "select sum f, avg f, min f, max f, min s, max s, sum b, avg b from ext"
            , "select n: count f by s from ext"
            , "select n: count s by f from ext"
            ]
            $ \q -> do
                via <- runText (duckStore h) farDeadline baseEnv q
                want <- runText empty farDeadline (M.insert "ext" (VTable ext) baseEnv) q
                case (via, want) of
                    (Right (a, _), Right (b, _)) -> matchValue a b `shouldBe` True
                    _ -> expectationFailure ("query disagreed: " <> T.unpack q <> " gave " <> show (fmap (renderValue . fst) via))

    describe "the same answer with and without DuckDB's filters" $
        modifyMaxSuccess (const 50) $
            it "holds for generated tables and queries" $ do
                let mk table = do
                        h <- openStore ":memory:"
                        _ <- storeSave (duckStore h) "t" table
                        pure (duckStore h)
                hedgehog $ do
                    table <- forAll genTable
                    q <- forAll genQuery
                    agrees mk table q
