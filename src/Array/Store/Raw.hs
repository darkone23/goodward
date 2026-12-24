{- | The thin layer over DuckDB's C API: open a file, run SQL, and move whole
columns in and out a chunk at a time. Everything above this module works
with 'Column' and never sees a pointer.
-}
module Array.Store.Raw (
    Db,
    SqlError (..),
    Param (..),
    openDb,
    closeDb,
    exec,
    queryCols,
    appendTable,
    interruptDb,
) where

import Array.Error (SqlError (..))
import Array.Types
import Control.Exception (bracket, finally, throwIO)
import Control.Monad (forM, forM_, unless, when)
import Data.Bits (testBit)
import Data.ByteString qualified as BS
import Data.ByteString.Unsafe qualified as BSU
import Data.IORef
import Data.Int (Int16, Int32, Int64, Int8)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Text.Foreign qualified as TF
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Data.Word (Word16, Word32, Word64, Word8)
import Database.DuckDB.FFI
import Foreign.C.String (CString)
import Foreign.Marshal.Alloc (alloca, allocaBytes)
import Foreign.Marshal.Array (withArrayLen)
import Foreign.Ptr (Ptr, castPtr, nullPtr, plusPtr)
import Foreign.Storable (Storable, peek, peekByteOff, peekElemOff, pokeElemOff)

data Db = Db DuckDBDatabase DuckDBConnection

-- | A bound query parameter. Values are never spliced into SQL text.
data Param
    = PInt Int64
    | PFloat Double
    | PBool Bool
    | PText Text
    | -- | days since 1970-01-01
      PDate Int32
    | -- | milliseconds since midnight
      PTime Int32
    deriving (Show)

-- | DuckDB's strings are UTF-8 whatever the machine's locale says.
peekUtf8 :: CString -> IO String
peekUtf8 cs = T.unpack . TE.decodeUtf8Lenient <$> BS.packCString cs

withText :: Text -> (CString -> IO a) -> IO a
withText t = BS.useAsCString (TE.encodeUtf8 t)

{- | Open (creating if needed) a database file. DuckDB may not fetch or load
extensions on its own, so nothing here can reach the network.
-}
openDb :: FilePath -> IO Db
openDb path =
    alloca $ \cfgPtr -> do
        ok <- c_duckdb_create_config cfgPtr
        when (ok /= DuckDBSuccess) $ throwIO (SqlError "could not create a DuckDB configuration")
        cfg <- peek cfgPtr
        let set k v = withText k $ \ck -> withText v $ \cv -> c_duckdb_set_config cfg ck cv
        _ <- set "autoinstall_known_extensions" "false"
        _ <- set "autoload_known_extensions" "false"
        db <-
            ( alloca $ \dbPtr -> alloca $ \errPtr -> withText (T.pack path) $ \cpath -> do
                st <- c_duckdb_open_ext cpath dbPtr cfg errPtr
                when (st /= DuckDBSuccess) $ do
                    e <- peek errPtr
                    msg <- if e == nullPtr then pure "could not open the database" else peekUtf8 e
                    throwIO (SqlError (T.pack msg))
                peek dbPtr
            )
                `finally` c_duckdb_destroy_config cfgPtr
        conn <- alloca $ \connPtr -> do
            st <- c_duckdb_connect db connPtr
            when (st /= DuckDBSuccess) $ throwIO (SqlError "could not connect to the database")
            peek connPtr
        pure (Db db conn)

closeDb :: Db -> IO ()
closeDb (Db db conn) = do
    alloca $ \p -> pokeElemOff p 0 conn >> c_duckdb_disconnect p
    alloca $ \p -> pokeElemOff p 0 db >> c_duckdb_close p

-- | Ask DuckDB to stop whatever the connection is running.
interruptDb :: Db -> IO ()
interruptDb (Db _ conn) = c_duckdb_interrupt conn

-- | Size of DuckDB's result struct; allocated here, filled by DuckDB.
resultBytes :: Int
resultBytes = 64

withResult :: Db -> Text -> [Param] -> (Ptr DuckDBResult -> IO a) -> IO a
withResult (Db _ conn) sql params use =
    alloca $ \stmtPtr -> withText sql $ \csql -> do
        st <- c_duckdb_prepare conn csql stmtPtr
        stmt <- peek stmtPtr
        flip finally (c_duckdb_destroy_prepare stmtPtr) $ do
            when (st /= DuckDBSuccess) $ do
                e <- c_duckdb_prepare_error stmt
                msg <- if e == nullPtr then pure "could not prepare the statement" else peekUtf8 e
                throwIO (SqlError (T.pack msg))
            forM_ (zip [1 ..] params) $ \(i, p) -> do
                b <- case p of
                    PInt n -> c_duckdb_bind_int64 stmt i n
                    PFloat d -> c_duckdb_bind_double stmt i (realToFrac d)
                    PBool x -> c_duckdb_bind_boolean stmt i (if x then 1 else 0)
                    PText t -> BSU.unsafeUseAsCStringLen (TE.encodeUtf8 t) $ \(cs, len) ->
                        c_duckdb_bind_varchar_length stmt i cs (fromIntegral len)
                    PDate d -> c_duckdb_bind_date stmt i (DuckDBDate d)
                    PTime ms -> c_duckdb_bind_time stmt i (DuckDBTime (fromIntegral ms * 1000))
                when (b /= DuckDBSuccess) $ throwIO (SqlError "could not bind a query parameter")
            allocaBytes resultBytes $ \res -> do
                rs <- c_duckdb_execute_prepared stmt res
                flip finally (c_duckdb_destroy_result res) $ do
                    when (rs /= DuckDBSuccess) $ do
                        e <- c_duckdb_result_error res
                        msg <- if e == nullPtr then pure "the statement failed" else peekUtf8 e
                        throwIO (SqlError (T.pack msg))
                    use res

-- | Run a statement for its effect.
exec :: Db -> Text -> [Param] -> IO ()
exec db sql params = withResult db sql params (const (pure ()))

{- | Run a query and return each result column whole, in order. Columns must
be of a type the language has; callers cast in SQL where they are not.
-}
queryCols :: Db -> Text -> [Param] -> IO [(Text, Column)]
queryCols db sql params = withResult db sql params $ \res -> do
    ncols <- (fromIntegral :: Word64 -> Int) <$> c_duckdb_column_count res
    meta <- forM [0 .. ncols - 1] $ \i -> do
        name <- c_duckdb_column_name res (fromIntegral i) >>= peekUtf8
        ty <- c_duckdb_column_type res (fromIntegral i)
        pure (T.pack name, ty)
    accs <- forM meta $ \_ -> newIORef []
    let loop = do
            chunk <- c_duckdb_fetch_chunk res
            unless (chunk == nullPtr) $ do
                n <- fromIntegral <$> c_duckdb_data_chunk_get_size chunk
                flip finally (alloca $ \p -> pokeElemOff p 0 chunk >> c_duckdb_destroy_data_chunk p) $
                    forM_ (zip3 [0 ..] meta accs) $ \(i, (name, ty), acc) -> do
                        vec <- c_duckdb_data_chunk_get_vector chunk i
                        part <- readVector name ty vec n
                        modifyIORef' acc (part :)
                when (n > 0) loop
    loop
    forM (zip meta accs) $ \((name, ty), acc) -> do
        parts <- reverse <$> readIORef acc
        col <- case parts of
            [] -> emptyOf name ty
            _ -> pure (concatCols parts)
        pure (name, col)

emptyOf :: Text -> DuckDBType -> IO Column
emptyOf name ty = readVector name ty nullPtr 0

concatCols :: [Column] -> Column
concatCols parts = case parts of
    (CInt _ : _) -> CInt (U.concat [v | CInt v <- parts])
    (CFloat _ : _) -> CFloat (U.concat [v | CFloat v <- parts])
    (CBool _ : _) -> CBool (U.concat [v | CBool v <- parts])
    (CText _ : _) -> CText (V.concat [v | CText v <- parts])
    (CDate _ : _) -> CDate (U.concat [v | CDate v <- parts])
    (CTime _ : _) -> CTime (U.concat [v | CTime v <- parts])
    [] -> CInt U.empty

-- | Copy one chunk's vector into a column, turning SQL NULL into the type's null.
readVector :: Text -> DuckDBType -> DuckDBVector -> Int -> IO Column
readVector name ty vec n = do
    (dat, validity) <-
        if n == 0
            then pure (nullPtr, nullPtr)
            else (,) <$> c_duckdb_vector_get_data vec <*> c_duckdb_vector_get_validity vec
    let valid :: Int -> IO Bool
        valid i
            | validity == nullPtr = pure True
            | otherwise = do
                w <- peekElemOff validity (i `div` 64) :: IO Word64
                pure (testBit w (i `mod` 64))
        fixed :: forall a b. (Storable a, U.Unbox b) => (a -> b) -> b -> IO (U.Vector b)
        fixed f nul = U.generateM n $ \i -> do
            ok <- valid i
            if ok then f <$> peekElemOff (castPtr dat) i else pure nul
        ints :: forall a. (Storable a, Integral a) => a -> IO Column
        ints _ = CInt <$> fixed (fromIntegral :: a -> Int64) minBound
    case ty of
        DuckDBTypeBigInt -> ints (0 :: Int64)
        DuckDBTypeInteger -> ints (0 :: Int32)
        DuckDBTypeSmallInt -> ints (0 :: Int16)
        DuckDBTypeTinyInt -> ints (0 :: Int8)
        DuckDBTypeUInteger -> ints (0 :: Word32)
        DuckDBTypeUSmallInt -> ints (0 :: Word16)
        DuckDBTypeUTinyInt -> ints (0 :: Word8)
        DuckDBTypeDouble -> CFloat <$> fixed (id :: Double -> Double) (0 / 0)
        DuckDBTypeFloat -> CFloat <$> fixed (realToFrac :: Float -> Double) (0 / 0)
        DuckDBTypeBoolean -> CBool <$> fixed ((/= 0) :: Word8 -> Bool) False
        DuckDBTypeDate -> CDate <$> fixed (id :: Int32 -> Int32) minBound
        DuckDBTypeTime -> CTime <$> fixed ((\us -> fromIntegral (us `div` 1000)) :: Int64 -> Int32) minBound
        DuckDBTypeVarchar ->
            CText
                <$> V.generateM
                    n
                    ( \i -> do
                        ok <- valid i
                        if ok then readString (dat `plusPtr` (i * 16)) else pure T.empty
                    )
        _ -> throwIO (SqlError ("column " <> name <> " has a type the language does not have"))

{- | DuckDB's 16-byte string: a length, then 12 inline bytes or a 4-byte
prefix and a pointer.
-}
readString :: Ptr () -> IO Text
readString p = do
    len <- peekByteOff p 0 :: IO Word32
    if len <= 12
        then TF.fromPtr (castPtr p `plusPtr` 4) (fromIntegral len)
        else do
            q <- peekByteOff p 8 :: IO (Ptr Word8)
            TF.fromPtr q (fromIntegral len)

-- | Append every row of a table to an existing SQL table with matching columns.
appendTable :: Db -> Text -> Table -> IO ()
appendTable (Db _ conn) name (Table cols) = do
    cap <- fromIntegral <$> c_duckdb_vector_size
    let total = case cols of [] -> 0; ((_, c) : _) -> lenOf c
    types <- forM cols $ \(_, c) -> c_duckdb_create_logical_type (sqlType c)
    flip finally (forM_ types $ \t -> alloca $ \p -> pokeElemOff p 0 t >> c_duckdb_destroy_logical_type p)
        $ bracket
            ( withText name $ \cname -> alloca $ \ap -> do
                st <- c_duckdb_appender_create conn nullPtr cname ap
                a <- peek ap
                when (st /= DuckDBSuccess) $ throwIO (SqlError ("could not open table " <> name <> " for writing"))
                pure a
            )
            (\a -> alloca $ \p -> pokeElemOff p 0 a >> c_duckdb_appender_destroy p)
        $ \app -> do
            chunk <- withArrayLen types $ \k arr -> c_duckdb_create_data_chunk arr (fromIntegral k)
            flip finally (alloca $ \p -> pokeElemOff p 0 chunk >> c_duckdb_destroy_data_chunk p) $ do
                let go from = when (from < total) $ do
                        let n = min cap (total - from)
                        c_duckdb_data_chunk_reset chunk
                        forM_ (zip [0 ..] cols) $ \(ci, (_, c)) -> do
                            vec <- c_duckdb_data_chunk_get_vector chunk ci
                            writeVector vec c from n
                        c_duckdb_data_chunk_set_size chunk (fromIntegral n)
                        st <- c_duckdb_append_data_chunk app chunk
                        when (st /= DuckDBSuccess) $ throwIO (SqlError ("could not write to table " <> name))
                        go (from + n)
                go 0
                st <- c_duckdb_appender_flush app
                when (st /= DuckDBSuccess) $ throwIO (SqlError ("could not finish writing table " <> name))
  where
    lenOf = \case
        CInt v -> U.length v
        CFloat v -> U.length v
        CBool v -> U.length v
        CText v -> V.length v
        CDate v -> U.length v
        CTime v -> U.length v

sqlType :: Column -> DuckDBType
sqlType = \case
    CInt _ -> DuckDBTypeBigInt
    CFloat _ -> DuckDBTypeDouble
    CBool _ -> DuckDBTypeBoolean
    CText _ -> DuckDBTypeVarchar
    CDate _ -> DuckDBTypeDate
    CTime _ -> DuckDBTypeTime

-- | Fill one chunk vector from a slice of a column; the type's null becomes SQL NULL.
writeVector :: DuckDBVector -> Column -> Int -> Int -> IO ()
writeVector vec col from n = do
    dat <- c_duckdb_vector_get_data vec
    let setNull i = do
            c_duckdb_vector_ensure_validity_writable vec
            v <- c_duckdb_vector_get_validity vec
            c_duckdb_validity_set_row_invalid v (fromIntegral i)
        fixed :: forall a b. (U.Unbox a, Storable b) => U.Vector a -> (a -> b) -> (a -> Bool) -> IO ()
        fixed v f isNull = forM_ [0 .. n - 1] $ \i -> do
            let x = U.unsafeIndex v (from + i)
            pokeElemOff (castPtr dat) i (f x)
            when (isNull x) (setNull i)
    case col of
        CInt v -> fixed v id (== minBound)
        CFloat v -> fixed v id isNaN
        CBool v -> fixed v (\b -> if b then 1 else 0 :: Word8) (const False)
        CDate v -> fixed v id (== minBound)
        CTime v -> fixed v (\ms -> fromIntegral ms * 1000 :: Int64) (== minBound)
        CText v -> forM_ [0 .. n - 1] $ \i -> do
            let t = V.unsafeIndex v (from + i)
            if T.null t
                then setNull i
                else BSU.unsafeUseAsCStringLen (TE.encodeUtf8 t) $ \(cs, len) ->
                    c_duckdb_vector_assign_string_element_len vec (fromIntegral i) cs (fromIntegral len)
