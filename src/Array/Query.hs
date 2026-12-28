{- | @select@ and @update@: plan first, then run.

The plan decides what the store does and what the evaluator does. Only the
columns a query mentions are read, and the leading @where@ clauses that
compare a stored column with a constant are applied by the store while it
scans. Grouping and every column expression run in the evaluator.
-}
module Array.Query (
    Plan (..),
    planQuery,
    renderPlan,
    runQueryHook,
) where

import Array.Error
import Array.Eval
import Array.Prim
import Array.Store.Api
import Array.Syntax
import Array.Value
import Control.Monad (foldM, forM, unless, when)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (catchE, throwE)
import Control.Monad.Trans.State.Strict (get, put)
import Data.List (mapAccumL, nub)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Set qualified as S
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U

data Plan = Plan
    { planTable :: Maybe Text
    -- ^ the stored table scanned, when @from@ names one
    , planColumns :: [Text]
    , planPushed :: [Pushed]
    , planResidual :: [Expr]
    , planBy :: [Expr]
    , planGroup :: Maybe ([GroupKey], [GroupAgg])
    }

{- | Plan a query against a stored table's columns, or against a value
already in memory (@Nothing@), where nothing can be handed to the store.
-}
planQuery :: Maybe (Text, [(Text, ColType)]) -> Query -> Plan
planQuery source q = case source of
    Nothing -> Plan Nothing [] [] (qWhere q) (map snd (qBy q)) Nothing
    Just (name, schema) ->
        let (pushed, residual) = case qKind q of
                Select -> leading schema (qWhere q)
                Update -> ([], qWhere q) -- every row is kept, so nothing may be filtered away
            mentioned = queryNames q{qFrom = ELit (VInt 0)}
            wanted = [c | (c, _) <- schema, c `elem` mentioned]
            everything = map fst schema
            columns
                | qKind q == Update || (null (qCols q) && null (qBy q)) = everything
                | null wanted = take 1 everything
                | otherwise = wanted
         in Plan (Just name) columns pushed residual (map snd (qBy q)) (groupPlan schema q residual)

{- | The subset of a @select@ the store can group and aggregate itself: all
where clauses pushed as filters, bare-column keys, and every value column a
supported aggregate of one column. Output names follow the evaluator's
numbering of repeated names. Anything else stays in the evaluator.
-}
groupPlan :: [(Text, ColType)] -> Query -> [Expr] -> Maybe ([GroupKey], [GroupAgg])
groupPlan schema q residual
    | qKind q /= Select || not (null residual) || null (qCols q) = Nothing
    | otherwise = do
        keyCols <- mapM keyOf (qBy q)
        aggSpecs <- mapM aggOf (qCols q)
        let names = distinctNames (map (nameFor cols) (qBy q <> qCols q))
            (keyNames, aggNames) = splitAt (length keyCols) names
        pure
            ( zipWith GroupKey keyNames keyCols
            , zipWith (\n (c, op) -> GroupAgg n c op) aggNames aggSpecs
            )
  where
    cols = map fst schema
    keyOf (_, e) = case e of
        EVar c | c `elem` cols -> Just c
        _ -> Nothing
    aggOf (_, e) = case e of
        EMonad (EVar verb) (EVar c) -> do
            op <- aggOp verb
            ty <- lookup c schema
            if supportsAgg op ty then Just (c, op) else Nothing
        _ -> Nothing
    aggOp = \case
        "sum" -> Just AggSum
        "avg" -> Just AggAvg
        "min" -> Just AggMin
        "max" -> Just AggMax
        "count" -> Just AggCount
        "#" -> Just AggCount
        _ -> Nothing

-- | The longest leading run of clauses the store can apply.
leading :: [(Text, ColType)] -> [Expr] -> ([Pushed], [Expr])
leading schema = go
  where
    go (c : rest) | Just p <- pushable c = let (ps, rs) = go rest in (p : ps, rs)
    go rest = ([], rest)
    pushable = \case
        EDyad (EVar col) (EVar op) (ELit k) -> cmpFromSymbol op >>= check col k
        EDyad (ELit k) (EVar op) (EVar col) -> cmpFromSymbol op >>= check col k . flipCmp
        _ -> Nothing
    check col k op = do
        ty <- lookup col schema
        let fits = case (ty, k) of
                (TInt, VInt _) -> True
                (TFloat, VInt _) -> True
                (TFloat, VFloat _) -> True
                (TDate, VDate _) -> True
                (TTime, VTime _) -> True
                (TText, VText _) -> op == OpEq || op == OpNe
                _ -> False
        if fits && not (isNullAtom k) then Just (Pushed col op k) else Nothing

renderPlan :: Plan -> Text
renderPlan p =
    T.intercalate "\n" $
        [ maybe "use a table already in memory" ("scan " <>) (planTable p)
        , "  columns: " <> (if null (planColumns p) then "all" else T.intercalate ", " (planColumns p))
        , "  in DuckDB: " <> orNone [pCol x <> " " <> cmpSymbol (pOp x) <> " " <> renderValue (pConst x) | x <- planPushed p]
        , "  in Haskell: " <> orNone (map renderExpr (planResidual p))
        ]
            <> ["  group by: " <> T.intercalate ", " (map renderExpr (planBy p)) | not (null (planBy p))]
            <> case planGroup p of
                Nothing -> []
                Just (_, aggs) -> ["  group in DuckDB: " <> T.intercalate ", " (map renderAgg aggs)]
  where
    orNone xs = if null xs then "(none)" else T.intercalate ", " xs
    renderAgg a = aggName (gaOp a) <> "(" <> gaColumn a <> ") as " <> gaName a
    aggName = \case
        AggSum -> "sum"
        AggAvg -> "avg"
        AggMin -> "min"
        AggMax -> "max"
        AggCount -> "count"

-- Running -------------------------------------------------------------------

runQueryHook :: Ctx -> Bool -> Query -> Eval Value
runQueryHook traced explain q = do
    -- a query's inner workings are not steps of the expression around it
    let ctx = traced{ctxTrace = Nothing}
    env <- get
    let store = ctxStore ctx
    stored <- case qFrom q of
        EVar name | not (M.member name env) -> fmap (name,) <$> liftStore (storeSchema store name)
        _ -> pure Nothing
    let plan = planQuery stored q
    if explain
        then pure (VText (renderPlan plan))
        else case (planTable plan, planGroup plan) of
            (Just name, Just (keys, aggs)) -> do
                grouped <- liftStore (storeGroup store name (planPushed plan) keys aggs)
                -- the store already grouped, so guard the output size, not the input rows
                let Table cs = grouped
                    width = sum [if colType c == TText then 8 else 1 | (_, c) <- cs]
                    rows = tableRows grouped
                when (rows * width > cellLimit) $
                    lift . throwE . err LimitErr $
                        "this grouped result has "
                            <> T.pack (show rows)
                            <> " rows; narrow it with a where the store can apply (see explain)"
                pure (VTable grouped)
            _ -> do
                table <- case planTable plan of
                    Just name -> do
                        rows <- liftStore (storeCount store name (planPushed plan))
                        when (rows * scanWeight (maybe [] snd stored) (planColumns plan) > cellLimit) $
                            lift . throwE . err LimitErr $
                                "this would read "
                                    <> T.pack (show rows)
                                    <> " rows of "
                                    <> T.pack (show (length (planColumns plan)))
                                    <> " columns from "
                                    <> name
                                    <> "; narrow it with a where the store can apply (see explain)"
                        liftStore (storeScan store name (planColumns plan) (planPushed plan))
                    Nothing ->
                        eval ctx (qFrom q) >>= \case
                            VTable t -> pure t
                            v -> liftR (bad TypeErr "from" ("needs a table, not a " <> typeName v))
                case qKind q of
                    Select -> do
                        rows <- whereRows ctx table (planResidual plan)
                        VTable <$> select ctx q (tableGather table rows)
                    Update -> do
                        rows <- whereRows ctx table (planResidual plan)
                        VTable <$> update ctx q table rows

{- | Evaluate with a table's columns bound by name. Columns win over session
names; nothing assigned inside survives.
-}
withColumns :: Table -> Eval a -> Eval a
withColumns (Table cs) act = do
    saved <- get
    put (M.union (M.fromList [(n, VVec c) | (n, c) <- cs]) saved)
    r <- act
    put saved
    pure r

{- | The rows passing every clause; each clause sees only the rows the
previous one kept.
-}
whereRows :: Ctx -> Table -> [Expr] -> Eval (U.Vector Int)
whereRows ctx table = foldM narrow (U.enumFromN 0 (tableRows table))
  where
    narrow rows clause = do
        let sub = tableGather table rows
        v <- withColumns sub (eval ctx clause)
        case v of
            VVec (CBool keep) | U.length keep == U.length rows -> pure (U.ifilter (\i _ -> keep U.! i) rows)
            VBool True -> pure rows
            VBool False -> pure U.empty
            _ -> liftR (bad TypeErr "where" ("a clause must give a boolean for each row, not a " <> typeName v))

{- | The name a column gets: the one given, else the leftmost column the
expression mentions, else @x@.
-}
columnName :: Table -> (Maybe Text, Expr) -> Text
columnName t = nameFor (tableCols t)

nameFor :: [Text] -> (Maybe Text, Expr) -> Text
nameFor cols (given, e) = fromMaybe (case filter (`elem` cols) (exprNames e) of (c : _) -> c; [] -> "x") given

{- | Make names distinct by numbering repeats: @price, price1, price2@.
A suffixed name already present in the list is skipped, so @x, x1, x@
becomes @x, x1, x2@ rather than two @x1@ columns.
-}
distinctNames :: [Text] -> [Text]
distinctNames names = snd (mapAccumL unique S.empty names)
  where
    unique used n
        | not (S.member n used) = (S.insert n used, n)
        | otherwise = pick 1
      where
        pick :: Int -> (S.Set Text, Text)
        pick k =
            let candidate = n <> T.pack (show k)
             in if S.member candidate used then pick (k + 1) else (S.insert candidate used, candidate)

select :: Ctx -> Query -> Table -> Eval Table
select ctx q table
    | null (qCols q) && null (qBy q) = pure table
    | null (qBy q) = do
        vals <- forM (qCols q) (\(_, e) -> withColumns table (eval ctx e))
        let names = distinctNames (map (columnName table) (qCols q))
            lens = [colLen c | VVec c <- vals]
            n = case lens of [] -> 1; (l : _) -> l
        unless (all (== n) lens) (liftR (bad LengthErr "select" "the columns differ in length"))
        cols <- forM vals $ \case
            VVec c -> pure c
            v | isAtom v, not (isFun v) -> pure (colReplicate n v)
            v -> liftR (bad RankErr "select" ("a column cannot be a " <> typeName v))
        liftR (mkTable (zip names cols))
    | otherwise = do
        keyVals <- forM (qBy q) $ \(_, e) ->
            withColumns table (eval ctx e) >>= \case
                VVec c | colLen c == tableRows table -> pure c
                v | isAtom v, not (isFun v) -> pure (colReplicate (tableRows table) v)
                v -> liftR (bad RankErr "by" ("a key must give one value for each row, not a " <> typeName v))
        let (ids, firsts) = foldl1 combineIds (map groupIds keyVals)
            ngroups = U.length firsts
            groups = groupIndices ngroups ids
            keysAtFirst = map (`colGather` firsts) keyVals
            -- ascending by key: stable sorts from the last key to the first
            order = foldr (\k perm -> U.backpermute perm (sortIndices True (colGather k perm))) (U.enumFromN 0 ngroups) keysAtFirst
            keyNames = map (columnName table) (qBy q)
            valueExprs
                | null (qCols q) = [(Just c, EMonad (EVar "last") (EVar c)) | c <- tableCols table, c `notElem` keyNames]
                | otherwise = qCols q
            needed = nub (concatMap (exprNames . snd) valueExprs)
            Table allCols = table
            slim = Table [(n, c) | (n, c) <- allCols, n `elem` needed]
        perGroup <- forM (U.toList order) $ \g ->
            withColumns (tableGather slim (groups V.! g)) $
                forM valueExprs $ \(_, e) ->
                    eval ctx e >>= \v ->
                        if isAtom v && not (isFun v)
                            then pure v
                            else liftR (bad RankErr "select" (renderExpr e <> " gives a " <> typeName v <> " for a group; use an aggregate such as sum or first"))
        valueCols <-
            if ngroups == 0
                then forM valueExprs (emptyColumn ctx slim . snd)
                else forM (zip [0 ..] valueExprs) $ \(i, (_, e)) ->
                    maybe (liftR (bad TypeErr "select" (renderExpr e <> " gives different types for different groups"))) pure (fromItems (map (!! i) perGroup))
        let names = distinctNames (keyNames <> map (columnName table) valueExprs)
        liftR (mkTable (zip names (map (`colGather` order) keysAtFirst <> valueCols)))

isFun :: Value -> Bool
isFun = \case VFun _ -> True; _ -> False

-- | The type an aggregate would give, found by running it on no rows.
emptyColumn :: Ctx -> Table -> Expr -> Eval Column
emptyColumn ctx table e = do
    saved <- get
    r <- lift (catchE (Right <$> runOn saved) (pure . Left))
    put saved
    pure $ case r of
        Right v | isAtom v, not (isFun v) -> colReplicate 0 v
        _ -> CInt U.empty
  where
    runOn saved = do
        (v, _) <- runEvalFrom saved (withColumns table (eval ctx e))
        pure v

update :: Ctx -> Query -> Table -> U.Vector Int -> Eval Table
update ctx q table@(Table original) rows = do
    let sub = tableGather table rows
        n = tableRows table
    foldM (apply sub n) (Table original) (qCols q)
  where
    apply sub n (Table cs) col@(_, e) = do
        let name = columnName table col
        v <- withColumns sub (eval ctx e)
        new <- case v of
            VVec c | colLen c == U.length rows -> pure c
            _ | isAtom v, not (isFun v) -> pure (colReplicate (U.length rows) v)
            _ -> liftR (bad LengthErr "update" (name <> " must give one value for each row it changes"))
        let whole = U.length rows == n
            base = fromMaybe (colGather new (U.replicate n (-1))) (lookup name cs)
        merged <- if whole then pure new else maybe (liftR (bad TypeErr "update" (name <> " would change type"))) pure (scatter base rows new)
        pure . Table $
            if name `elem` map fst cs
                then [(c, if c == name then merged else x) | (c, x) <- cs]
                else cs <> [(name, merged)]

-- | A column with some rows replaced.
scatter :: Column -> U.Vector Int -> Column -> Maybe Column
scatter base rows new = case (base, new) of
    (CInt b, CInt x) -> Just (CInt (U.update_ b rows x))
    (CFloat b, CFloat x) -> Just (CFloat (U.update_ b rows x))
    (CFloat b, CInt x) -> Just (CFloat (U.update_ b rows (U.map (\i -> if i == nullInt then nullFloat else fromIntegral i) x)))
    (CInt b, CFloat x) -> Just (CFloat (U.update_ (U.map (\i -> if i == nullInt then nullFloat else fromIntegral i) b) rows x))
    (CBool b, CBool x) -> Just (CBool (U.update_ b rows x))
    (CText b, CText x) -> Just (CText (V.update_ b (V.convert rows) x))
    (CDate b, CDate x) -> Just (CDate (U.update_ b rows x))
    (CTime b, CTime x) -> Just (CTime (U.update_ b rows x))
    _ -> Nothing
