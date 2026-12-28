module SampleSpec (spec, withSample) where

import Array.Lang
import Array.Sample
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Control.Exception (try)
import Control.Monad (forM_)
import Data.ByteString qualified as BS
import Data.Text (Text)
import Data.Text qualified as T
import Data.Word (Word8)
import System.Directory (createDirectoryIfMissing)
import System.FilePath ((</>))
import System.IO.Error (ioeGetErrorString)
import System.IO.Temp (withSystemTempDirectory)
import Test.Hspec

-- | A store holding the sample tables and the fixture movie titles.
withSample :: (StoreHandle -> IO a) -> IO a
withSample use = withSystemTempDirectory "goodward" $ \dir -> do
    h <- openStore (dir </> "s.duckdb")
    ensureSampleData h
    _ <- importMovies h "test/fixtures"
    r <- use h
    closeStore h
    pure r

gives :: StoreHandle -> Text -> Text -> Expectation
gives h src want = do
    got <- runText (duckStore h) farDeadline baseEnv src
    expected <- runText (duckStore h) farDeadline baseEnv want
    case (got, expected) of
        (Right (g, _), Right (w, _)) | matchValue g w -> pure ()
        (g, _) -> expectationFailure (T.unpack (src <> " gave " <> either (T.pack . show) (renderValue . fst) g))

spec :: Spec
spec = beforeAll_ (pure ()) $ do
    it "generates the trades, syms and auctions tables, the same every time" $ withSample $ \h -> do
        let q = gives h
        "count trades" `q` "1000000"
        "count distinct trades@\"sym\"" `q` "20"
        "1<=min trades@\"price\"" `q` "1b"
        "count select from trades where date=2026.01.05" `q` "200000"
        "count select date from trades where date>2026.01.09" `q` "0"
        "(select from trades where date=2026.01.05)@\"time\"" `q` "asc (select from trades where date=2026.01.05)@\"time\""
        "count syms" `q` "20"
        "count auctions" `q` "1000000"
        "cols auctions" `q` "(\"date\";\"hour\";\"exchange\";\"format\";\"campaign\";\"site\";\"device\";\"floor\";\"bid\";\"minwin\";\"won\";\"paid\";\"clicked\")"
        "count select from auctions where minwin<floor" `q` "0"
        "count distinct (select site from auctions)@\"site\"" `q` "200"
        "(select n: count bid from auctions where won)@\"n\"" `q` "(select n: count paid from auctions where not null paid)@\"n\""
        "0<sum (select clicked from auctions where date=2026.01.05)@\"clicked\"" `q` "1b"
        Right (first1, _) <- runText (duckStore h) farDeadline baseEnv "sum (select size from trades)@\"size\""
        ensureSampleData h
        Right (again, _) <- runText (duckStore h) farDeadline baseEnv "sum (select size from trades)@\"size\""
        resetSampleData h
        Right (afterReset, _) <- runText (duckStore h) farDeadline baseEnv "sum (select size from trades)@\"size\""
        (matchValue first1 again, matchValue first1 afterReset) `shouldBe` (True, True)

    it "regenerates a sample table whose columns or types are out of date" $ withSystemTempDirectory "goodward" $ \dir -> do
        h <- openStore (dir </> "old.duckdb")
        runSql h "CREATE TABLE auctions(date DATE, bid DOUBLE)" []
        runSql h "CREATE TABLE syms(sym VARCHAR, sector BIGINT)" []
        runSql h "CREATE TABLE sequences(name TEXT)" []
        ensureSampleData h
        schema <- storeSchema (duckStore h) "auctions"
        fmap (elem "site" . map fst) schema `shouldBe` Just True
        symsSchema <- storeSchema (duckStore h) "syms"
        symsSchema `shouldBe` Just [("sym", TText), ("sector", TText)]
        seqSchema <- storeSchema (duckStore h) "sequences"
        seqSchema `shouldBe` Just [("name", TText), ("idx", TInt), ("value", TInt)]
        closeStore h

    it "seeds the sequences table from the language's own one-liners" $ withSample $ \h -> do
        let q = gives h
        "cols sequences" `q` "(\"name\";\"idx\";\"value\")"
        "count select from sequences" `q` "325"
        "count select from sequences where name=\"fib\"" `q` "13"
        "(select value from sequences where name=\"fib\")@\"value\"" `q` "{x,sum -2#x}/[11;0 1]"
        "max (select value from sequences where name=\"hailstone\")@\"value\"" `q` "118"
        "(select idx from sequences where name=\"hailstone\", value=118)@\"idx\"" `q` ",97"
        forM_ sequenceSeeds $ \seed -> do
            let named = ssName seed
                byName col = "(select " <> col <> " from sequences where name=\"" <> named <> "\")@\"" <> col <> "\""
            ("count select from sequences where name=\"" <> named <> "\"") `q` ("count " <> ssValue seed)
            byName "idx" `q` ssIndex seed
            byName "value" `q` ssValue seed
        -- cross-series queries ride on the same table
        "count select from sequences where name=\"fib\", value>10" `q` "6"
        "(select value from sequences where name=\"hailstone\", idx=1)@\"value\"" `q` ",0"
        Right (seqBefore, _) <- runText (duckStore h) farDeadline baseEnv "sum (select value from sequences)@\"value\""
        resetSampleData h
        Right (seqAfter, _) <- runText (duckStore h) farDeadline baseEnv "sum (select value from sequences)@\"value\""
        matchValue seqBefore seqAfter `shouldBe` True

    it "imports the movie files, keeping unrated and undated titles as nulls" $ withSample $ \h -> do
        let q = gives h
        storeSchema (duckStore h) "titles"
            >>= ( `shouldBe`
                    Just [("id", TText), ("kind", TText), ("title", TText), ("year", TInt), ("minutes", TInt), ("genres", TText), ("rating", TFloat), ("votes", TInt)]
                )
        "count titles" `q` "5"
        "null (select rating from titles)@\"rating\"" `q` "00011b"
        "null (select year from titles)@\"year\"" `q` "00001b"
        "(select title from titles where kind=\"movie\", year=1950)@\"title\"" `q` ",\"Night Train to Nowhere\""
        "count select id from titles where kind=\"movie\", year=1999" `q` "2"

    it "imports Fashion-MNIST IDX files, one column a pixel" $ withSystemTempDirectory "goodward" $ \dir -> do
        h <- openStore (dir </> "f.duckdb")
        let imgDir = dir </> "idx"
            be32 :: Int -> [Word8]
            be32 n = [fromIntegral ((n `div` 2 ^ s) `mod` 256) | s <- [24, 16, 8, 0 :: Int]]
        createDirectoryIfMissing True imgDir
        BS.writeFile (imgDir </> "train-images-idx3-ubyte") (BS.pack (be32 2051 <> be32 2 <> be32 2 <> be32 2 <> [10, 20, 30, 40, 0, 5, 250, 128]))
        BS.writeFile (imgDir </> "train-labels-idx1-ubyte") (BS.pack (be32 2049 <> be32 2 <> [1, 7]))
        BS.writeFile (imgDir </> "t10k-images-idx3-ubyte") (BS.pack (be32 2051 <> be32 1 <> be32 2 <> be32 2 <> [7, 8, 9, 10]))
        BS.writeFile (imgDir </> "t10k-labels-idx1-ubyte") (BS.pack (be32 2049 <> be32 1 <> [3]))
        ns <- importImages h imgDir
        ns `shouldBe` [("fashion", 2), ("fashion_test", 1)]
        let q = gives h
        "count fashion" `q` "2"
        "count fashion_test" `q` "1"
        "count cols fashion" `q` "6"
        "(select label from fashion)@\"label\"" `q` "1 7"
        "trans (4#2 _ value (select from fashion))" `q` "((10 20 30 40);(0 5 250 128))"
        "first (select p1 from fashion)@\"p1\"" `q` "20"
        "first 1 _ value (select from fashion)" `q` "1 7"
        closeStore h

    it "refuses IDX files whose counts disagree, naming the files" $ withSystemTempDirectory "goodward" $ \dir -> do
        h <- openStore (dir </> "f.duckdb")
        let imgDir = dir </> "idx"
            be32 :: Int -> [Word8]
            be32 n = [fromIntegral ((n `div` 2 ^ s) `mod` 256) | s <- [24, 16, 8, 0 :: Int]]
        createDirectoryIfMissing True imgDir
        BS.writeFile (imgDir </> "train-images-idx3-ubyte") (BS.pack (be32 2051 <> be32 2 <> be32 2 <> be32 2 <> [10, 20, 30, 40, 0, 5, 250, 128]))
        BS.writeFile (imgDir </> "train-labels-idx1-ubyte") (BS.pack (be32 2049 <> be32 3 <> [1, 7, 2]))
        r <- try (importImages h imgDir)
        case r of
            Left e -> ioeGetErrorString e `shouldContain` "labels"
            Right _ -> expectationFailure "importing files whose counts disagree should fail"
        closeStore h
