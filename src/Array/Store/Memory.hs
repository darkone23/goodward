-- | Storage held in memory, for tests and for comparing against DuckDB.
module Array.Store.Memory (
    memoryStore,
    applyPushed,
) where

import Array.Error
import Array.Prim (Prim (..), cmpCols, combineIds, groupIds, groupIndices, prims, sortIndices, tableGather)
import Array.Store.Api
import Array.Store.Names (checkTableName)
import Array.Value
import Data.Either (fromRight)
import Data.IORef
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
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

{- | The evaluator's own grouping and aggregates, so this path agrees with
the SQL store by construction.
-}
groupTable :: Table -> [GroupKey] -> [GroupAgg] -> Table
groupTable (Table cs) keys aggs = case keys of
    [] -> Table [(gaName a, colReplicate 1 (aggValue (gaOp a) (source (gaColumn a)))) | a <- aggs]
    _ ->
        let keyCols = [fromMaybe (CInt U.empty) (lookup (gkColumn k) cs) | k <- keys]
            (ids, firsts) = foldl1 combineIds (map groupIds keyCols)
            ngroups = U.length firsts
            groups = groupIndices ngroups ids
            keysAtFirst = map (`colGather` firsts) keyCols
            order = foldr (\k perm -> U.backpermute perm (sortIndices True (colGather k perm))) (U.enumFromN 0 ngroups) keysAtFirst
            keyOut = zip (map gkName keys) (map (`colGather` order) keysAtFirst)
            aggCol (GroupAgg name col op) = (name, aggOut op col)
            aggOut op col = case lookup col cs of
                Nothing -> CInt U.empty
                Just src
                    | ngroups == 0 -> colReplicate 0 (aggValue op (colSlice 0 0 src))
                    | otherwise ->
                        fromMaybe (CInt U.empty) (fromItems [aggValue op (colGather src (groups V.! g)) | g <- U.toList order])
         in Table (keyOut <> map aggCol aggs)
  where
    source col = fromMaybe (CInt U.empty) (lookup col cs)

aggValue :: AggOp -> Column -> Value
aggValue AggCount c = VInt (fromIntegral (colLen c))
aggValue op c = case M.lookup (primName op) prims >>= monad of
    Just f -> fromRight (error "unsupported aggregate in the memory store") (f (VVec c))
    Nothing -> error "unsupported aggregate in the memory store"
  where
    primName = \case
        AggSum -> "sum"
        AggAvg -> "avg"
        AggMin -> "min"
        AggMax -> "max"
        AggCount -> "#"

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
        , storeGroup = \name ps keys aggs -> do
            m <- readIORef ref
            pure $ case M.lookup name m of
                Nothing -> Table []
                Just t -> groupTable (applyPushed ps t) keys aggs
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
