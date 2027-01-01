{- | The primitives: one table, two meanings per name.

After ksimple: each glyph has a monadic and a dyadic meaning ('monad' and
'dyad', as its @f[]@ and @F[]@); one function builds a result of n items
('build', its @r(n,e)@); and atoms are extended against vectors in exactly
one place ('lift2', the cases of its @Add@). No element-wise verb looks at
whether its arguments are atoms or vectors.
-}
module Array.Prim (
    Prim (..),
    R,
    prims,
    bad,
    build,
    lift1,
    lift2,
    addCols,
    hasDual,
    severR,
    severIO,
    severCount,
    severCounts,
    stripDuals,
    mkDualV,
    cmpCols,
    groupIds,
    groupIndices,
    combineIds,
    transValue,
    gatherValue,
    tableGather,
    indexValue,
    sortIndices,
    vectorLimit,
    chooseValue,
    assertValue,
) where

import Array.Error
import Array.Store.Api
import Array.Value
import Control.Monad (foldM, forM, unless, when, zipWithM)
import Control.Monad.ST (runST)
import Data.HashMap.Strict qualified as HM
import Data.Hashable (Hashable)
import Data.IORef (IORef, atomicModifyIORef', modifyIORef', newIORef, readIORef)
import Data.Int (Int32, Int64)
import Data.List (transpose)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Algorithms.Merge qualified as Merge
import Data.Vector.Unboxed qualified as U
import Data.Vector.Unboxed.Mutable qualified as UM
import Data.Word (Word64)
import GHC.Float (castDoubleToWord64)
import System.IO.Unsafe (unsafePerformIO)
import System.Random.SplitMix (mkSMGen, nextDouble)

type R = Either EvalError

data Prim = Prim
    { monad :: Maybe (Value -> R Value)
    , dyad :: Maybe (Value -> Value -> R Value)
    }

-- | @kind verb: clause@, e.g. @length +: 3 against 2@.
bad :: ErrKind -> Text -> Text -> R a
bad k verb clause = Left (err k (verb <> ": " <> clause))

-- | A vector longer than this is refused.
vectorLimit :: Int
vectorLimit = 50000000

-- | The vector of n items given by f at each index.
build :: (U.Unbox a) => Int -> (Int -> a) -> U.Vector a
build = U.generate

-- Shapes --------------------------------------------------------------------

-- | An atom seen as a one-item column, or a vector.
data Shaped = Atom Column | Vec Column

shape :: Value -> Maybe Shaped
shape v = case v of
    VVec c -> Just (Vec c)
    VDual d -> shape (dPrimal d)
    VInt _ -> one
    VFloat _ -> one
    VBool _ -> one
    VText _ -> one
    VDate _ -> one
    VTime _ -> one
    _ -> Nothing
  where
    one = Just (Atom (colReplicate 1 v))

stretch :: Int -> Column -> Column
stretch n c = colGather c (U.replicate n 0)

{- | Apply a column function to an atom, a vector, or each item of a list or
dictionary.
-}
lift1 :: Text -> (Column -> R Column) -> Value -> R Value
lift1 verb k v = case v of
    VList xs -> mkList <$> mapM (lift1 verb k) (V.toList xs)
    VDict ks vs -> VDict ks <$> lift1 verb k vs
    VDual d -> dual1 verb k d
    _ -> case shape v of
        Just (Atom c) -> (`colIndex` 0) <$> k c
        Just (Vec c) -> VVec <$> k c
        Nothing -> bad TypeErr verb ("no meaning for a " <> typeName v)

{- | Apply a function of two equal-length columns to any pairing of atoms and
vectors; an atom is extended to the other side's length.
-}
lift2 :: Text -> (Column -> Column -> R Column) -> Value -> Value -> R Value
lift2 verb k x y = case (x, y) of
    (VDict kx vx, VDict _ vy) -> VDict kx <$> lift2 verb k vx vy
    (VDict kx vx, _) -> VDict kx <$> lift2 verb k vx y
    (_, VDict ky vy) -> VDict ky <$> lift2 verb k x vy
    _
        | isDualV x || isDualV y -> dual2 verb k x y
    _ -> case (shape x, shape y) of
        (Just (Atom a), Just (Atom b)) -> (`colIndex` 0) <$> k a b
        -- one value against many: the single value is handed over as it is,
        -- and the column function spreads it (see 'bz'), with no copying
        (Just (Atom a), Just (Vec b)) -> VVec <$> k a b
        (Just (Vec a), Just (Atom b)) -> VVec <$> k a b
        (Just (Vec a), Just (Vec b))
            | colLen a == colLen b -> VVec <$> k a b
            | otherwise -> mismatch (colLen a) (colLen b)
        _ -> case (x, y) of
            (VList _, _) | scalar y -> mkList <$> mapM (\e -> lift2 verb k e y) (items x)
            (_, VList _) | scalar x -> mkList <$> mapM (lift2 verb k x) (items y)
            -- the overhang: a column meets rows whose width is its length. As
            -- in q, equal counts pair item by item (a row against a scalar),
            -- and only when the counts differ does the column reach every row
            -- whole; widths that do not nest still fail with the length error
            (VList _, _) | overhang y x -> mkList <$> mapM (\e -> lift2 verb k e y) (items x)
            (_, VList _) | overhang x y -> mkList <$> mapM (lift2 verb k x) (items y)
            (VList _, _) | listy y -> pairwise
            (_, VList _) | listy x -> pairwise
            _ -> bad TypeErr verb (typeName x <> " against " <> typeName y)
  where
    scalar v = case shape v of Just (Atom _) -> True; _ -> False
    listy = \case VList _ -> True; VVec _ -> True; _ -> False
    mismatch a b = bad LengthErr verb (T.pack (show a) <> " against " <> T.pack (show b))
    -- a column, against rows of exactly its length, when the counts differ
    overhang col rowsVal = case col of
        VVec c
            | countValue rowsVal /= colLen c ->
                case uniformRowWidth rowsVal of
                    Just w -> w == colLen c
                    Nothing -> False
            | otherwise -> False
        _ -> False
    uniformRowWidth v = case items v of
        [] -> Nothing
        (r : rs) -> case r of
            VVec rc | all ((== colLen rc) . rowWidth) rs -> Just (colLen rc)
            _ -> Nothing
    rowWidth = \case VVec c -> colLen c; _ -> -1
    pairwise =
        let xs = items x; ys = items y
         in if length xs == length ys then mkList <$> zipWithM (lift2 verb k) xs ys else mismatch (length xs) (length ys)

{- | Pair two lists item by item. Where one of them is a single value, pair
that value with every item of the other. Every column function given to
'lift2' is built on this, which is what lets one number meet a million
without first being copied a million times.
-}
bz :: (U.Unbox a, U.Unbox b, U.Unbox c) => (a -> b -> c) -> U.Vector a -> U.Vector b -> U.Vector c
bz f x y
    | U.length x == 1 && U.length y /= 1 = let a = U.unsafeHead x in U.map (f a) y
    | U.length y == 1 && U.length x /= 1 = let b = U.unsafeHead y in U.map (`f` b) x
    | otherwise = U.zipWith f x y
{-# INLINE bz #-}

-- | Item i of a list of texts, where a single text stands for every item.
spread :: V.Vector Text -> Int -> Text
spread v i = if V.length v == 1 then V.unsafeHead v else V.unsafeIndex v i
{-# INLINE spread #-}

-- Element-wise kernels ------------------------------------------------------

data Num2 = Ints (U.Vector Int64) | Floats (U.Vector Double)

numeric :: Column -> Maybe Num2
numeric = \case
    CInt v -> Just (Ints v)
    CFloat v -> Just (Floats v)
    CBool v -> Just (Ints (U.map (\b -> if b then 1 else 0) v))
    _ -> Nothing

toFloats :: Num2 -> U.Vector Double
toFloats = \case
    Ints v -> U.map (\n -> if n == nullInt then nullFloat else fromIntegral n) v
    Floats v -> v

typesOf :: Column -> Column -> Text
typesOf a b = typeName (VVec a) <> " against " <> typeName (VVec b)

intOp :: (Int64 -> Int64 -> Int64) -> Int64 -> Int64 -> Int64
intOp f p q = if p == nullInt || q == nullInt then nullInt else f p q
{-# INLINE intOp #-}

arith :: Text -> (Int64 -> Int64 -> Int64) -> (Double -> Double -> Double) -> Column -> Column -> R Column
arith verb fi ff a b = case (numeric a, numeric b) of
    (Just (Ints x), Just (Ints y)) -> Right (CInt (bz (intOp fi) x y))
    (Just x, Just y) -> Right (CFloat (bz ff (toFloats x) (toFloats y)))
    _ -> bad TypeErr verb (typesOf a b)

-- | Adding to dates and times: a date plus days, a time plus milliseconds.
addCols :: Column -> Column -> R Column
addCols a b = case (a, b) of
    (CDate x, CInt y) -> Right (CDate (bz shift x y))
    (CInt x, CDate y) -> Right (CDate (bz shift y x))
    (CTime x, CInt y) -> Right (CTime (bz shift x y))
    (CInt x, CTime y) -> Right (CTime (bz shift y x))
    _ -> arith "+" (+) (+) a b
  where
    shift :: Int32 -> Int64 -> Int32
    shift d n = if d == minBound || n == nullInt then minBound else d + fromIntegral n

negCol :: Column -> R Column
negCol = \case
    CInt v -> Right (CInt (U.map (\n -> if n == nullInt then n else negate n) v))
    CFloat v -> Right (CFloat (U.map negate v))
    CBool v -> Right (CInt (U.map (\b -> if b then -1 else 0) v))
    c -> bad TypeErr "-" ("no meaning for " <> typeName (VVec c))

{- | Subtraction is addition of the negation; only the difference of two
dates or two times has a meaning of its own.
-}
subValue :: Value -> Value -> R Value
subValue x y = case (shape x, shape y) of
    (Just a, Just b) | temporal (col a) && temporal (col b) -> lift2 "-" diff x y
    -- a dual present: the shares of minus are direct. The composed form
    -- below (x + neg y) would attach SNeg twice - the neg dual carries
    -- one, and the right side of minus carries another - and they
    -- cancel, flipping the gradient's sign
    _ | isDualV x || isDualV y -> dual2 "-" subCols x y
    _ -> lift1 "-" negCol y >>= lift2 "-" addCols x
  where
    subCols a b = case (numeric a, numeric b) of
        (Just p, Just q) -> Right (CFloat (bz (-) (toFloats p) (toFloats q)))
        _ -> bad TypeErr "-" (typesOf a b)
    col = \case Atom c -> c; Vec c -> c
    temporal = \case CDate _ -> True; CTime _ -> True; _ -> False
    diff a b = case (a, b) of
        (CDate p, CDate q) -> Right (CInt (bz gap p q))
        (CTime p, CTime q) -> Right (CInt (bz gap p q))
        _ -> bad TypeErr "-" (typesOf a b)
    gap :: Int32 -> Int32 -> Int64
    gap p q = if p == minBound || q == minBound then nullInt else fromIntegral p - fromIntegral q

divCols :: Column -> Column -> R Column
divCols a b = case (numeric a, numeric b) of
    (Just x, Just y) -> Right (CFloat (bz (\p q -> if q == 0 then nullFloat else p / q) (toFloats x) (toFloats y)))
    _ -> bad TypeErr "%" (typesOf a b)

intDivCols :: Text -> (Int64 -> Int64 -> Int64) -> Column -> Column -> R Column
intDivCols verb f a b = case (numeric a, numeric b) of
    (Just (Ints x), Just (Ints y)) -> Right (CInt (bz (\p q -> if q == 0 then nullInt else intOp f p q) x y))
    _ -> bad TypeErr verb (typesOf a b)

-- | Least or greatest of two; on booleans, and / or.
extreme :: Text -> Bool -> Column -> Column -> R Column
extreme verb least a b = case (a, b) of
    (CBool x, CBool y) -> Right (CBool (bz (if least then (&&) else (||)) x y))
    (CDate x, CDate y) -> Right (CDate (bz pickNull x y))
    (CTime x, CTime y) -> Right (CTime (bz pickNull x y))
    _ -> arith verb (pick :: Int64 -> Int64 -> Int64) pickF a b
  where
    pick :: (Ord a) => a -> a -> a
    pick = if least then min else max
    pickF p q = if isNaN p || isNaN q then nullFloat else pick p q
    pickNull :: Int32 -> Int32 -> Int32
    pickNull p q = if p == minBound || q == minBound then minBound else pick p q

-- | Comparison. Anything compared with a null is false.
cmpCols :: CmpOp -> Column -> Column -> R Column
cmpCols op a b = case (a, b) of
    (CText x, CText y) -> Right (CBool (U.generate (max (V.length x) (V.length y) `min` (if V.null x || V.null y then 0 else maxBound)) (\i -> let p = spread x i; q = spread y i in not (T.null p) && not (T.null q) && test p q)))
    (CBool x, CBool y) -> Right (CBool (bz test x y))
    (CDate x, CDate y) -> Right (CBool (bz (guarded minBound) x y))
    (CTime x, CTime y) -> Right (CBool (bz (guarded minBound) x y))
    _ -> case (numeric a, numeric b) of
        (Just (Ints x), Just (Ints y)) -> Right (CBool (bz (guarded nullInt) x y))
        (Just x, Just y) -> Right (CBool (bz (\p q -> not (isNaN p) && not (isNaN q) && test p q) (toFloats x) (toFloats y)))
        _ -> bad TypeErr (cmpSymbol op) (typesOf a b)
  where
    test :: (Ord a) => a -> a -> Bool
    test = case op of
        OpEq -> (==)
        OpNe -> (/=)
        OpLt -> (<)
        OpGt -> (>)
        OpLe -> (<=)
        OpGe -> (>=)
    guarded :: (Ord a) => a -> a -> a -> Bool
    guarded nul p q = p /= nul && q /= nul && test p q

notCol :: Column -> R Column
notCol = \case
    CBool v -> Right (CBool (U.map not v))
    CInt v -> Right (CBool (U.map (== 0) v))
    c -> bad TypeErr "~" ("no meaning for " <> typeName (VVec c))

floorCol :: Column -> R Column
floorCol = \case
    CInt v -> Right (CInt v)
    CFloat v -> Right (CInt (U.map (\d -> if isNaN d then nullInt else floor d) v))
    c -> bad TypeErr "_" ("no meaning for " <> typeName (VVec c))

nullCol :: Column -> R Column
nullCol c = Right . CBool $ case c of
    CInt v -> U.map (== nullInt) v
    CFloat v -> U.map isNaN v
    CBool v -> U.map (const False) v
    CText v -> U.generate (V.length v) (T.null . (v V.!))
    CDate v -> U.map (== minBound) v
    CTime v -> U.map (== minBound) v

likeCol :: Column -> Column -> R Column
likeCol a b = case (a, b) of
    (CText x, CText p) -> Right (CBool (U.generate (max (V.length x) (V.length p) `min` (if V.null x || V.null p then 0 else maxBound)) (\i -> glob (T.unpack (spread p i)) (T.unpack (spread x i)))))
    _ -> bad TypeErr "like" (typesOf a b)

-- | Match with @*@ (any run) and @?@ (any one character).
glob :: String -> String -> Bool
glob = go Nothing
  where
    -- Remember only the last star: on a mismatch, let it take one more
    -- character and carry on from there. Time is pattern length times text
    -- length at worst, however many stars there are.
    go :: Maybe (String, String) -> String -> String -> Bool
    go _ ('*' : ps) s = go (Just (ps, s)) ps s
    go star (p : ps) (c : s) | p == '?' || p == c = go star ps s
    go _ [] [] = True
    go (Just (ps, _ : rest)) _ _ = go (Just (ps, rest)) ps rest
    go _ _ _ = False

-- Order and grouping --------------------------------------------------------

{- | Row numbers in ascending (or descending) order of the column; ties keep
their original order. Nulls sort lowest.
-}
sortIndices :: Bool -> Column -> U.Vector Int
sortIndices ascending c = case c of
    CInt v -> by (U.unsafeIndex v)
    CFloat v -> by (floatKey . U.unsafeIndex v)
    CBool v -> by (U.unsafeIndex v)
    CText v -> by (V.unsafeIndex v)
    CDate v -> by (U.unsafeIndex v)
    CTime v -> by (U.unsafeIndex v)
  where
    by :: (Ord k) => (Int -> k) -> U.Vector Int
    by key =
        let order i j = if ascending then compare (key i) (key j) else compare (key j) (key i)
         in U.modify (Merge.sortBy order) (U.enumFromN 0 (colLen c))
    floatKey d = if isNaN d then (False, 0) else (True, d)

{- | For each row, the number of its group; groups are numbered in order of
first appearance. Also the row where each group first appears.
-}
groupIds :: Column -> (U.Vector Int, U.Vector Int)
groupIds = \case
    CInt v -> hashed (U.unsafeIndex v) (U.length v)
    CFloat v -> hashed (castDoubleToWord64 . canon . U.unsafeIndex v) (U.length v)
    CBool v -> hashed (U.unsafeIndex v) (U.length v)
    CText v -> hashed (V.unsafeIndex v) (V.length v)
    CDate v -> hashed (U.unsafeIndex v) (U.length v)
    CTime v -> hashed (U.unsafeIndex v) (U.length v)
  where
    canon d = if isNaN d then nullFloat else if d == 0 then 0 else d
    -- one pass, writing each row's group number straight into place
    hashed :: (Hashable k) => (Int -> k) -> Int -> (U.Vector Int, U.Vector Int)
    hashed key n = runST $ do
        ids <- UM.new n
        let go !i !seen !firsts !ngroups
                | i == n = pure firsts
                | otherwise =
                    let k = key i
                     in case HM.lookup k seen of
                            Just g -> UM.unsafeWrite ids i g >> go (i + 1) seen firsts ngroups
                            Nothing -> UM.unsafeWrite ids i ngroups >> go (i + 1) (HM.insert k ngroups seen) (i : firsts) (ngroups + 1)
        firsts <- go 0 HM.empty [] (0 :: Int)
        done <- U.unsafeFreeze ids
        pure (done, U.fromList (reverse firsts))

-- | Group numbers for rows grouped by two keys at once.
combineIds :: (U.Vector Int, U.Vector Int) -> (U.Vector Int, U.Vector Int) -> (U.Vector Int, U.Vector Int)
combineIds (a, _) (b, fb) =
    let nb = fromIntegral (max 1 (U.length fb)) :: Int64
     in groupIds (CInt (U.zipWith (\p q -> fromIntegral p * nb + fromIntegral q) a b))

-- | The rows of each group, given every row's group number.
groupIndices :: Int -> U.Vector Int -> V.Vector (U.Vector Int)
groupIndices ngroups ids = runST $ do
    counts <- UM.replicate ngroups (0 :: Int)
    U.forM_ ids $ \g -> UM.unsafeModify counts (+ 1) g
    sizes <- U.freeze counts
    let starts = U.prescanl' (+) 0 sizes
    next <- U.thaw starts
    out <- UM.new (U.length ids)
    U.iforM_ ids $ \row g -> do
        p <- UM.unsafeRead next g
        UM.unsafeWrite out p row
        UM.unsafeWrite next g (p + 1)
    flat <- U.unsafeFreeze out
    pure (V.generate ngroups (\g -> U.slice (starts U.! g) (sizes U.! g) flat))

-- Structure -----------------------------------------------------------------

tableGather :: Table -> U.Vector Int -> Table
tableGather (Table cs) ix = Table [(n, colGather c ix) | (n, c) <- cs]

-- | Pick items by position from anything with items.
gatherValue :: Value -> U.Vector Int -> Value
gatherValue v ix = case v of
    VDual d -> mkList [runItem d n | n <- U.toList ix]
    VVec c -> VVec (colGather c ix)
    VList xs -> mkList [fromMaybe (VList V.empty) (xs V.!? i) | i <- U.toList ix]
    VTable t -> VTable (tableGather t ix)
    VDict k x -> VDict (gatherValue k ix) (gatherValue x ix)
    atom -> mkList (replicate (U.length ix) atom)
  where
    -- a gathered item keeps the chain: its gradient scatters back into
    -- the whole at that position; an index of -1 selects nothing, and
    -- its gradient goes nowhere, which is the same thing
    runItem d n = let w = dPrimal d in mkDualV (itemAt w n) [Back (Just d) [SRow n w]]

-- | @x\@i@: an item, items, a dictionary value, a table row or column.
indexValue :: Value -> Value -> R Value
indexValue x i
    | VDual d <- x = dualAt d i
indexValue x i = case (x, i) of
    (VTable (Table cs), VText name) -> maybe (bad NameErr "@" ("no column " <> name)) (Right . VVec) (lookup name cs)
    (VTable t@(Table cs), VInt n) -> Right (VDict (VVec (CText (V.fromList (map fst cs)))) (mkList (items1 (tableGather t (U.singleton (fromIntegral n))))))
    (VDict k v, _) -> do
        pos <- findValue k i
        indexValue v pos
    (_, VInt n) -> Right $ case x of
        VVec c -> colIndex c (fromIntegral n)
        VList xs -> fromMaybe (VList V.empty) (xs V.!? fromIntegral n)
        atom -> atom
    (_, VVec (CInt ns)) -> Right (gatherValue x (U.map fromIntegral ns))
    (_, VVec (CBool _)) -> bad TypeErr "@" "index with whole numbers; use & to turn booleans into positions"
    (_, VList is) -> mkList <$> mapM (indexValue x) (V.toList is)
    _ -> bad TypeErr "@" (typeName x <> " indexed by " <> typeName i)
  where
    items1 (Table cs) = [colIndex c 0 | (_, c) <- cs]

-- | @x?y@: where each item of y first appears in x; the count of x if never.
findValue :: Value -> Value -> R Value
findValue x y = case (x, shape y) of
    -- vectors of one type: number the distinct values of both together, so
    -- each lookup is a table read rather than a walk along x
    (VVec xc, Just sy)
        | Just both <- colConcat xc (col sy)
        , Right (CBool missing) <- nullCol (col sy) ->
            let nx = colLen xc
                (ids, firsts) = groupIds both
                at j =
                    let f = firsts U.! (ids U.! (nx + j))
                     in if f < nx && not (missing U.! j) then fromIntegral f else fromIntegral nx
                found = build (colLen (col sy)) at
             in Right (case sy of Atom _ -> VInt (U.head found); Vec _ -> VVec (CInt found))
    (_, Just (Atom _)) -> VInt <$> one y
    _ -> case items y of
        [] -> Right (VVec (CInt U.empty))
        ys -> mkList . map VInt <$> mapM one ys
  where
    col = \case Atom c -> c; Vec c -> c
    xs = items x
    one v = Right (fromIntegral (length (takeWhile (not . same v) xs)))
    same v w = not (isNullAtom v) && matchValue v w

takeValue :: Value -> Value -> R Value
takeValue n x = case n of
    VInt k
        | abs k > fromIntegral vectorLimit -> bad LimitErr "#" "more than 50,000,000 items"
        | otherwise ->
            let len = countValue x
                m = fromIntegral (abs k) :: Int
                ix
                    | len == 0 = U.replicate m (-1)
                    | k >= 0 = build m (`mod` len)
                    | otherwise = build m (\i -> (len - (m `mod` len) + i) `mod` len)
             in Right (gatherValue x ix)
    _ -> bad TypeErr "#" "the left side is how many to take"

dropValue :: Value -> Value -> R Value
dropValue n x = case n of
    VInt k ->
        let len = countValue x
            m = min len (fromIntegral (abs k))
            ix = if k >= 0 then U.enumFromN m (len - m) else U.enumFromN 0 (len - m)
         in Right (gatherValue x ix)
    _ -> bad TypeErr "_" "the left side is how many to drop"

joinValue :: Value -> Value -> R Value
joinValue x y = case (x, y) of
    _ | countValue x + countValue y > vectorLimit -> bad LimitErr "," "more than 50,000,000 items"
    (VTable (Table a), VTable (Table b))
        | map fst a == map fst b -> case zipWithM (\(n, p) (_, q) -> (,) n <$> colConcat p q) a b of
            Just cs -> Right (VTable (Table cs))
            Nothing -> bad TypeErr "," "the tables' column types differ"
        | otherwise -> bad TypeErr "," "the tables' columns differ"
    _ -> case (shape x, shape y) of
        (Just a, Just b) | Just c <- colConcat (col a) (col b) -> Right (VVec c)
        _ -> Right (mkList (itemsOf x <> itemsOf y))
  where
    col = \case Atom c -> c; Vec c -> c
    itemsOf v = case v of VVec _ -> items v; VList _ -> items v; _ -> [v]

reverseValue :: Value -> R Value
reverseValue v = let n = countValue v in Right (if isAtom v then v else gatherValue v (build n (\i -> n - 1 - i)))

{- | @k rotate x@: move the first k items to the end (right when k is
negative), wrapping round the length. The count reads as BQN's dyadic
Rotate and q's rotate; rebuilding through 'gatherValue' makes tables rotate
rows the same way take, drop and reverse do.
-}
rotateValue :: Value -> Value -> R Value
rotateValue n x = case n of
    VInt k
        | isAtom x || countValue x == 0 -> Right x
        | otherwise ->
            let len = countValue x
                shift = fromIntegral (k `mod` fromIntegral len) :: Int
             in Right (gatherValue x (build len (\i -> (i + shift) `mod` len)))
    _ -> bad TypeErr "rotate" "the left side is how many places to rotate"

{- | @n windows x@: every overlapping run of n adjacent items, one window per
starting place, as BQN's dyadic Range/Windows. Fewer than n items gives no
windows rather than an error, so a sliding calculation on a short series is
simply empty.
-}
windowsValue :: Value -> Value -> R Value
windowsValue n x = case n of
    VInt k
        | k < 1 -> bad LengthErr "windows" "a window must hold at least one item"
        | k > fromIntegral len -> Right (mkList [])
        | toInteger (len - width + 1) * toInteger width > toInteger vectorLimit ->
            bad LimitErr "windows" "more than 50,000,000 items"
        | otherwise ->
            Right
                ( mkList
                    [ gatherValue x (build width (i +))
                    | i <- [0 .. len - width]
                    ]
                )
      where
        len = countValue x
        width = fromIntegral k
    _ -> bad TypeErr "windows" "the left side is how many items each window holds"

firstValue :: Value -> R Value
firstValue v = case v of
    VDual _ -> indexValue v (VInt 0)
    VVec _ -> indexValue v (VInt 0)
    VList _ -> indexValue v (VInt 0)
    VDict _ x -> firstValue x
    VTable _ -> indexValue v (VInt 0)
    atom -> Right atom

lastValue :: Value -> R Value
lastValue v = case v of
    VDict _ x -> lastValue x
    _ | isAtom v -> Right v
    _ -> indexValue v (VInt (fromIntegral (countValue v - 1)))

vectorOnly :: Text -> (Column -> R Value) -> Value -> R Value
vectorOnly verb f = \case
    VVec c -> f c
    VList xs | V.null xs -> f (CInt U.empty)
    VDict _ v -> vectorOnly verb f v
    v
        | Just (Atom c) <- shape v -> f c
        | otherwise -> bad RankErr verb ("needs a vector, not a " <> typeName v)

whereValue :: Value -> R Value
whereValue = vectorOnly "&" $ \case
    CBool v -> Right (VVec (CInt (U.map fromIntegral (U.findIndices id v))))
    CInt v -> VVec . CInt . U.map fromIntegral <$> countIndices "&" v
    c -> bad TypeErr "&" ("needs booleans or counts, not " <> typeName (VVec c))

{- | The indices a vector of non-negative counts expands to: @2 0 1@ gives
@0 0 2@, the q @where@ and BQN Indices idea. One guard keeps every caller
under the vector limit.
-}
countIndices :: Text -> U.Vector Int64 -> R (U.Vector Int)
countIndices verb v = do
    when (U.any (< 0) v) (bad LengthErr verb "counts must be zero or more")
    let total = U.foldl' (\acc n -> acc + toInteger n) (0 :: Integer) v
    when (total > toInteger vectorLimit) (bad LimitErr verb "more than 50,000,000 items")
    let totalInt = fromIntegral total :: Int
    pure $ runST $ do
        out <- UM.new totalInt
        let go i off
                | i >= U.length v = pure ()
                | otherwise = do
                    let c = fromIntegral (v U.! i) :: Int
                    when (c > 0) (UM.set (UM.slice off c out) i)
                    go (i + 1) (off + c)
        go 0 0
        U.unsafeFreeze out

{- | @counts replicate x@: BQN's dyadic Replicate and APL's compress: keep
item i of x count i times. A single count repeats every item. Rebuilding
through 'gatherValue' makes tables repeat rows like the other gather words.
-}
replicateValue :: Value -> Value -> R Value
replicateValue counts x = do
    cs <- case counts of
        VInt k
            | k < 0 -> bad LengthErr "replicate" "counts must be zero or more"
            | toInteger (countValue x) * toInteger k > toInteger vectorLimit ->
                bad LimitErr "replicate" "more than 50,000,000 items"
            | otherwise -> Right (U.replicate (countValue x) k)
        VVec (CInt v)
            | U.length v == countValue x -> Right v
            | otherwise -> bad LengthErr "replicate" (T.pack (show (U.length v)) <> " counts against " <> T.pack (show (countValue x)))
        _ -> bad TypeErr "replicate" "the left side is a count, or one whole count per item"
    inds <- countIndices "replicate" cs
    Right (gatherValue x inds)

groupValue :: Value -> R Value
groupValue = vectorOnly "=" $ \c ->
    let (ids, firsts) = groupIds c
        groups = groupIndices (U.length firsts) ids
     in Right (VDict (VVec (colGather c firsts)) (VList (V.map (VVec . CInt . U.map fromIntegral) groups)))

distinctValue :: Value -> R Value
distinctValue = vectorOnly "?" $ \c -> Right (VVec (colGather c (snd (groupIds c))))

gradeValue :: Text -> Bool -> Value -> R Value
gradeValue verb ascending = vectorOnly verb $ \c -> Right (VVec (CInt (U.map fromIntegral (sortIndices ascending c))))

ascValue :: Value -> R Value
ascValue = vectorOnly "^" $ \c -> Right (VVec (colGather c (sortIndices True c)))

tilValue :: Value -> R Value
tilValue = \case
    VInt n
        | n < 0 -> bad TypeErr "!" "needs a count of zero or more"
        | n > fromIntegral vectorLimit -> bad LimitErr "!" "more than 50,000,000 items"
        | otherwise -> Right (VVec (CInt (build (fromIntegral n) fromIntegral)))
    VDict k _ -> Right k
    v -> bad TypeErr "!" ("needs a whole number, not a " <> typeName v)

dictValue :: Value -> Value -> R Value
dictValue k v
    | isAtom k && isAtom v = Right (VDict (mkList [k]) (mkList [v]))
    | countValue k == countValue v = Right (VDict k v)
    | otherwise = bad LengthErr "!" (T.pack (show (countValue k)) <> " keys against " <> T.pack (show (countValue v)) <> " values")

inValue :: Value -> Value -> R Value
inValue x y = do
    pos <- findValue y x
    lift2 "in" (cmpCols OpLt) pos (VInt (fromIntegral (countValue y)))

-- Aggregates and running verbs ----------------------------------------------

sumValue :: Value -> R Value
sumValue v = case v of
    VDual d -> dualAgg "sum" True d
    VList xs
        | any isDualV (V.toList xs) ->
            foldM (lift2 "+" addCols) (VInt 0) (V.toList xs)
    _ -> vectorOnly "sum" sumCol v

sumCol :: Column -> R Value
sumCol = \case
    CInt v -> Right (VInt (U.foldl' (\a n -> if n == nullInt then a else a + n) 0 v))
    CFloat v -> Right (VFloat (U.foldl' (\a d -> if isNaN d then a else a + d) 0 v))
    CBool v -> Right (VInt (fromIntegral (U.length (U.filter id v))))
    c -> bad TypeErr "sum" ("no meaning for " <> typeName (VVec c))

{- | An aggregate of a whole dual: the primal by the plain kernel, the
share carrying the gradient back whole (sum), divided by the count
(avg), or by the mask of the winner (min, max).
-}
dualAgg :: Text -> Bool -> Dual -> R Value
dualAgg verb least d = case verb of
    "sum" -> do
        pc <- primalCol verb (dPrimal d)
        p <- sumCol pc
        Right (mkDualV p [Back (Just d) []])
    "avg" -> do
        pc <- primalCol verb (dPrimal d)
        s <- sumCol pc
        p <- divV s (VFloat (fromIntegral (colLen pc)))
        Right (mkDualV p [Back (Just d) [SDiv (VFloat (fromIntegral (colLen pc)))]])
    _ -> do
        p <- extremeValue verb least (dPrimal d)
        mask <- lift2 (cmpSymbol OpEq) (cmpCols OpEq) (dPrimal d) p
        Right (mkDualV p [Back (Just d) [SMul mask]])

present :: Column -> Maybe (U.Vector Double)
present c = U.filter (not . isNaN) . toFloats <$> numeric c

avgValue :: Value -> R Value
avgValue v = case v of
    VDual d -> dualAgg "avg" True d
    VList xs
        | any isDualV (V.toList xs) -> do
            let items' = V.toList xs
                n = fromIntegral (length items')
            s <- foldM (lift2 "+" addCols) (VInt 0) items'
            divV s (VFloat n)
    _ ->
        vectorOnly
            "avg"
            ( \c -> case present c of
                Just w -> Right (VFloat (if U.null w then nullFloat else U.sum w / fromIntegral (U.length w)))
                Nothing -> bad TypeErr "avg" ("no meaning for " <> typeName (VVec c))
            )
            v

devValue :: Value -> R Value
devValue = vectorOnly "dev" $ \c -> case present c of
    Just v
        | U.null v -> Right (VFloat nullFloat)
        | otherwise ->
            let n = fromIntegral (U.length v); m = U.sum v / n
             in Right (VFloat (sqrt (U.sum (U.map (\d -> (d - m) * (d - m)) v) / n)))
    Nothing -> bad TypeErr "dev" ("no meaning for " <> typeName (VVec c))

medValue :: Value -> R Value
medValue = vectorOnly "med" $ \c -> case present c of
    Just v
        | U.null v -> Right (VFloat nullFloat)
        | otherwise ->
            let s = U.modify Merge.sort v; n = U.length s
             in Right (VFloat (if odd n then s U.! (n `div` 2) else (s U.! (n `div` 2 - 1) + s U.! (n `div` 2)) / 2))
    Nothing -> bad TypeErr "med" ("no meaning for " <> typeName (VVec c))

-- | Least or greatest item, skipping nulls; null when nothing is left.
extremeValue :: Text -> Bool -> Value -> R Value
extremeValue verb least v = case v of
    VDual d -> dualAgg verb least d
    VList xs
        | any isDualV (V.toList xs) -> do
            let items' = V.toList xs
                ex = lift2 verb (extreme verb least)
            p <- foldM ex (headOr items') (drop 1 items')
            masks <-
                forM
                    items'
                    (\i -> lift2 (cmpSymbol OpEq) (cmpCols OpEq) (stripDuals i) p)
            let backs =
                    [ Back (Just d) ([STake j p | countValue p > 1] ++ [SMul m])
                    | (j, (VDual d, m)) <- zip [0 :: Int ..] (zip items' masks)
                    ]
            Right (mkDualV p backs)
    _ -> vectorOnly verb extCol v
  where
    headOr (x : _) = x
    headOr [] = VInt nullInt
    extCol = \case
        CInt w -> Right (VInt (pickU nullInt (U.filter (/= nullInt) w)))
        CFloat w -> Right (VFloat (pickU nullFloat (U.filter (not . isNaN) w)))
        CBool w -> Right (VBool (if least then U.and w else U.or w))
        CText w -> Right (VText (let z = V.filter (not . T.null) w in if V.null z then nullText else (if least then V.minimum else V.maximum) z))
        CDate w -> Right (VDate (pickU nullDate (U.filter (/= nullDate) w)))
        CTime w -> Right (VTime (pickU nullTime (U.filter (/= nullTime) w)))
    pickU :: (U.Unbox a, Ord a) => a -> U.Vector a -> a
    pickU nul w = if U.null w then nul else (if least then U.minimum else U.maximum) w

-- | A running total, least or greatest; a null leaves the running value as it was.
running :: Text -> (forall a. (Ord a, Num a) => a -> a -> a) -> Value -> R Value
running verb f = vectorOnly verb $ \case
    CInt v -> Right (VVec (CInt (U.postscanl' (\a n -> if n == nullInt then a else if a == nullInt then n else f a n) nullInt v)))
    CFloat v -> Right (VVec (CFloat (U.postscanl' (\a d -> if isNaN d then a else if isNaN a then d else f a d) nullFloat v)))
    c -> bad TypeErr verb ("no meaning for " <> typeName (VVec c))

sumsValue :: Value -> R Value
sumsValue = vectorOnly "sums" $ \case
    CInt v -> Right (VVec (CInt (U.postscanl' (\a n -> if n == nullInt then a else a + n) 0 v)))
    CFloat v -> Right (VVec (CFloat (U.postscanl' (\a d -> if isNaN d then a else a + d) 0 v)))
    c -> bad TypeErr "sums" ("no meaning for " <> typeName (VVec c))

shifted :: Int -> Value -> R Value
shifted by v = if isAtom v then Right v else Right (gatherValue v (build n (\i -> let j = i + by in if j < 0 || j >= n then -1 else j)))
  where
    n = countValue v

-- | Each item less the one before it; the first item is kept as it is.
deltasValue :: Value -> R Value
deltasValue v = do
    before <- shifted (-1) v
    d <- subValue v before
    case (v, d) of
        (VVec c, VVec dc) | colLen c > 0 ->
            Right . VVec $ case colConcat (colReplicate 1 (colIndex c 0)) (colSlice 1 (colLen dc - 1) dc) of
                Just kept -> kept
                -- dates and times differ by whole numbers, and nothing comes before the first
                Nothing -> colGather dc (build (colLen dc) (\i -> if i == 0 then -1 else i))
        _ -> Right d

-- Tables --------------------------------------------------------------------

flipValue :: Value -> R Value
flipValue = \case
    VDict (VVec (CText names)) vals -> do
        let vs = items vals
            n = maximum (1 : [colLen c | VVec c <- vs])
        cols <- mapM (toCol n) vs
        VTable <$> mkTable (zip (V.toList names) cols)
    VTable (Table cs) -> Right (VDict (VVec (CText (V.fromList (map fst cs)))) (VList (V.fromList (map (VVec . snd) cs))))
    v -> bad TypeErr "flip" ("needs a dictionary of columns or a table, not a " <> typeName v)
  where
    toCol n = \case
        VVec c -> Right c
        v | Just (Atom c) <- shape v -> Right (stretch n c)
        v -> bad TypeErr "flip" ("a column cannot be a " <> typeName v)

{- | @trans x@: the transpose of a list of equal-length rows, given as
its columns — what flip is to a dictionary of columns, trans is to a
matrix of rows. @trans ((1 2 3);(4 5 6))@ is ((1 4);(2 5);(3 6)).
-}
transValue :: Value -> R Value
transValue x
    | VDual d <- x = do
        primal <- transValue (dPrimal d)
        Right (mkDualV primal [Back (Just d) [STrans]])
    | hasDual x = severStrip "trans" x >>= transValue
transValue x = case x of
    VList rows
        | null rows -> Right (VList V.empty)
        | otherwise -> do
            let wss = map items (V.toList rows)
            w <- case wss of
                (ws : _) -> pure (length ws)
                [] -> bad LengthErr "trans" "the rows must all be the same length"
            unless (all ((== w) . length) wss) (bad LengthErr "trans" "the rows must all be the same length")
            Right (mkList (map mkList (transpose wss)))
    v -> bad TypeErr "trans" ("needs a list of rows of the same length, not a " <> typeName v)

colsValue :: Value -> R Value
colsValue = \case
    VTable t -> Right (VVec (CText (V.fromList (tableCols t))))
    v -> bad TypeErr "cols" ("needs a table, not a " <> typeName v)

metaValue :: Value -> R Value
metaValue = \case
    VTable (Table cs) ->
        Right . VTable $
            Table
                [ ("column", CText (V.fromList (map fst cs)))
                , ("type", CText (V.fromList [T.dropEnd 1 (typeName (VVec c)) | (_, c) <- cs]))
                ]
    v -> bad TypeErr "meta" ("needs a table, not a " <> typeName v)

sortTable :: Text -> Bool -> Value -> Value -> R Value
sortTable verb ascending by v = case (by, v) of
    (VText name, VTable t@(Table cs)) -> case lookup name cs of
        Just c -> Right (VTable (tableGather t (sortIndices ascending c)))
        Nothing -> bad NameErr verb ("no column " <> name)
    (VVec (CText names), VTable _) -> foldM (\acc name -> sortTable verb ascending (VText name) acc) v (reverse (V.toList names))
    _ -> bad TypeErr verb "needs a column name on the left and a table on the right"

{- | Left join on every column the two tables share. Each key may appear
once on the right; rows with no match get nulls.
-}
leftJoin :: Value -> Value -> R Value
leftJoin x y = case (x, y) of
    (VTable left@(Table lc), VTable (Table rc)) -> do
        let shared = [n | (n, _) <- lc, n `elem` map fst rc]
            nl = tableRows left
        when (null shared) (bad TypeErr "lj" "the tables share no column")
        keyed <- mapM (\n -> maybe (bad TypeErr "lj" ("column " <> n <> " differs in type")) Right (do a <- lookup n lc; b <- lookup n rc; colConcat a b)) shared
        let (ids, firsts) = foldl1 combineIds (map groupIds keyed)
            ngroups = U.length firsts
            nr = U.length ids - nl
            rightRow = U.accum (\_ r -> r) (U.replicate ngroups (-1)) [(ids U.! (nl + r), r) | r <- [0 .. nr - 1]]
            distinctRight = U.length (U.filter (>= 0) rightRow)
        unless (distinctRight == nr) (bad LengthErr "lj" "a key appears more than once on the right")
        let pickRows = build nl (\i -> rightRow U.! (ids U.! i))
            added = [(n, colGather c pickRows) | (n, c) <- rc, n `notElem` shared]
        Right (VTable (Table (lc <> added)))
    _ -> bad TypeErr "lj" "needs a table on each side"

{- | @?[test;a;b]@: where the test is true take from a, otherwise from b, item
by item. With one true-or-false it gives the whole of a or the whole of b.
-}
chooseValue :: Value -> Value -> Value -> R Value
chooseValue c a b = case c of
    VBool t -> Right (if t then a else b)
    VVec (CBool ts) -> do
        let n = U.length ts
            side v = case shape v of
                Just (Atom col) -> Right (stretch n col)
                Just (Vec col)
                    | colLen col == n -> Right col
                    | otherwise -> bad LengthErr "?" (T.pack (show (colLen col)) <> " against " <> T.pack (show n))
                Nothing -> bad TypeErr "?" ("cannot choose from a " <> typeName v)
        ca <- side a
        cb <- side b
        both <- maybe (bad TypeErr "?" "the two choices are of different types") Right (colConcat ca cb)
        Right (VVec (colGather both (build n (\i -> if ts U.! i then i else n + i))))
    v -> bad TypeErr "?" ("the test must be boolean, not a " <> typeName v)

{- | How long a nested list is at each depth: a list of three lists of two
numbers has shape 3 2. A plain number has no shape. Where the inner lists
differ in shape, only the depths they agree on are given.
-}
shapeOf :: Value -> [Int]
shapeOf = \case
    VVec c -> [colLen c]
    VTable t -> [tableRows t, length (tableCols t)]
    VList xs -> case map shapeOf (V.toList xs) of
        [] -> [0]
        (s : ss) | all (== s) ss -> V.length xs : s
        _ -> [V.length xs]
    _ -> []

-- Random numbers and maths ---------------------------------------------------

{- | That many numbers from zero up to one. The same seed always gives the
same numbers, so anything built on them can be repeated exactly.
-}
randValue :: Word64 -> Value -> R Value
randValue seed = \case
    VInt n
        | n < 0 -> bad TypeErr "rand" "needs a count of zero or more"
        | n > fromIntegral vectorLimit -> bad LimitErr "rand" "more than 50,000,000 items"
        | otherwise -> Right (VVec (CFloat (U.unfoldrExactN (fromIntegral n) nextDouble (mkSMGen seed))))
    v -> bad TypeErr "rand" ("needs a whole number, not a " <> typeName v)

-- | @rand[seed;n]@
seeded :: Value -> Value -> R Value
seeded seed n = case seed of
    VInt s -> randValue (fromIntegral s) n
    v -> bad TypeErr "rand" ("the seed is a whole number, not a " <> typeName v)

-- | A function of one number, on every item; no answer is a null.
maths :: Text -> (Double -> Double) -> Prim
maths verb f = Prim (m1 (lift1 verb (mathCol f))) Nothing

mathCol :: (Double -> Double) -> Column -> R Column
mathCol f c = case numeric c of
    Just n -> Right (CFloat (U.map (\d -> let r = f d in if isNaN r || isInfinite r then nullFloat else r) (toFloats n)))
    Nothing -> bad TypeErr "maths" ("no meaning for " <> typeName (VVec c))

-- | @x xexp y@: x to the power y, always a float; null where there is no answer.
powCols :: Column -> Column -> R Column
powCols a b = case (numeric a, numeric b) of
    (Just x, Just y) -> Right (CFloat (bz (\p q -> let r = p ** q in if isNaN r || isInfinite r then nullFloat else r) (toFloats x) (toFloats y)))
    _ -> bad TypeErr "xexp" (typesOf a b)

-- | @b xlog x@: the logarithm of x to base b. In base 2 an octave is 1.
logCols :: Column -> Column -> R Column
logCols a b = case (numeric a, numeric b) of
    (Just base, Just x) -> Right (CFloat (bz (\p q -> let r = logBase p q in if isNaN r || isInfinite r then nullFloat else r) (toFloats base) (toFloats x)))
    _ -> bad TypeErr "xlog" (typesOf a b)

absCol :: Column -> R Column
absCol = \case
    CInt v -> Right (CInt (U.map (\n -> if n == nullInt then n else abs n) v))
    CFloat v -> Right (CFloat (U.map abs v))
    c -> bad TypeErr "abs" ("no meaning for " <> typeName (VVec c))

-- Statistics ------------------------------------------------------------------

-- | Two numeric arguments as floats of one length; an atom is extended.
pairFloats :: Text -> Value -> Value -> R (U.Vector Double, U.Vector Double)
pairFloats verb x y = case (shape x >>= floats, shape y >>= floats) of
    (Just (ax, a), Just (ay, b))
        | ax && not ay -> Right (U.replicate (U.length b) (U.head a), b)
        | ay && not ax -> Right (a, U.replicate (U.length a) (U.head b))
        | U.length a == U.length b -> Right (a, b)
        | otherwise -> bad LengthErr verb (T.pack (show (U.length a)) <> " against " <> T.pack (show (U.length b)))
    _ -> bad TypeErr verb (typeName x <> " against " <> typeName y)
  where
    floats s = case s of
        Atom c -> (,) True . toFloats <$> numeric c
        Vec c -> (,) False . toFloats <$> numeric c

{- | @w wavg x@: the average of x with each item counted w times over.
Pairs with a null on either side are left out.
-}
weightedAvg :: Value -> Value -> R Value
weightedAvg w x = do
    (ws, xs) <- pairFloats "wavg" w x
    let kept = U.filter (\(a, b) -> not (isNaN a) && not (isNaN b)) (U.zip ws xs)
        total = U.sum (U.map fst kept)
    Right (VFloat (if total == 0 then nullFloat else U.sum (U.map (uncurry (*)) kept) / total))

{- | @x cor y@: how closely two lists move together, from -1 to 1. Null when
either does not vary or fewer than two pairs are left.
-}
correlation :: Value -> Value -> R Value
correlation x y = do
    (xs, ys) <- pairFloats "cor" x y
    let kept = U.filter (\(a, b) -> not (isNaN a) && not (isNaN b)) (U.zip xs ys)
        n = fromIntegral (U.length kept)
        (as, bs) = U.unzip kept
        ma = U.sum as / n
        mb = U.sum bs / n
        sab = U.sum (U.zipWith (\a b -> (a - ma) * (b - mb)) as bs)
        saa = U.sum (U.map (\a -> (a - ma) * (a - ma)) as)
        sbb = U.sum (U.map (\b -> (b - mb) * (b - mb)) bs)
    Right (VFloat (if U.length kept < 2 || saa == 0 || sbb == 0 then nullFloat else sab / sqrt (saa * sbb)))

{- | @x bin y@: x is in ascending order; for each y, the position of the
last item of x that is not above it, or -1 when y is below them all.
This is how a value is looked up in a table of steps or bands.
-}
binSearch :: Value -> Value -> R Value
binSearch x y = case (shape x >>= keys, shape y) of
    (Just xs, Just sy) | Just ys <- keys sy -> do
        let n = U.length xs
            find v = go 0 n
              where
                -- the number of items of xs that are <= v, by halving
                go lo hi
                    | lo >= hi = fromIntegral lo - 1
                    | xs U.! mid <= v = go (mid + 1) hi
                    | otherwise = go lo mid
                  where
                    mid = (lo + hi) `div` 2
            found = U.map find ys
        Right (case sy of Atom _ -> VInt (U.head found); Vec _ -> VVec (CInt found))
    _ -> bad TypeErr "bin" (typeName x <> " against " <> typeName y)
  where
    keys s = case (case s of Atom c -> c; Vec c -> c) of
        CDate v -> Just (U.map fromIntegral v)
        CTime v -> Just (U.map fromIntegral v)
        c -> toFloats <$> numeric c

{- | @n mavg x@ and its kin: for each item, the average (sum, greatest,
least) of it and the n-1 items before it; fewer at the start.
-}
moving :: Text -> Value -> Value -> R Value
moving verb n x = case (n, shape x) of
    (VInt w, Just sx)
        | w < 1 -> bad TypeErr verb "the window is one item or more"
        | Just num <- numeric (colOf sx) ->
            let col = case num of
                    Ints xs -> intMoving verb w xs
                    Floats xs -> floatMoving verb w xs
             in Right (case sx of Atom _ -> colIndex col 0; Vec _ -> VVec col)
    (VInt _, _) -> bad TypeErr verb ("needs numbers, not a " <> typeName x)
    _ -> bad TypeErr verb "the left side is the size of the window"
  where
    colOf = \case Atom c -> c; Vec c -> c

{- | Integer moving windows stay in Int64: large ids and counts above 2^53
must not be rounded through Double. Nulls are skipped as the ordinary
aggregates skip them.
-}
intMoving :: Text -> Int64 -> U.Vector Int64 -> Column
intMoving verb w xs =
    case verb of
        "mavg" -> CFloat (build len averageAt)
        "msum" -> CInt (build len sumAt)
        "mmax" -> CInt (build len (extremeAt max))
        _ -> CInt (build len (extremeAt min))
  where
    len = U.length xs
    k = fromIntegral w
    lo i = max 0 (i - k + 1)
    hi i = min (i + 1) k + lo i
    sums = U.scanl' (\acc v -> acc + if v == nullInt then 0 else v) 0 xs
    nulls = U.scanl' (\acc v -> acc + if v == nullInt then 1 else 0) 0 xs
    countAt i = (hi i - lo i) - (nulls U.! hi i - nulls U.! lo i)
    sumAt i = if countAt i == 0 then nullInt else sums U.! hi i - sums U.! lo i
    averageAt i = let c = countAt i in if c == 0 then nullFloat else fromIntegral (sumAt i) / fromIntegral c
    extremeAt f i =
        let window = U.slice (lo i) (hi i - lo i) xs
            pick acc v = if v == nullInt then acc else if acc == nullInt then v else f acc v
         in U.foldl' pick nullInt window

{- | Floating-point moving windows skip nulls (NaN) the same way the
integer path skips nullInt.
-}
floatMoving :: Text -> Int64 -> U.Vector Double -> Column
floatMoving verb w xs =
    CFloat out
  where
    len = U.length xs
    k = fromIntegral w
    lo i = max 0 (i - k + 1)
    hi i = min (i + 1) k + lo i
    sums = U.scanl' (\acc v -> acc + if isNaN v then 0 else v) 0 xs
    nulls = U.scanl' (\acc v -> acc + if isNaN v then 1 else 0) 0 xs
    countAt i = (hi i - lo i) - (nulls U.! hi i - nulls U.! lo i)
    sumAt i = if countAt i == 0 then nullFloat else sums U.! hi i - sums U.! lo i
    averageAt i = let c = countAt i in if c == 0 then nullFloat else sumAt i / fromIntegral c
    extremeAt f i =
        let window = U.slice (lo i) (hi i - lo i) xs
            pick acc v = if isNaN v then acc else if isNaN acc then v else f acc v
         in U.foldl' pick nullFloat window
    out = case verb of
        "msum" -> build len sumAt
        "mavg" -> build len averageAt
        "mmax" -> build len (extremeAt max)
        _ -> build len (extremeAt min)

{- | @y lsq xs@: least squares. xs is one list of numbers or several; the
answer is the multiplier for each that brings their sum closest to y.
For a straight line, give a list of ones and the x values: the answer is
then where the line starts and its slope. Nulls where there is no single
answer. Where exactly one of the lists holds a single number throughout
(the ones of a straight line), every list is first shifted by its own
mean: the slopes do not move, the constant list takes the start of the
line, and an offset in the numbers can no longer drown the answer in
rounding.
-}
leastSquares :: Value -> Value -> R Value
leastSquares y xs = do
    ys <- case shape y of
        Just (Vec c) | Just num <- numeric c -> Right (toFloats num)
        _ -> bad TypeErr "lsq" "the left side is a list of numbers to fit"
    cols <- case xs of
        VVec c | Just num <- numeric c -> Right [toFloats num]
        VList vs -> mapM regressor (V.toList vs)
        _ -> bad TypeErr "lsq" "the right side is one list of numbers, or several in parentheses"
    let n = U.length ys
    unless (all ((== n) . U.length) cols) (bad LengthErr "lsq" "every list must be as long as the one being fitted")
    Right $ case fit n ys cols of
        Nothing -> VVec (CFloat (U.replicate (length cols) nullFloat))
        Just cs -> VVec (CFloat (U.fromList cs))
  where
    dot a b = U.sum (U.zipWith (*) a b)
    -- a list that holds one non-zero number throughout: its multiplier is
    -- where the line starts, and the fit is done around the means instead
    constCol c = U.all (== U.head c) c && U.head c /= 0
    fit n ys cols
        | n == 0 = Nothing
        | otherwise = case [i | (i, c) <- zip [0 :: Int ..] cols, constCol c] of
            [k] -> centred n k ys cols
            _ -> plain ys cols
    -- the normal equations as they stand: (X'X) b = X'y
    plain ys cols = solve [[dot a b | b <- cols] <> [dot a ys] | a <- cols]
    -- the same equations on lists shifted by their means; shifting moves no
    -- slope, and the start of the line falls out of the means
    centred n k ys cols =
        let (my, ysc) = centre n ys
            marked = [(i, constCol c, centre n c) | (i, c) <- zip [0 :: Int ..] cols]
            work = [(i, m, c) | (i, isC, (m, c)) <- marked, not isC]
            rows = [[dot a b | (_, _, b) <- work] <> [dot a ysc] | (_, _, a) <- work]
         in case solve rows of
                Nothing -> Nothing
                Just slopes ->
                    let start = (my - sum (zipWith (\s (_, m, _) -> s * m) slopes work)) / U.head (cols !! k)
                        numbered = zip (map (\(i, _, _) -> i) work) slopes
                        at i = fromMaybe start (lookup i numbered)
                     in Just [at i | i <- [0 .. length cols - 1]]
    centre n v = let m = U.sum v / fromIntegral n in (m, U.map (subtract m) v)
    regressor = \case
        VVec c | Just num <- numeric c -> Right (toFloats num)
        v -> bad TypeErr "lsq" ("cannot fit against a " <> typeName v)

{- | Solve a small system by elimination, each row being coefficients then
the right-hand side. Nothing when the rows do not pin down one answer.
-}
solve :: [[Double]] -> Maybe [Double]
solve = go []
  where
    go done [] = Just (back (reverse done))
    go done rows =
        let pivot = foldr1 (\a b -> if abs (lead a) >= abs (lead b) then a else b) rows
            lead r = case r of (h : _) -> h; [] -> 0
            others = removeFirst pivot rows
         in if abs (lead pivot) < 1e-12
                then Nothing
                else
                    let scaled = map (/ lead pivot) pivot
                        reduce r = drop 1 (zipWith (\p q -> q - lead r * p) scaled r)
                     in go (scaled : done) (map reduce others)
    removeFirst p (r : rs) = if r == p then rs else r : removeFirst p rs
    removeFirst _ [] = []
    -- rows are in triangular form, first row longest; substitute from the last up
    back = foldr (\row acc -> let coeffs = take (length acc) (drop 1 row); rhs = last row in (rhs - sum (zipWith (*) coeffs acc)) : acc) []

-- Matrices -------------------------------------------------------------------

{- | A matrix as rows of numbers, or one bare vector: a row on the left of
@mm@, a column on its right.
-}
data Mx = MatRows [U.Vector Double] | MatVec (U.Vector Double)

asMx :: Text -> Value -> R Mx
asMx verb = \case
    VList rows -> do
        rs <- mapM rowOf (V.toList rows)
        case rs of
            [] -> bad LengthErr verb "a matrix needs rows"
            (r : rest)
                | not (all ((== U.length r) . U.length) rest) -> bad LengthErr verb "the rows differ in length"
                | otherwise -> Right (MatRows rs)
    v | Just n <- numericColumn v -> Right (MatVec (toFloats n))
    v -> bad TypeErr verb ("needs a matrix or a vector of numbers, not a " <> typeName v <> " (" <> T.take 50 (renderValue v) <> ")")
  where
    rowOf = \case
        VVec c -> maybe (bad TypeErr verb "a row must be numbers") (Right . toFloats) (numeric c)
        VList xs | Just c <- fromItems (V.toList xs) -> maybe (bad TypeErr verb "a row must be numbers") (Right . toFloats) (numeric c)
        v -> bad TypeErr verb ("a row must be numbers, not a " <> typeName v)
    numericColumn = \case VVec c -> numeric c; _ -> Nothing

{- | @x mm y@: the matrix product. A matrix is a list of rows of numbers;
a bare vector on the left acts as a row, on the right as a column, so one
word covers the dot product, the matrix-vector product and the product of
matrices - the shapes d2l writes as @w@dot@x@, @X@ @w@ and @X@@W@.
-}
matrixProduct :: Value -> Value -> R Value
matrixProduct x y
    | hasDual x || hasDual y = do
        let xp = stripDuals x
            yp = stripDuals y
        mx <- asMx "mm" xp
        my <- asMx "mm" yp
        primal <- mmValue mx my
        (sx, sy) <- case (mx, my) of
            (MatVec _, MatVec _) -> Right ([SMul yp], [SMul xp])
            (MatRows _, MatVec _) -> do
                t <- transValue xp
                Right ([SOuter yp True], [SMm t True])
            (MatVec _, MatRows _) -> do
                t <- transValue yp
                Right ([SMm t False], [SOuter xp False])
            (MatRows _, MatRows _) -> do
                tx <- transValue xp
                ty <- transValue yp
                Right ([SMm ty False], [SMm tx True])
        bx <- sideBack x xp sx
        by <- sideBack y yp sy
        Right (mkDualV primal (bx <> by))
    | otherwise = asMx "mm" x >>= \mx -> asMx "mm" y >>= \my -> mmValue mx my
  where
    -- one side's edges. A whole dual takes the share as it is; a list
    -- that holds duals is routed: one node takes the whole side's
    -- gradient (one matrix product on the walk back), then hands each
    -- row-dual its own item of it.
    sideBack v side ops = case v of
        VDual d -> Right [Back (Just d) ops]
        VList xs
            | V.any isDualV xs -> do
                -- the serial is assigned on first demand, and this dual is
                -- not consumed during the forward pass (it only sits inside
                -- a back edge), so it must be forced here: left lazy, it
                -- took its serial at walk time, after the result that
                -- consumes it, and was walked first, with no gradient
                let rd = mkDualD side [Back (Just d) [STake j side] | (j, VDual d) <- zip [0 ..] (V.toList xs)]
                rd `seq` Right [Back (Just rd) ops]
        _ -> Right []

-- | The product of two matrices already read into rows or bare vectors.
mmValue :: Mx -> Mx -> R Value
mmValue mx my = case (mx, my) of
    (MatVec a, MatVec b)
        | U.length a /= U.length b -> bad LengthErr "mm" (T.pack (show (U.length a)) <> " against " <> T.pack (show (U.length b)))
        | otherwise -> Right (VFloat (dot a b))
    (MatRows a, MatVec b) -> do
        checkInner (rowLen a) (U.length b)
        let rows = V.fromList a
        Right (VVec (CFloat (U.generate (V.length rows) (\i -> dot (rows V.! i) b))))
    (MatVec a, MatRows b) -> do
        checkInner (U.length a) (length b)
        let cols = columns b
        Right (VVec (CFloat (U.generate (V.length cols) (\j -> dot a (cols V.! j)))))
    (MatRows a, MatRows b) -> do
        checkInner (rowLen a) (length b)
        let cols = columns b
        Right (VList (V.fromList [VVec (CFloat (U.generate (V.length cols) (\j -> dot r (cols V.! j)))) | r <- a]))
  where
    -- Stride the strict unboxed vectors once, without allocating the
    -- elementwise product vector that zipWith would build per dot.
    dot :: U.Vector Double -> U.Vector Double -> Double
    dot a b = go 0 0
      where
        n = U.length a
        go !i !acc
            | i == n = acc
            | otherwise = go (i + 1) (acc + U.unsafeIndex a i * U.unsafeIndex b i)
    rowLen = \case [] -> 0; (r : _) -> U.length r
    checkInner v w = unless (v == w) (bad LengthErr "mm" (T.pack (show v) <> " against " <> T.pack (show w)))
    columns :: [U.Vector Double] -> V.Vector (U.Vector Double)
    columns rows = case rows of
        [] -> V.empty
        (r : _) ->
            let rs = V.fromList rows
                nrows = V.length rs
                ncols = U.length r
             in V.generate ncols (\j -> U.generate nrows (\i -> U.unsafeIndex (rs V.! i) j))

{- | @s reshape x@: the items of x folded into the shape s, a list of
lengths read outer first, the way `shape` writes them. @2 3 reshape til 6@
is two rows of three.
-}
reshapeValue :: Value -> Value -> R Value
reshapeValue s x = case s of
    VVec (CInt dims)
        | U.null dims -> bad LengthErr "reshape" "the shape needs lengths"
        | product ds == countValue x -> Right (folded ds)
        | otherwise -> bad LengthErr "reshape" (T.pack (show (product ds)) <> " against " <> T.pack (show (countValue x)))
      where
        ds = map fromIntegral (U.toList dims) :: [Int]
        folded dims' = case (dims', x) of
            (_ : _, VVec c) | all (> 0) dims' -> nestCol dims' c 0
            _ -> nest dims' (items x)
    v -> bad TypeErr "reshape" ("the shape is a list of lengths, not a " <> typeName v)
  where
    -- a flat typed column reshapes into slices of itself, leaving the
    -- elements in place instead of boxing and rebuilding every row
    nestCol :: [Int] -> Column -> Int -> Value
    nestCol [] c _ = VVec c
    nestCol [d] c off = VVec (colSlice off d c)
    nestCol (d : rest) c off =
        let sz = product rest
         in VList (V.fromList [nestCol rest c (off + k * sz) | k <- [0 .. d - 1]])
    nest [] _ = VList V.empty
    nest [d] vs = mkList (take d vs)
    nest (d : rest) vs
        | all (> 0) (d : rest) = mkList (go d vs)
        | otherwise = mkList [nest rest (take sz (drop (k * sz) vs)) | k <- [0 .. d - 1]]
      where
        sz = product rest
        go k ys
            | k <= 0 = []
            | otherwise =
                let (chunk, more) = splitAt sz ys
                 in nest rest chunk : go (k - 1) more

-- Text ------------------------------------------------------------------------

{- | @sep vs text@: the pieces between separators. An empty separator gives
the characters one by one.
-}
splitText :: Value -> Value -> R Value
splitText sep v = case (sep, v) of
    (VText s, VText t)
        | T.null s -> Right (VVec (CText (V.fromList (map T.singleton (T.unpack t)))))
        | otherwise -> Right (VVec (CText (V.fromList (if T.null t then [] else T.splitOn s t))))
    _ -> bad TypeErr "vs" "needs a separator on the left and one text on the right"

-- | @sep sv texts@: the texts joined with the separator between them.
joinText :: Value -> Value -> R Value
joinText sep v = case (sep, v) of
    (VText s, VVec (CText ts)) -> Right (VText (T.intercalate s (V.toList ts)))
    (VText _, VList xs) | V.null xs -> Right (VText "")
    (VText _, VText t) -> Right (VText t)
    _ -> bad TypeErr "sv" "needs a separator on the left and texts on the right"

{- | @assert x@ (or @assert[message;x]@): return x when it is a true
Boolean, a non-zero non-null number, or a list whose items are all true;
otherwise fail with kind @assert@. It returns its argument so it can sit
inside an expression, the way BQN's Assert and APL's guarded checks do.
-}
assertValue :: Text -> Value -> R Value
assertValue msg x = do
    ok <- truthy x
    if ok then Right x else bad AssertErr "assert" msg
  where
    truthy = \case
        VBool b -> Right b
        VInt n -> Right (n /= 0 && n /= nullInt)
        VFloat d -> Right (not (isNaN d) && d /= 0)
        VVec c -> case c of
            CBool v -> Right (U.and v)
            CInt v -> Right (U.all (\n -> n /= 0 && n /= nullInt) v)
            CFloat v -> Right (U.all (\d -> not (isNaN d) && d /= 0) v)
            _ -> bad TypeErr "assert" ("needs booleans or numbers, not " <> typeName (VVec c))
        VList xs -> Right . and =<< mapM truthy (V.toList xs)
        _ -> bad TypeErr "assert" ("needs a truth value, not a " <> typeName x)

-- | The code of each text's first character; null for an empty text.
ordCol :: Column -> R Column
ordCol = \case
    CText v -> Right (CInt (U.generate (V.length v) (\i -> maybe nullInt (fromIntegral . fromEnum . fst) (T.uncons (v V.! i)))))
    c -> bad TypeErr "ord" ("needs text, not " <> typeName (VVec c))

-- | The one-character text for each code; an empty text where there is none.
chrCol :: Column -> R Column
chrCol = \case
    CInt v -> Right (CText (V.generate (U.length v) (\i -> let n = v U.! i in if n < 0 || n > 0x10FFFF || (n >= 0xD800 && n <= 0xDFFF) then T.empty else T.singleton (toEnum (fromIntegral n)))))
    c -> bad TypeErr "chr" ("needs whole numbers, not " <> typeName (VVec c))

textCol :: Text -> (Text -> Text) -> Column -> R Column
textCol verb f = \case
    CText v -> Right (CText (V.map f v))
    c -> bad TypeErr verb ("needs text, not " <> typeName (VVec c))

valueOf :: Value -> R Value
valueOf = \case
    VDict _ v -> Right v
    -- a table is its columns: the values of the dictionary it is
    VTable (Table cs) -> Right (VList (V.fromList (map (VVec . snd) cs)))
    v -> bad TypeErr "value" ("needs a dictionary, not a " <> typeName v)

-- The table -----------------------------------------------------------------

m1 :: (Value -> R Value) -> Maybe (Value -> R Value)
m1 = Just

d2 :: (Value -> Value -> R Value) -> Maybe (Value -> Value -> R Value)
d2 = Just

cmp :: CmpOp -> Value -> Value -> R Value
cmp op = lift2 (cmpSymbol op) (cmpCols op)

-- | Every primitive: its monadic and its dyadic meaning.
prims :: M.Map Text Prim
prims =
    M.fromList
        -- the kernel glyphs
        [ ("+", Prim Nothing (d2 (lift2 "+" addCols)))
        , ("-", Prim (m1 (lift1 "-" negCol)) (d2 subValue))
        , ("*", Prim Nothing (d2 (lift2 "*" (arith "*" (*) (*)))))
        , ("%", Prim (m1 (lift2 "%" divCols (VInt 1))) (d2 (lift2 "%" divCols)))
        , ("!", Prim (m1 tilValue) (d2 dictValue))
        , ("#", Prim (m1 (Right . VInt . fromIntegral . countValue)) (d2 takeValue))
        , ("_", Prim (m1 (lift1 "_" floorCol)) (d2 dropValue))
        , (",", Prim (m1 (\v -> Right (mkList [v]))) (d2 joinValue))
        , ("@", Prim (m1 firstValue) (d2 indexValue))
        , ("&", Prim (m1 whereValue) (d2 (lift2 "&" (extreme "&" True))))
        , ("|", Prim (m1 reverseValue) (d2 (lift2 "|" (extreme "|" False))))
        , ("=", Prim (m1 groupValue) (d2 (cmp OpEq)))
        , ("<", Prim (m1 (gradeValue "<" True)) (d2 (cmp OpLt)))
        , (">", Prim (m1 (gradeValue ">" False)) (d2 (flip (cmp OpLt))))
        , ("~", Prim (m1 (lift1 "~" notCol)) (d2 (\x y -> Right (VBool (matchValue x y)))))
        , ("?", Prim (m1 distinctValue) (d2 findValue))
        , ("^", Prim (m1 ascValue) Nothing)
        , -- comparisons with no monadic meaning
          ("<>", Prim Nothing (d2 (cmp OpNe)))
        , ("<=", Prim Nothing (d2 (cmp OpLe)))
        , (">=", Prim Nothing (d2 (flip (cmp OpLe))))
        , -- words with no kernel form: they skip nulls, or work on text or tables
          ("div", Prim Nothing (d2 (lift2 "div" (intDivCols "div" div))))
        , ("mod", Prim Nothing (d2 (lift2 "mod" (intDivCols "mod" mod))))
        , ("in", Prim Nothing (d2 inValue))
        , ("like", Prim Nothing (d2 (lift2 "like" likeCol)))
        , ("null", Prim (m1 (lift1 "null" nullCol)) Nothing)
        , ("last", Prim (m1 lastValue) Nothing)
        , ("sum", Prim (m1 sumValue) Nothing)
        , ("avg", Prim (m1 avgValue) Nothing)
        , ("min", Prim (m1 (extremeValue "min" True)) Nothing)
        , ("max", Prim (m1 (extremeValue "max" False)) Nothing)
        , ("med", Prim (m1 medValue) Nothing)
        , ("dev", Prim (m1 devValue) Nothing)
        , ("sums", Prim (m1 sumsValue) Nothing)
        , ("mins", Prim (m1 (running "mins" min)) Nothing)
        , ("maxs", Prim (m1 (running "maxs" max)) Nothing)
        , ("deltas", Prim (m1 deltasValue) Nothing)
        , ("prev", Prim (m1 (shifted (-1))) Nothing)
        , ("next", Prim (m1 (shifted 1)) Nothing)
        , ("flip", Prim (m1 flipValue) Nothing)
        , ("trans", Prim (m1 transValue) Nothing)
        , ("cols", Prim (m1 colsValue) Nothing)
        , ("meta", Prim (m1 metaValue) Nothing)
        , ("xasc", Prim Nothing (d2 (sortTable "xasc" True)))
        , ("xdesc", Prim Nothing (d2 (sortTable "xdesc" False)))
        , ("lj", Prim Nothing (d2 leftJoin))
        , ("mm", Prim Nothing (d2 matrixProduct))
        , ("reshape", Prim Nothing (d2 reshapeValue))
        , ("rotate", Prim Nothing (d2 rotateValue))
        , ("windows", Prim Nothing (d2 windowsValue))
        , ("replicate", Prim Nothing (d2 replicateValue))
        , ("assert", Prim (m1 (assertValue "condition is false")) Nothing)
        , ("catch", Prim Nothing Nothing)
        , ("outer", Prim Nothing Nothing)
        , -- first-class combinators, with one- and two-argument meanings
          ("atop", Prim Nothing Nothing)
        , ("over", Prim Nothing Nothing)
        , ("before", Prim Nothing Nothing)
        , ("after", Prim Nothing Nothing)
        , ("constant", Prim Nothing Nothing)
        , ("swap", Prim Nothing Nothing)
        , ("valences", Prim Nothing Nothing)
        , ("choose", Prim Nothing Nothing)
        , -- explicit inverse table and computational Under
          ("undo", Prim Nothing Nothing)
        , ("under", Prim Nothing Nothing)
        , ("cells", Prim Nothing Nothing)
        , ("atdepth", Prim Nothing Nothing)
        , -- numbers from a seed, and the usual maths
          ("rand", Prim (m1 (randValue 1)) (d2 seeded))
        , ("sin", maths "sin" sin)
        , ("cos", maths "cos" cos)
        , ("tan", maths "tan" tan)
        , ("tanh", maths "tanh" tanh)
        , ("asin", maths "asin" asin)
        , ("acos", maths "acos" acos)
        , ("atan", maths "atan" atan)
        , ("sinh", maths "sinh" sinh)
        , ("cosh", maths "cosh" cosh)
        , ("sqrt", maths "sqrt" sqrt)
        , ("exp", maths "exp" exp)
        , ("log", maths "log" log)
        , ("abs", Prim (m1 (lift1 "abs" absCol)) Nothing)
        , -- the slope of a function; worked by the evaluator, which can call functions
          ("grad", Prim Nothing Nothing)
        , ("shape", Prim (m1 (Right . VVec . CInt . U.fromList . map fromIntegral . shapeOf)) Nothing)
        , ("xexp", Prim Nothing (d2 (lift2 "xexp" powCols)))
        , ("xlog", Prim Nothing (d2 (lift2 "xlog" logCols)))
        , -- statistics
          ("wavg", Prim Nothing (d2 weightedAvg))
        , ("cor", Prim Nothing (d2 correlation))
        , ("bin", Prim Nothing (d2 binSearch))
        , ("mavg", Prim Nothing (d2 (moving "mavg")))
        , ("msum", Prim Nothing (d2 (moving "msum")))
        , ("mmax", Prim Nothing (d2 (moving "mmax")))
        , ("mmin", Prim Nothing (d2 (moving "mmin")))
        , ("lsq", Prim Nothing (d2 leastSquares))
        , -- text: split and join as in q, and characters as their codes
          ("vs", Prim Nothing (d2 splitText))
        , ("sv", Prim Nothing (d2 joinText))
        , ("ord", Prim (m1 (lift1 "ord" ordCol)) Nothing)
        , ("chr", Prim (m1 (lift1 "chr" chrCol)) Nothing)
        , ("upper", Prim (m1 (lift1 "upper" (textCol "upper" T.toUpper))) Nothing)
        , ("lower", Prim (m1 (lift1 "lower" (textCol "lower" T.toLower))) Nothing)
        , ("value", Prim (m1 valueOf) Nothing)
        ]

-- Duals: exact slopes --------------------------------------------------------

{- | Serials for duals, in the order they are made; the order is also a
topological order for the backward walk.
-}
{-# NOINLINE dualSerial #-}
dualSerial :: IORef Int
dualSerial = unsafePerformIO (newIORef 0)

-- | How many duals have reached each kernel with no slope through it.
{-# NOINLINE dualSeverCount #-}
dualSeverCount :: IORef (M.Map Text Int)
dualSeverCount = unsafePerformIO (newIORef M.empty)

{- | Note a severing through the IO action itself, for callers already in
IO or Eval: every call runs the action, so a closed constant like
@severR "under"@ can never be floated and shared as a CAF.
-}
{-# NOINLINE severIO #-}
severIO :: Text -> IO ()
severIO verb = modifyIORef' dualSeverCount (M.insertWith (+) verb 1)

{- | Note a severing from pure kernel code: the chain through that kernel
is not represented. The verb is kept, so the evaluator can tell a learner
which word broke the chain.
-}
{-# NOINLINE severR #-}
severR :: Text -> R ()
severR verb = unsafePerformIO (severIO verb) `seq` Right ()

{- | The same for pure guards whose verb is a constant literal: the token
makes the action depend on runtime data so it cannot be floated or shared.
-}
{-# NOINLINE severRT #-}
severRT :: Text -> Int -> R ()
severRT verb token =
    unsafePerformIO (token `seq` severIO verb) `seq` Right ()

-- | Read the sever count.
severCount :: IO Int
severCount = sum . M.elems <$> readIORef dualSeverCount

-- | Read how many severings each verb has caused, for one audit window.
severCounts :: IO (M.Map Text Int)
severCounts = readIORef dualSeverCount

{- | Serials for duals, in the order they are made; the order is also a
topological order for the backward walk. The action depends on the
arguments (it returns them), so every application runs it fresh —
GHC cannot float or share it away.
-}
{-# NOINLINE mkDualV #-}
mkDualV :: Value -> [Back] -> Value
mkDualV p bs = VDual (mkDualD p bs)

-- | The same, as the dual itself, for edges that need it directly.
{-# NOINLINE mkDualD #-}
mkDualD :: Value -> [Back] -> Dual
mkDualD p bs = unsafePerformIO $ do
    s <- atomicModifyIORef' dualSerial (\n -> (n + 1, n))
    let _ = p `seq` bs `seq` ()
    pure (Dual s p bs)

-- | The ordinary value of a dual, all the way down.
stripDuals :: Value -> Value
stripDuals = \case
    VDual d -> stripDuals (dPrimal d)
    VList xs -> VList (V.map stripDuals xs)
    VDict k v -> VDict (stripDuals k) (stripDuals v)
    v -> v

-- | Whether a value holds a dual anywhere.
hasDual :: Value -> Bool
hasDual = \case
    VDual _ -> True
    VList xs -> V.any hasDual xs
    VDict k v -> hasDual k || hasDual v
    _ -> False

{- | A dual with its chain severed and stripped: what a structural kernel
that cannot carry a gradient hands back, loudly counted.
-}
severStrip :: Text -> Value -> R Value
severStrip verb v = severR verb `seq` Right (stripDuals v)

-- | Item n of a plain value, the way @ indexes: null where there is none.
itemAt :: Value -> Int -> Value
itemAt v n = case v of
    VVec c -> colIndex c n
    VList xs -> fromMaybe (VList V.empty) (xs V.!? n)
    atom -> atom

{- | @dual@ indexed: the item keeps the chain, with an edge that scatters
its gradient back into the whole at that position. A list of indexes
gives a list of such items; anything else severs.
-}
dualAt :: Dual -> Value -> R Value
dualAt d i = case i of
    VInt n
        | n >= 0 && n < fromIntegral (countValue (dPrimal d)) -> itemD (fromIntegral n)
        | otherwise -> do
            p <- indexValue (dPrimal d) i
            severRT "@" (dSerial d) `seq` Right p
    VVec (CInt ns) ->
        if U.all (\k -> k >= 0 && fromIntegral k < countValue (dPrimal d) :: Bool) ns
            then Right (mkList (map (runItem . fromIntegral) (U.toList ns)))
            else do
                p <- indexValue (dPrimal d) i
                severRT "@" (dSerial d) `seq` Right p
    VList is -> mkList <$> mapM (dualAt d) (V.toList is)
    _ -> do
        p <- indexValue (dPrimal d) i
        severRT "@" (dSerial d) `seq` Right p
  where
    itemD n = Right (runItem n)
    runItem n = let w = dPrimal d in mkDualV (itemAt w n) [Back (Just d) [SRow n w]]

-- | Whether a value is a dual, itself.
isDualV :: Value -> Bool
isDualV = \case
    VDual _ -> True
    _ -> False

-- | The column of a value the kernels work on, a dual seen as its primal.
primalCol :: Text -> Value -> R Column
primalCol verb v = case shape (stripDuals v) of
    Just (Atom c) -> Right c
    Just (Vec c) -> Right c
    Nothing -> bad TypeErr verb ("no meaning for a " <> typeName v)

-- Share arithmetic on primal values, by the language's own kernels.

mulV :: Value -> Value -> R Value
mulV = lift2 "*" (arith "*" (*) (*))

divV :: Value -> Value -> R Value
divV = lift2 "%" divCols

negV :: Value -> R Value
negV = lift1 "-" negCol

powV :: Value -> Value -> R Value
powV = lift2 "xexp" powCols

logV :: Value -> R Value
logV = lift1 "log" (mathCol log)

sinV :: Value -> R Value
sinV = lift1 "sin" (mathCol sin)

cosV :: Value -> R Value
cosV = lift1 "cos" (mathCol cos)

tanV :: Value -> R Value
tanV = lift1 "tan" (mathCol tan)

tanhV :: Value -> R Value
tanhV = lift1 "tanh" (mathCol tanh)

sinhV :: Value -> R Value
sinhV = lift1 "sinh" (mathCol sinh)

coshV :: Value -> R Value
coshV = lift1 "cosh" (mathCol cosh)

-- | The sign of a value, as -1, 0 and 1; 0 at zero.
signV :: Value -> R Value
signV v = do
    pos <- lift2 "<" (cmpCols OpLt) (VInt 0) v
    neg <- lift2 "<" (cmpCols OpLt) v (VInt 0)
    lift2 "-" (arith "-" (-) (-)) pos neg

{- | A dual applied to a monadic kernel: the primal by the kernel, then
either wrapped with its share, detached where the answer carries no
slope, or severed.
-}
dual1 :: Text -> (Column -> R Column) -> Dual -> R Value
dual1 verb k d = do
    pc <- primalCol verb (dPrimal d)
    primal <- VVec <$> k pc
    share <- diff1 verb (dPrimal d)
    case share of
        Just ops -> Right (mkDualV primal [Back (Just d) ops])
        Nothing
            | detach1 verb -> Right primal
            | otherwise -> severR verb `seq` Right primal

{- | A dual on one side of a dyadic kernel. Both sides may be duals; a
plain side contributes no edge.
-}
dual2 :: Text -> (Column -> Column -> R Column) -> Value -> Value -> R Value
dual2 verb k x y = do
    let xp = stripDuals x
        yp = stripDuals y
    primal <- lift2 verb k xp yp
    shares <- diff2 verb xp yp
    case shares of
        Nothing
            | detach2 verb -> Right primal
            | otherwise -> severR verb `seq` Right primal
        Just (sxp, syp) -> do
            bx <- backOf x sxp primal
            by <- backOf y syp primal
            Right (mkDualV primal (bx <> by))
  where
    -- one side's edges. A whole dual takes the share as it is; a list
    -- that holds duals takes, first, its own item of the result's
    -- gradient, then the share.
    backOf v ops res = case v of
        VDual d -> Right [Back (Just d) ops]
        VList xs
            | V.any isDualV xs ->
                Right
                    [ Back (Just d) ([STake j res | countValue res > 1] ++ ops)
                    | (j, VDual d) <- zip [0 ..] (V.toList xs)
                    ]
        _ -> Right []

{- | Kernels whose answer carries no slope: the result detaches silently,
the way a comparison is data to what follows.
-}
detach1, detach2 :: Text -> Bool
detach1 v = v `elem` (["~", "_", "null", "ord", "chr", "upper", "lower", "#"] :: [Text])
detach2 v = v `elem` (["<", ">", "=", "<>", "<=", ">=", "~", "in", "like", "div", "mod"] :: [Text])

{- | The share of a monadic slope: how a gradient reaching the result
reaches the dual it came from. The shares are eager values the forward
pass already had.
-}
diff1 :: Text -> Value -> R (Maybe [ShareOp])
diff1 verb x = case verb of
    "-" -> just [SNeg]
    "%" -> do
        xx <- mulV x x
        just [SDiv xx, SNeg]
    "sqrt" -> do
        r <- lift1 "sqrt" (mathCol sqrt) x
        Just . (\s -> [SDiv s]) <$> mulV (VFloat 2.0) r
    "exp" -> Just . (\s -> [SMul s]) <$> lift1 "exp" (mathCol exp) x
    "log" -> just [SDiv x]
    "sin" -> Just . (\s -> [SMul s]) <$> cosV x
    "cos" -> Just . (\s -> [SMul s]) <$> (negV =<< sinV x)
    "tan" -> do
        -- d/dx tan x = 1 + tan^2 x
        t <- tanV x
        sq <- mulV t t
        Just . (\s -> [SMul s]) <$> lift2 "+" (arith "+" (+) (+)) (VFloat 1.0) sq
    "tanh" -> do
        -- d/dx tanh x = 1 - tanh^2 x
        t <- tanhV x
        sq <- mulV t t
        Just . (\s -> [SMul s]) <$> lift2 "-" (arith "-" (-) (-)) (VFloat 1.0) sq
    "sinh" -> Just . (\s -> [SMul s]) <$> coshV x
    "cosh" -> Just . (\s -> [SMul s]) <$> sinhV x
    "asin" -> do
        -- d/dx asin x = 1 / sqrt(1 - x^2)
        sq <- mulV x x
        d <- lift1 "sqrt" (mathCol sqrt) =<< lift2 "-" (arith "-" (-) (-)) (VFloat 1.0) sq
        Just . (\s -> [SDiv s]) <$> mulV (VFloat 1.0) d
    "acos" -> do
        -- d/dx acos x = -1 / sqrt(1 - x^2)
        sq <- mulV x x
        d <- lift1 "sqrt" (mathCol sqrt) =<< lift2 "-" (arith "-" (-) (-)) (VFloat 1.0) sq
        Just . (\s -> [SDiv s, SNeg]) <$> mulV (VFloat 1.0) d
    "atan" -> do
        -- d/dx atan x = 1 / (1 + x^2)
        sq <- mulV x x
        d <- lift2 "+" (arith "+" (+) (+)) (VFloat 1.0) sq
        Just . (\s -> [SDiv s]) <$> mulV (VFloat 1.0) d
    "abs" -> Just . (\s -> [SMul s]) <$> signV x
    _ -> Right Nothing
  where
    just ops = Right (Just ops)

-- | The shares of a dyadic slope, left and right.
diff2 :: Text -> Value -> Value -> R (Maybe ([ShareOp], [ShareOp]))
diff2 verb x y = case verb of
    "+" -> both [] []
    "-" -> both [] [SNeg]
    "*" -> both [SMul y] [SMul x]
    "%" -> do
        yy <- mulV y y
        both [SDiv y] [SDiv yy, SMul x, SNeg]
    "min" -> maskShares True
    "&" -> maskShares True
    "max" -> maskShares False
    "|" -> maskShares False
    "xexp" -> do
        p <- powV x y
        lx <- logV x
        yp <- mulV y p
        pl <- mulV p lx
        both [SDiv x, SMul yp] [SMul pl]
    "xlog" -> do
        -- x y is log y / log x: d/dx = -log y / (x (log x)^2),
        -- d/dy = 1 / (y log x), where y is the argument and x the base
        ly <- logV y
        lx <- logV x
        lx2 <- mulV lx lx
        xl2 <- mulV x lx2
        both [SMul ly, SNeg, SDiv xl2] [SDiv y, SDiv lx]
    _ -> Right Nothing
  where
    both a b = Right (Just (a, b))
    -- min picks x where x is the lesser: the mask of each side
    maskShares least = do
        let (winx, winy) = if least then (OpLe, OpLt) else (OpGe, OpGt)
        -- x wins where x<=y (min) or x>=y (max)
        mx <- lift2 (cmpSymbol winx) (cmpCols winx) x y
        my <- lift2 (cmpSymbol winy) (cmpCols winy) y x
        both [SMul mx] [SMul my]
