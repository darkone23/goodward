{- | Storage in a DuckDB file.

Values never travel inside SQL text: constants are bound parameters and
identifiers are quoted. Columns are cast to the six types the language has
as they are read.
-}
module Array.Store.DuckDB (
    StoreHandle,
    openStore,
    closeStore,
    duckStore,
    runSql,
    queryTable,
    interruptStore,
    Param (..),
) where

import Array.Error
import Array.Eval (cellLimit, scanWeight)
import Array.Store.Api
import Array.Store.Names (checkTableName)
import Array.Store.Raw
import Array.Value
import Control.Exception (onException)
import Data.Char (toLower)
import Data.Maybe (isNothing, mapMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import System.Directory (createDirectoryIfMissing, doesFileExist)
import System.FilePath (dropExtension, takeDirectory, takeExtension)

newtype StoreHandle = StoreHandle Db

{- | Open the database file, creating it and its directory if needed.
@":memory:"@ gives a database that is never written to disk.
-}
openStore :: FilePath -> IO StoreHandle
openStore path = do
    if path == ":memory:" then pure () else createDirectoryIfMissing True (takeDirectory path)
    StoreHandle <$> openDb path

closeStore :: StoreHandle -> IO ()
closeStore (StoreHandle db) = closeDb db

-- | Stop the statement the store is running, if any.
interruptStore :: StoreHandle -> IO ()
interruptStore (StoreHandle db) = interruptDb db

runSql :: StoreHandle -> Text -> [Param] -> IO ()
runSql (StoreHandle db) = exec db

{- | A whole query result as a table. For results whose columns are already
of the language's types.
-}
queryTable :: StoreHandle -> Text -> [Param] -> IO Table
queryTable (StoreHandle db) sql params = Table <$> queryCols db sql params

quote :: Text -> Text
quote name = "\"" <> T.replace "\"" "\"\"" name <> "\""

-- | The language's type for a DuckDB type name, if it has one.
typeFor :: Text -> Maybe ColType
typeFor raw
    | t `elem` ["BIGINT", "INTEGER", "SMALLINT", "TINYINT", "UINTEGER", "USMALLINT", "UTINYINT"] = Just TInt
    | t `elem` ["DOUBLE", "FLOAT"] || "DECIMAL" `T.isPrefixOf` t = Just TFloat
    | t == "BOOLEAN" = Just TBool
    | t == "VARCHAR" = Just TText
    | t == "DATE" = Just TDate
    | t == "TIME" = Just TTime
    | otherwise = Nothing
  where
    t = T.toUpper raw

-- | A column as SQL that yields exactly the language's type.
castExpr :: (Text, ColType) -> Text
castExpr (name, ty) = case ty of
    TInt -> "CAST(" <> quote name <> " AS BIGINT)"
    TFloat -> "CAST(" <> quote name <> " AS DOUBLE)"
    _ -> quote name

castTo :: (Text, ColType) -> Text
castTo (name, ty) = castExpr (name, ty) <> " AS " <> quote name

sqlTypeName :: ColType -> Text
sqlTypeName = \case
    TInt -> "BIGINT"
    TFloat -> "DOUBLE"
    TBool -> "BOOLEAN"
    TText -> "VARCHAR"
    TDate -> "DATE"
    TTime -> "TIME"

{- | A filter as SQL and its bound constant. The extra conditions keep SQL's
answer the same as the language's where a file holds an empty text or a
NaN, which the language reads as null.
-}
pushedSql :: [(Text, ColType)] -> Pushed -> Maybe (Text, Param)
pushedSql schema (Pushed name op k) = do
    ty <- lookup name schema
    param <- case (ty, k) of
        (TInt, VInt n) -> Just (PInt n)
        (TFloat, VInt n) -> Just (PFloat (fromIntegral n))
        (TFloat, VFloat d) -> Just (PFloat d)
        (TText, VText t) -> Just (PText t)
        (TDate, VDate d) -> Just (PDate d)
        (TTime, VTime t) -> Just (PTime t)
        _ -> Nothing
    let guard' = case ty of
            TText -> " AND " <> quote name <> " <> ''"
            TFloat -> " AND NOT isnan(CAST(" <> quote name <> " AS DOUBLE))"
            _ -> ""
    pure ("(" <> quote name <> " " <> cmpSymbol op <> " ?" <> guard' <> ")", param)

whereSql :: [(Text, ColType)] -> [Pushed] -> (Text, [Param])
whereSql schema ps = case mapMaybe (pushedSql schema) ps of
    [] -> ("", [])
    xs -> (" WHERE " <> T.intercalate " AND " (map fst xs), map snd xs)

textColumn :: Text -> Table -> [Text]
textColumn name (Table cs) = case lookup name cs of
    Just (CText v) -> V.toList v
    _ -> []

schemaOf :: StoreHandle -> Text -> IO (Maybe [(Text, ColType)])
schemaOf h name = do
    t <-
        queryTable
            h
            "SELECT column_name, data_type FROM information_schema.columns WHERE table_schema = 'main' AND table_name = ? ORDER BY ordinal_position"
            [PText name]
    let cols = zip (textColumn "column_name" t) (textColumn "data_type" t)
    pure $ case cols of
        [] -> Nothing
        _ -> Just [(c, ty) | (c, raw) <- cols, Just ty <- [typeFor raw]]

duckStore :: StoreHandle -> StoreApi
duckStore h@(StoreHandle db) =
    StoreApi
        { storeTables = do
            t <- queryTable h "SELECT table_name FROM information_schema.tables WHERE table_schema = 'main' ORDER BY table_name" []
            pure (filter (not . T.isPrefixOf "_") (textColumn "table_name" t))
        , storeSchema = schemaOf h
        , storeCount = \name ps ->
            schemaOf h name >>= \case
                Nothing -> pure 0
                Just schema -> do
                    let (cond, params) = whereSql schema ps
                    Table cs <- queryTable h ("SELECT count(*) AS n FROM " <> quote name <> cond) params
                    pure $ case cs of
                        [(_, CInt v)] | not (U.null v) -> fromIntegral (U.head v)
                        _ -> 0
        , storeScan = \name wanted ps ->
            schemaOf h name >>= \case
                Nothing -> pure (Table [])
                Just schema -> do
                    let (cond, params) = whereSql schema ps
                        cols = [(c, ty) | c <- wanted, Just ty <- [lookup c schema]]
                    if null cols
                        then pure (Table [])
                        else queryTable h ("SELECT " <> T.intercalate ", " (map castTo cols) <> " FROM " <> quote name <> cond) params
        , storeGroup = \name ps keys aggs ->
            schemaOf h name >>= \case
                Nothing -> pure (Table [])
                Just schema -> do
                    let (cond, params) = whereSql schema ps
                        keyExprs = mapM (keySql schema) keys
                        aggExprs = mapM (aggSql schema) aggs
                    case (keyExprs, aggExprs) of
                        (Just keys', Just aggs') -> do
                            let selects = keys' <> aggs'
                                nkeys = length keys'
                                groupBy =
                                    if nkeys == 0
                                        then ""
                                        else " GROUP BY " <> T.intercalate ", " (map (T.pack . show) [1 .. nkeys])
                                orderBy =
                                    if nkeys == 0
                                        then ""
                                        else " ORDER BY " <> T.intercalate ", " [T.pack (show i) <> " ASC NULLS FIRST" | i <- [1 .. nkeys]]
                            queryTable h ("SELECT " <> T.intercalate ", " selects <> " FROM " <> quote name <> cond <> groupBy <> orderBy) params
                        _ -> pure (Table [])
        , storeSave = \name table@(Table cs) -> case checkTableName name of
            Left e -> pure (Left e)
            Right ()
                | null cs -> pure (Left (err TypeErr "a table with no columns cannot be saved"))
                | otherwise -> do
                    let defs = T.intercalate ", " [quote c <> " " <> sqlTypeName (colType col) | (c, col) <- cs]
                    exec db "BEGIN TRANSACTION" []
                    ( do
                            exec db ("CREATE OR REPLACE TABLE " <> quote name <> " (" <> defs <> ")") []
                            appendTable db name table
                            exec db "COMMIT" []
                        )
                        `onException` exec db "ROLLBACK" []
                    pure (Right ())
        , storeDrop = \name -> case checkTableName name of
            Left e -> pure (Left e)
            Right () ->
                schemaOf h name >>= \case
                    Nothing -> pure (Left (err NameErr (name <> " is not a stored table")))
                    Just _ -> Right <$> exec db ("DROP TABLE " <> quote name) []
        , storeLoadFile = loadFile h
        }

{- | A value as the evaluator reads it: SQL NULL, empty text, NaN floats and
null bools are all the language's null for that type.
-}
normCol :: Text -> ColType -> Text
normCol col ty = case ty of
    TText -> "NULLIF(" <> quote col <> ", '')"
    TFloat -> "(CASE WHEN isnan(CAST(" <> quote col <> " AS DOUBLE)) THEN NULL ELSE CAST(" <> quote col <> " AS DOUBLE) END)"
    TBool -> "COALESCE(" <> quote col <> ", FALSE)"
    _ -> quote col

keySql :: [(Text, ColType)] -> GroupKey -> Maybe Text
keySql schema (GroupKey out col) = do
    ty <- lookup col schema
    let expr = case ty of
            TInt -> "CAST(" <> quote col <> " AS BIGINT)"
            TFloat -> "CAST(" <> normCol col ty <> " AS DOUBLE)"
            _ -> normCol col ty
    pure (expr <> " AS " <> quote out)

{- | One aggregate as SQL, cast to the type the evaluator's aggregate gives,
and coalesced where the language's empty/all-null sum is zero.
-}
aggSql :: [(Text, ColType)] -> GroupAgg -> Maybe Text
aggSql schema (GroupAgg out col op) = do
    ty <- lookup col schema
    if supportsAgg op ty
        then Just (expr ty <> " AS " <> quote out)
        else Nothing
  where
    qcol = quote col
    vcol = normCol col
    expr ty = case op of
        AggCount -> "CAST(COUNT(*) AS BIGINT)"
        -- shortcut: an overflowing BIGINT SUM fails in DuckDB rather than wrapping like Int64 sum
        AggSum -> case ty of
            TInt -> "CAST(COALESCE(SUM(" <> qcol <> "), 0) AS BIGINT)"
            TFloat -> "CAST(COALESCE(SUM(" <> vcol ty <> "), 0.0) AS DOUBLE)"
            _ -> "CAST(COUNT(*) FILTER (WHERE " <> vcol ty <> ") AS BIGINT)"
        AggAvg -> case ty of
            TFloat -> "CAST(AVG(" <> vcol ty <> ") AS DOUBLE)"
            TBool -> "CAST(AVG(CAST(" <> vcol ty <> " AS DOUBLE)) AS DOUBLE)"
            _ -> "CAST(AVG(CAST(" <> qcol <> " AS DOUBLE)) AS DOUBLE)"
        AggMin -> "CAST(MIN(" <> vcol ty <> ") AS " <> sqlTypeName ty <> ")"
        AggMax -> "CAST(MAX(" <> vcol ty <> ") AS " <> sqlTypeName ty <> ")"

{- | Read one local Parquet or CSV file as a table. A column of a type the
language lacks fails the load; nothing is converted or dropped quietly.
-}
loadFile :: StoreHandle -> FilePath -> IO (Either EvalError Table)
loadFile h path
    | any (`T.isInfixOf` T.pack path) ["://", "*", "?", "["] = pure (Left (err NameErr "load takes one local file"))
    | otherwise = case reader of
        Nothing -> pure (Left (err NameErr "load reads .parquet, .csv and .tsv files (optionally .gz)"))
        Just fn -> do
            exists <- doesFileExist path
            if not exists
                then pure (Left (err NameErr ("no file at " <> T.pack path)))
                else do
                    let source = fn <> "(?)"
                    described <- queryTable h ("DESCRIBE SELECT * FROM " <> source) [PText (T.pack path)]
                    let cols = zip (textColumn "column_name" described) (textColumn "column_type" described)
                    case [(c, raw) | (c, raw) <- cols, isNothing (typeFor raw)] of
                        ((c, raw) : _) -> pure (Left (err TypeErr ("column " <> c <> " has type " <> raw <> ", which the language does not have")))
                        [] -> do
                            let typed = [(c, ty) | (c, raw) <- cols, Just ty <- [typeFor raw]]
                            Table counted <- queryTable h ("SELECT count(*) AS n FROM " <> source) [PText (T.pack path)]
                            let rows = case counted of [(_, CInt v)] | not (U.null v) -> fromIntegral (U.head v); _ -> 0 :: Int
                            if rows * scanWeight typed (map fst typed) > cellLimit
                                then pure (Left (err LimitErr ("this file has " <> T.pack (show rows) <> " rows, too many to read whole; filter it down first")))
                                else Right <$> queryTable h ("SELECT " <> T.intercalate ", " (map castTo typed) <> " FROM " <> source) [PText (T.pack path)]
  where
    ext p = map toLower (takeExtension p)
    inner = if ext path == ".gz" then ext (dropExtension path) else ext path
    reader :: Maybe Text
    reader = case inner of
        ".parquet" -> Just "read_parquet"
        ".csv" -> Just "read_csv"
        ".tsv" -> Just "read_csv"
        _ -> Nothing
