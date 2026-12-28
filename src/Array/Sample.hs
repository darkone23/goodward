{- | The data the console starts with, and the movie import.

Two generated tables for two fields where array tools earn their keep: a
week of trades, and a week of ad auctions as a bidder sees them. Both come
from a fixed seed, so every machine gets the same numbers. All names are
invented.
-}
module Array.Sample (
    ensureSampleData,
    ensureSequencesData,
    resetSampleData,
    importMovies,
    importImages,
    sampleTables,
    SequenceSeed (..),
    sequenceSeeds,
) where

import Array.Error (renderError)
import Array.Lang (baseEnv, farDeadline, runText)
import Array.Store.Api
import Array.Store.DuckDB
import Array.Store.Memory (memoryStore)
import Array.Value
import Control.Exception (catchJust, throwIO)
import Control.Monad (forM, forM_, guard, unless)
import Control.Monad.ST (runST)
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.IORef (newIORef)
import Data.Int (Int32, Int64)
import Data.Map.Strict qualified as M
import Data.Maybe (maybeToList)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Data.Vector.Unboxed.Mutable qualified as UM
import Data.Word (Word64)
import System.FilePath ((</>))
import System.IO.Error (isDoesNotExistError)
import System.Random.SplitMix (SMGen, mkSMGen, nextWord64, splitSMGen)

rows, perDay :: Int
rows = 1000000
perDay = 200000

-- | 2026.01.05, a Monday, as days since 1970-01-01.
firstDay :: Int32
firstDay = 20458

sampleTables :: [Text]
sampleTables = ["trades", "syms", "auctions", "sequences"]

-- Sequences -----------------------------------------------------------------

{- | A seeded series: its name, a one-liner for its indices and a one-liner
for its values. Both are evaluated by the language itself, so the table's
numbers are exactly what the expressions give.
-}
data SequenceSeed = SequenceSeed
    { ssName :: Text
    , ssIndex :: Text
    , ssValue :: Text
    }
    deriving (Eq, Show)

{- | Twenty famous integer series, one line each, plus the hailstone stopping
times. Every series' indices count from zero; for @hailstone@ the index is the
starting number (1 to 100) and the value is the number of steps to reach 1.
-}
sequenceSeeds :: [SequenceSeed]
sequenceSeeds =
    [ at 12 "counting" "1+til 12"
    , at 12 "squares" "{x*x}1+til 12"
    , at 10 "cubes" "{x*x*x}1+til 10"
    , at 13 "triangles" "sums til 13"
    , at 10 "tetrahedral" "sums sums 1+til 10"
    , at 10 "square_pyramidal" "sums {x*x}1+til 10"
    , at 13 "powers2" "{x*2}\\[12;1]"
    , at 11 "powers3" "{x*3}\\[10;1]"
    , at 13 "factorials" "{*/1+til x}'til 13"
    , at 13 "fib" "{x,sum -2#x}/[11;0 1]"
    , at 12 "lucas" "{x,sum -2#x}/[10;2 1]"
    , at 13 "tribonacci" "{x,sum -3#x}/[10;0 0 1]"
    , at 11 "catalan" "{(*/1+til 2*x) div (*/1+til x)* */1+til 1+x}'til 11"
    , at 13 "primes" "{n: 2+til x; n where {0=+/0=x mod 2+til x-2}'n} 40"
    , at 12 "pentagonal" "{(x*((3*x)-1)) div 2}'1+til 12"
    , at 12 "hexagonal" "{x*(2*x)-1}'1+til 12"
    , at 12 "oblong" "{x*(x+1)}1+til 12"
    , at 12 "mersenne" "1_(({x*2}\\[12;1])-1)"
    , at 11 "repunit" "{1+10*x}\\[10;1]"
    , SequenceSeed "hailstone" "1+til 100" "{s: {?[0=x mod 2; x div 2; 1+3*x]}; (count s\\[{1<x};x])-1}'1+til 100"
    ]
  where
    at :: Int -> Text -> Text -> SequenceSeed
    at n name = SequenceSeed name ("til " <> T.pack (show n))

{- | Build the @sequences@ table by running each seed's one-liners in the
language's own evaluator.
-}
sequenceTable :: IO Table
sequenceTable = do
    ref <- newIORef M.empty
    let store = memoryStore ref
    parts <- forM sequenceSeeds $ \seed -> do
        ix <- seedVector store seed (ssIndex seed)
        vs <- seedVector store seed (ssValue seed)
        unless (length ix == length vs) $
            throwIO . userError $
                "sequence "
                    <> T.unpack (ssName seed)
                    <> ": "
                    <> show (length ix)
                    <> " indices but "
                    <> show (length vs)
                    <> " values"
        pure (ssName seed, ix, vs)
    let names = V.fromList (concatMap (\(n, xs, _) -> replicate (length xs) n) parts)
        idxCol = CInt (U.fromList (concatMap (\(_, xs, _) -> xs) parts))
        valCol = CInt (U.fromList (concatMap (\(_, _, xs) -> xs) parts))
    case mkTable [("name", CText names), ("idx", idxCol), ("value", valCol)] of
        Left e -> throwIO . userError . T.unpack $ "sequence table: " <> renderError e
        Right t -> pure t
  where
    seedVector :: StoreApi -> SequenceSeed -> Text -> IO [Int64]
    seedVector store seed expr =
        runText store farDeadline baseEnv expr >>= \case
            Left e -> throwIO . userError $ "sequence " <> T.unpack (ssName seed) <> " (" <> T.unpack expr <> "): " <> T.unpack (renderError e)
            Right (VVec (CInt xs), _) -> pure (U.toList xs)
            Right (v, _) ->
                throwIO . userError $
                    "sequence " <> T.unpack (ssName seed) <> " (" <> T.unpack expr <> "): expected a vector of whole numbers, got " <> T.unpack (typeName v)

saveTable :: StoreHandle -> Text -> Table -> IO ()
saveTable h name table =
    storeSave (duckStore h) name table >>= \case
        Left e -> throwIO . userError . T.unpack $ renderError e
        Right () -> pure ()

saveSequences :: StoreHandle -> IO ()
saveSequences h = sequenceTable >>= saveTable h "sequences"

-- | Independent streams of random numbers, one per column.
streams :: Word64 -> [U.Vector Word64]
streams seed = go (mkSMGen seed)
  where
    go :: SMGen -> [U.Vector Word64]
    go g = let (a, b) = splitSMGen g in U.unfoldrExactN rows nextWord64 a : go b

-- | A number in [0, 1).
unit :: Word64 -> Double
unit w = fromIntegral (w `div` 2048) / 9007199254740992

cents :: Double -> Double
cents d = fromIntegral (round (d * 100) :: Int64) / 100

dates :: Column
dates = CDate (U.generate rows (\i -> firstDay + fromIntegral (i `div` perDay)))

-- Trades --------------------------------------------------------------------

symbols :: V.Vector Text
symbols = V.fromList ["ALFA", "BRVO", "CHAR", "DLTA", "ECHO", "FOXT", "GOLF", "HOTL", "INDA", "JULT", "KILO", "LIMA", "MIKE", "NOVM", "OSCR", "PAPA", "QUBC", "ROMO", "SIER", "TNGO"]

sectors :: V.Vector Text
sectors = V.fromList ["metals", "grains", "shipping", "power", "textiles"]

trades :: Table
trades =
    Table
        [ ("date", dates)
        , ("time", CTime times)
        , ("sym", CText (V.map (symbols V.!) (V.convert symIds)))
        , ("price", CFloat prices)
        , ("size", CInt (U.map (\w -> 100 * (1 + fromIntegral (w `mod` 50))) rSize))
        ]
  where
    rs = streams 42
    (rSym, rStep, rSize, rJitter, rStart) = (rs !! 0, rs !! 1, rs !! 2, rs !! 3, rs !! 4)
    nsyms = V.length symbols
    symIds = U.map (\w -> fromIntegral (w `mod` fromIntegral nsyms)) rSym :: U.Vector Int
    -- 09:30 to 16:00, ascending within each day
    open = 34200000 :: Int
    slot = (57600000 - open) `div` perDay
    times = U.generate rows (\i -> fromIntegral (open + (i `mod` perDay) * slot + fromIntegral (rJitter U.! i `mod` fromIntegral slot)))
    -- each symbol's price takes a small step whenever it trades
    prices = runST $ do
        cur <- U.thaw (U.generate nsyms (\s -> 10 + 490 * unit (rStart U.! s)))
        out <- UM.new rows
        forM_ [0 .. rows - 1] $ \i -> do
            let s = symIds U.! i
            p <- UM.read cur s
            let p' = max 1 (p * (1 + 0.0008 * (unit (rStep U.! i) - 0.5)))
            UM.write cur s p'
            UM.write out i (cents p')
        U.unsafeFreeze out

syms :: Table
syms =
    Table
        [ ("sym", CText symbols)
        , ("sector", CText (V.imap (\i _ -> sectors V.! (i `mod` V.length sectors)) symbols))
        ]

-- Auctions ------------------------------------------------------------------

{- | A week of auctions as a bidder sees them: where the ad would run (site,
device, exchange), what was asked (floor), what
we bid, the least that would have won (minwin), and what came of it.
First-price: a winning bid pays what it bid.
-}
auctions :: Table
auctions =
    Table
        [ ("date", dates)
        , ("hour", CInt (U.generate rows (\i -> fromIntegral ((i `mod` perDay) * 24 `div` perDay))))
        , ("exchange", CText (V.map (exchanges V.!) (V.convert exIds)))
        , ("format", CText (V.map (formats V.!) (V.convert fmtIds)))
        , ("campaign", CText (V.map (campaigns V.!) (V.convert campIds)))
        , ("site", CText (V.map (sites V.!) (V.convert siteIds)))
        , ("device", CText (V.map (devices V.!) (V.convert (ids 4 rDevice))))
        , ("floor", CFloat floors)
        , ("bid", CFloat bids)
        , ("minwin", CFloat minwins)
        , ("won", CBool wons)
        , ("paid", CFloat (U.zipWith (\w b -> if w then b else nullFloat) wons bids))
        , ("clicked", CBool (U.generate rows (\i -> wons U.! i && unit (rClick U.! i) < clickRate V.! (fmtIds U.! i) * siteLift V.! (siteIds U.! i))))
        ]
  where
    rs = streams 4242
    (rEx, rFmt, rCamp, rBid, rMarket, rClick, rSite, rDevice) = (rs !! 0, rs !! 1, rs !! 2, rs !! 3, rs !! 4, rs !! 5, rs !! 6, rs !! 7)
    exchanges = V.fromList ["north", "harbor", "mesa", "delta"] :: V.Vector Text
    formats = V.fromList ["banner", "native", "video", "audio"] :: V.Vector Text
    campaigns = V.fromList [T.pack ("c" <> pad 2 n) | n <- [1 .. 12 :: Int]]
    devices = V.fromList ["desktop", "mobileweb", "app", "ctv"] :: V.Vector Text
    -- two hundred sites, a few of them carrying most of the traffic
    sites = V.fromList [T.pack ("s" <> pad 3 n) | n <- [1 .. 200 :: Int]]
    siteIds = U.map (\w -> let u = unit w in floor (200 * u * u * u)) rSite :: U.Vector Int
    -- some sites simply draw more clicks than others
    siteLift = V.generate 200 (\k -> 0.4 + 1.6 * unit (rSite U.! k)) :: V.Vector Double
    pad width n = let d = show n in replicate (width - length d) '0' <> d
    exFloor = V.fromList [0.5, 1.0, 1.5, 2.0] :: V.Vector Double -- CPM, by exchange
    fmtWorth = V.fromList [1.0, 1.6, 4.0, 2.2] :: V.Vector Double -- how much dearer each format is
    clickRate = V.fromList [0.001, 0.003, 0.008, 0.0005] :: V.Vector Double
    ids n = U.map (\w -> fromIntegral (w `mod` n)) :: U.Vector Word64 -> U.Vector Int
    exIds = ids 4 rEx
    fmtIds = ids 4 rFmt
    campIds = ids 12 rCamp
    at :: (Int -> Double) -> U.Vector Double
    at = U.generate rows
    floors = at (\i -> cents (exFloor V.! (exIds U.! i) * fmtWorth V.! (fmtIds U.! i)))
    -- the best competing bid: at least the floor, usually a little above, sometimes far
    minwins = at (\i -> let u = unit (rMarket U.! i) in cents (floors U.! i * (1 + 3 * u * u)))
    -- each campaign values an impression differently and bids around that
    bids = at (\i -> cents ((1.2 + 0.25 * fromIntegral (campIds U.! i)) * fmtWorth V.! (fmtIds U.! i) * (0.6 + 0.8 * unit (rBid U.! i))))
    wons = U.zipWith (>=) bids minwins

-- Storing -------------------------------------------------------------------

generated :: [(Text, Table)]
generated = [("trades", trades), ("syms", syms), ("auctions", auctions)]

-- | The table's columns as the store records them.
tableSchema :: Table -> [(Text, ColType)]
tableSchema (Table cs) = [(name, colType c) | (name, c) <- cs]

{- | Create whichever sample tables are missing, or replace a table kept
from an earlier version whose columns or types differ.
-}
ensureSampleData :: StoreHandle -> IO ()
ensureSampleData h = do
    let store = duckStore h
    forM_ generated $ \(name, table) -> do
        present <- storeSchema store name
        unless (present == Just (tableSchema table)) (saveTable h name table)
    ensureSequencesData h

-- | Create the @sequences@ table when it is missing or has another schema.
ensureSequencesData :: StoreHandle -> IO ()
ensureSequencesData h = do
    presentSeq <- storeSchema (duckStore h) "sequences"
    unless (presentSeq == Just [("name", TText), ("idx", TInt), ("value", TInt)]) (saveSequences h)

-- | Recreate every sample table from the fixed seed.
resetSampleData :: StoreHandle -> IO ()
resetSampleData h = do
    forM_ generated (uncurry (saveTable h))
    saveSequences h

{- | Import IMDb's title files from a directory into the table @titles@ and
return its row count. Ratings are null for titles nobody has rated.
-}
importMovies :: StoreHandle -> FilePath -> IO Int
importMovies h dir = do
    runSql
        h
        "CREATE OR REPLACE TABLE titles AS \
        \SELECT b.tconst AS id, b.titleType AS kind, b.primaryTitle AS title, \
        \       TRY_CAST(b.startYear AS BIGINT) AS year, TRY_CAST(b.runtimeMinutes AS BIGINT) AS minutes, \
        \       b.genres AS genres, CAST(r.averageRating AS DOUBLE) AS rating, CAST(r.numVotes AS BIGINT) AS votes \
        \FROM read_csv(?, delim = '\t', quote = '', header = true, nullstr = '\\N', all_varchar = true) b \
        \LEFT JOIN read_csv(?, delim = '\t', quote = '', header = true, nullstr = '\\N', all_varchar = true) r USING (tconst) \
        \ORDER BY b.tconst"
        [PText (T.pack (dir </> "title.basics.tsv.gz")), PText (T.pack (dir </> "title.ratings.tsv.gz"))]
    storeCount (duckStore h) "titles" []

-- Fashion-MNIST -----------------------------------------------------------------

{- | Import Fashion-MNIST's IDX files from a directory as the tables
@fashion@ (the 60000 training pictures) and, when the test pair is there
too, @fashion_test@ (10000). One row a picture: @idx@, @label@, and one
column a pixel (@p0@ ... @p783@, a gray level 0 to 255). The files come
from @just fetch-fashion@, which unpacks the gzips IDX keeps out of the
way of. Gives each table's rows.
-}
importImages :: StoreHandle -> FilePath -> IO [(Text, Int)]
importImages h dir = do
    n <- importPair h dir "train-images-idx3-ubyte" "train-labels-idx1-ubyte" "fashion"
    t10k <- importPairIfPresent h dir "t10k-images-idx3-ubyte" "t10k-labels-idx1-ubyte" "fashion_test"
    pure (("fashion", n) : maybeToList t10k)

importPair :: StoreHandle -> FilePath -> String -> String -> Text -> IO Int
importPair h dir images labels name = do
    r <- importPairIfPresent h dir images labels name
    case r of
        Just (_, n) -> pure n
        Nothing ->
            throwIO . userError $
                "the IDX files are not in " <> dir <> "; `just fetch-fashion` fetches and unpacks them"

importPairIfPresent :: StoreHandle -> FilePath -> String -> String -> Text -> IO (Maybe (Text, Int))
importPairIfPresent h dir images labels name = do
    pixels <- tryFile (dir </> images)
    lbls <- tryFile (dir </> labels)
    case (pixels, lbls) of
        (Just px, Just lb) -> do
            (n, hgt, wdt, body) <- idxImages px
            (m, lb') <- idxLabels lb
            unless
                (m == n)
                (throwIO . userError $ images <> " holds " <> show n <> " pictures but " <> labels <> " holds " <> show m <> " labels")
            table <- case mkTable (pictureCols n hgt wdt body lb') of
                Right t -> pure t
                Left e -> throwIO . userError . T.unpack $ renderError e
            saved <- storeSave (duckStore h) name table
            case saved of
                Right () -> pure (Just (name, n))
                Left e -> throwIO . userError . T.unpack $ renderError e
        _ -> pure Nothing

tryFile :: FilePath -> IO (Maybe ByteString)
tryFile p = catchJust (guard . isDoesNotExistError) (Just <$> BS.readFile p) (\_ -> pure Nothing)

{- | The table's columns: @idx@, @label@, then one column a pixel,
row-major as the file lays them.
-}
pictureCols :: Int -> Int -> Int -> ByteString -> ByteString -> [(Text, Column)]
pictureCols n hgt wdt pixels labels =
    ("idx", CInt (U.enumFromN 0 (fromIntegral n)))
        : ("label", CInt (U.fromList [fromIntegral (BS.index labels i) | i <- [0 .. n - 1]]))
        : [("p" <> T.pack (show j), CInt (U.generate n (\i -> fromIntegral (BS.index pixels ((i * w) + j))))) | j <- [0 .. w - 1]]
  where
    w = hgt * wdt

idxImages :: ByteString -> IO (Int, Int, Int, ByteString)
idxImages b = do
    unless (magic 2051 b) (wrong "images" 2051)
    let n = word32be b 4
        hgt = word32be b 8
        wdt = word32be b 12
        body = BS.drop 16 b
    unless
        (BS.length body == n * hgt * wdt)
        (throwIO . userError $ "the images file holds " <> show (BS.length body) <> " bytes, not " <> show (n * hgt * wdt))
    pure (n, hgt, wdt, body)

idxLabels :: ByteString -> IO (Int, ByteString)
idxLabels b = do
    unless (magic 2049 b) (wrong "labels" 2049)
    let n = word32be b 4
        lb = BS.drop 8 b
    unless
        (BS.length lb == n)
        (throwIO . userError $ "the labels file holds " <> show (BS.length lb) <> " labels, not " <> show n)
    pure (n, lb)

magic :: Int -> ByteString -> Bool
magic k b = word32be b 0 == k

word32be :: ByteString -> Int -> Int
word32be b o = foldl (\a i -> a * 256 + fromIntegral (BS.index b (o + i))) 0 [0 .. 3]

wrong :: String -> Int -> IO a
wrong what k = throwIO . userError $ "the " <> what <> " file is not IDX: its first number is not " <> show k
