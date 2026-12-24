-- | Storage held in memory, for tests and for comparing against DuckDB.
module Array.Store.Memory (
    memoryStore,
    applyPushed,
) where

import Array.Error
import Array.Prim (cmpCols, tableGather)
import Array.Store.Api
import Array.Store.Names (checkTableName)
import Array.Value
import Data.IORef
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector.Unboxed qualified as U

-- | Keep only the rows passing every filter, using the language's own comparison.
applyPushed :: [Pushed] -> Table -> Table
applyPushed ps t@(Table cs) = foldl step t ps
  where
    step acc@(Table cur) (Pushed name op k) = case lookup name cur of
        Nothing -> acc
        Just c -> case cmpCols op c (colReplicate (colLen c) k) of
            Right (CBool keep) -> tableGather acc (U.findIndices id keep)
            _ -> Table [(n, colSlice 0 0 x) | (n, x) <- cs]

memoryStore :: IORef (M.Map Text Table) -> StoreApi
memoryStore ref =
    StoreApi
        { storeTables = filter (\n -> not ("_" `T.isPrefixOf` n)) . M.keys <$> readIORef ref
        , storeSchema = \name -> fmap (\(Table cs) -> [(n, colType c) | (n, c) <- cs]) . M.lookup name <$> readIORef ref
        , storeCount = \name ps -> maybe 0 (tableRows . applyPushed ps) . M.lookup name <$> readIORef ref
        , storeScan = \name wanted ps -> do
            m <- readIORef ref
            pure $ case M.lookup name m of
                Nothing -> Table []
                Just t ->
                    let Table cs = applyPushed ps t
                     in Table [(n, c) | n <- wanted, Just c <- [lookup n cs]]
        , storeSave = \name t -> case checkTableName name of
            Left e -> pure (Left e)
            Right () -> Right <$> modifyIORef' ref (M.insert name t)
        , storeDrop = \name -> do
            m <- readIORef ref
            if M.member name m
                then Right <$> writeIORef ref (M.delete name m)
                else pure (Left (err NameErr (name <> " is not a stored table")))
        , storeLoadFile = \_ -> pure (Left (err StoreErr "this store cannot load files"))
        }
