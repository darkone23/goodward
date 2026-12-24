module SampleSpec (spec, withSample) where

import Array.Lang
import Array.Sample
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Data.Text (Text)
import Data.Text qualified as T
import System.FilePath ((</>))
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

    it "regenerates a sample table whose columns are out of date" $ withSystemTempDirectory "goodward" $ \dir -> do
        h <- openStore (dir </> "old.duckdb")
        runSql h "CREATE TABLE auctions(date DATE, bid DOUBLE)" []
        ensureSampleData h
        schema <- storeSchema (duckStore h) "auctions"
        fmap (elem "site" . map fst) schema `shouldBe` Just True
        closeStore h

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
