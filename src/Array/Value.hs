-- | Values: construction, nulls, the match rule, and plain-text rendering.
module Array.Value (
    module Array.Types,
    nullInt,
    nullFloat,
    nullText,
    nullDate,
    nullTime,
    nullOf,
    isNullAtom,
    mkTable,
    mkList,
    fromItems,
    items,
    isAtom,
    asFun,
    colLen,
    colType,
    colIndex,
    colGather,
    colSlice,
    colConcat,
    colEmpty,
    colReplicate,
    colItems,
    tableRows,
    tableCols,
    countValue,
    matchValue,
    renderValue,
    renderAtom,
    typeName,
) where

import Array.Error
import Array.Types
import Data.Int (Int32, Int64)
import Data.List (transpose)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day (..), toGregorian)
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Numeric (showFFloat)
import Text.Printf (printf)

nullInt :: Int64
nullInt = minBound

nullFloat :: Double
nullFloat = 0 / 0

nullText :: Text
nullText = ""

nullDate, nullTime :: Int32
nullDate = minBound
nullTime = minBound

nullOf :: ColType -> Value
nullOf = \case
    TInt -> VInt nullInt
    TFloat -> VFloat nullFloat
    TBool -> VBool False
    TText -> VText nullText
    TDate -> VDate nullDate
    TTime -> VTime nullTime

isNullAtom :: Value -> Bool
isNullAtom = \case
    VInt n -> n == nullInt
    VFloat d -> isNaN d
    VText t -> T.null t
    VDate d -> d == nullDate
    VTime t -> t == nullTime
    _ -> False

isAtom :: Value -> Bool
isAtom = \case
    VVec _ -> False
    VList _ -> False
    VDict _ _ -> False
    VTable _ -> False
    VDual d -> isAtom (dPrimal d)
    _ -> True

colLen :: Column -> Int
colLen = \case
    CInt v -> U.length v
    CFloat v -> U.length v
    CBool v -> U.length v
    CText v -> V.length v
    CDate v -> U.length v
    CTime v -> U.length v

colType :: Column -> ColType
colType = \case
    CInt _ -> TInt
    CFloat _ -> TFloat
    CBool _ -> TBool
    CText _ -> TText
    CDate _ -> TDate
    CTime _ -> TTime

colEmpty :: ColType -> Column
colEmpty t = colReplicate 0 (nullOf t)

-- | A column of @n@ copies of an atom. Non-atoms give an empty int column.
colReplicate :: Int -> Value -> Column
colReplicate n = \case
    VInt x -> CInt (U.replicate n x)
    VFloat x -> CFloat (U.replicate n x)
    VBool x -> CBool (U.replicate n x)
    VText x -> CText (V.replicate n x)
    VDate x -> CDate (U.replicate n x)
    VTime x -> CTime (U.replicate n x)
    _ -> CInt U.empty

-- | Indexing never fails: out of range gives the type's null.
colIndex :: Column -> Int -> Value
colIndex c i = case c of
    CInt v -> maybe (VInt nullInt) VInt (v U.!? i)
    CFloat v -> maybe (VFloat nullFloat) VFloat (v U.!? i)
    CBool v -> maybe (VBool False) VBool (v U.!? i)
    CText v -> maybe (VText nullText) VText (v V.!? i)
    CDate v -> maybe (VDate nullDate) VDate (v U.!? i)
    CTime v -> maybe (VTime nullTime) VTime (v U.!? i)

-- | Pick elements by index; an index out of range gives a null.
colGather :: Column -> U.Vector Int -> Column
colGather c ix = case c of
    CInt v -> CInt (pick v nullInt)
    CFloat v -> CFloat (pick v nullFloat)
    CBool v -> CBool (pick v False)
    CText v -> CText (V.generate (U.length ix) (\i -> let j = ix U.! i in if j >= 0 && j < V.length v then v V.! j else nullText))
    CDate v -> CDate (pick v nullDate)
    CTime v -> CTime (pick v nullTime)
  where
    pick :: (U.Unbox a) => U.Vector a -> a -> U.Vector a
    pick v d = U.map (\j -> if j >= 0 && j < U.length v then U.unsafeIndex v j else d) ix

colSlice :: Int -> Int -> Column -> Column
colSlice from n = \case
    CInt v -> CInt (U.slice from n v)
    CFloat v -> CFloat (U.slice from n v)
    CBool v -> CBool (U.slice from n v)
    CText v -> CText (V.slice from n v)
    CDate v -> CDate (U.slice from n v)
    CTime v -> CTime (U.slice from n v)

-- | Join two columns of the same type (int joins float as float).
colConcat :: Column -> Column -> Maybe Column
colConcat a b = case (a, b) of
    (CInt x, CInt y) -> Just (CInt (x U.++ y))
    (CFloat x, CFloat y) -> Just (CFloat (x U.++ y))
    (CInt x, CFloat y) -> Just (CFloat (U.map intToFloat x U.++ y))
    (CFloat x, CInt y) -> Just (CFloat (x U.++ U.map intToFloat y))
    (CBool x, CBool y) -> Just (CBool (x U.++ y))
    (CText x, CText y) -> Just (CText (x V.++ y))
    (CDate x, CDate y) -> Just (CDate (x U.++ y))
    (CTime x, CTime y) -> Just (CTime (x U.++ y))
    _ -> Nothing

intToFloat :: Int64 -> Double
intToFloat n = if n == nullInt then nullFloat else fromIntegral n

colItems :: Column -> [Value]
colItems = \case
    CInt v -> map VInt (U.toList v)
    CFloat v -> map VFloat (U.toList v)
    CBool v -> map VBool (U.toList v)
    CText v -> map VText (V.toList v)
    CDate v -> map VDate (U.toList v)
    CTime v -> map VTime (U.toList v)

mkTable :: [(Text, Column)] -> Either EvalError Table
mkTable cs = case map (colLen . snd) cs of
    [] -> Right (Table [])
    (n : ns)
        | all (== n) ns -> Right (Table cs)
        | otherwise -> Left (err LengthErr "table columns differ in length")

tableRows :: Table -> Int
tableRows (Table cs) = case cs of
    [] -> 0
    ((_, c) : _) -> colLen c

tableCols :: Table -> [Text]
tableCols (Table cs) = map fst cs

-- | A list of values; atoms of one type become a typed vector.
mkList :: [Value] -> Value
mkList vs = maybe (VList (V.fromList vs)) VVec (fromItems vs)

-- | A typed column from atoms of one type (ints and floats mix as float).
fromItems :: [Value] -> Maybe Column
fromItems [] = Nothing
fromItems vs
    | Just xs <- traverse int vs = Just (CInt (U.fromList xs))
    | Just xs <- traverse num vs = Just (CFloat (U.fromList xs))
    | Just xs <- traverse bool vs = Just (CBool (U.fromList xs))
    | Just xs <- traverse text vs = Just (CText (V.fromList xs))
    | Just xs <- traverse date vs = Just (CDate (U.fromList xs))
    | Just xs <- traverse time vs = Just (CTime (U.fromList xs))
    | otherwise = Nothing
  where
    int = \case VInt n -> Just n; _ -> Nothing
    num = \case VInt n -> Just (intToFloat n); VFloat d -> Just d; _ -> Nothing
    bool = \case VBool b -> Just b; _ -> Nothing
    text = \case VText t -> Just t; _ -> Nothing
    date = \case VDate d -> Just d; _ -> Nothing
    time = \case VTime t -> Just t; _ -> Nothing

{- | The items of a value: elements of a vector or list, values of a
dictionary; an atom is its own single item.
-}
items :: Value -> [Value]
items = \case
    VVec c -> colItems c
    VList v -> V.toList v
    VDict _ v -> items v
    VDual d -> items (dPrimal d)
    v -> [v]

countValue :: Value -> Int
countValue = \case
    VVec c -> colLen c
    VList v -> V.length v
    VDict k _ -> countValue k
    VTable t -> tableRows t
    VDual d -> countValue (dPrimal d)
    _ -> 1

{- | Same shape and equal contents. An integer equals a float of the same
value, floats match within a relative 1e-9, nulls match nulls, and order
matters everywhere.
-}
matchValue :: Value -> Value -> Bool
matchValue a b = case (a, b) of
    (VFun _, _) -> False
    (_, VFun _) -> False
    (VDual d1, VDual d2) -> matchValue (dPrimal d1) (dPrimal d2)
    (VDual _, _) -> False
    (_, VDual _) -> False
    (VTable (Table xs), VTable (Table ys)) ->
        map fst xs == map fst ys && and (zipWith (\(_, x) (_, y) -> matchValue (VVec x) (VVec y)) xs ys)
    (VTable _, _) -> False
    (_, VTable _) -> False
    (VDict k1 v1, VDict k2 v2) -> matchValue k1 k2 && matchValue v1 v2
    (VDict _ _, _) -> False
    (_, VDict _ _) -> False
    (VVec (CInt x), VVec (CInt y)) -> x == y
    (VVec (CText x), VVec (CText y)) -> x == y
    (VVec (CBool x), VVec (CBool y)) -> x == y
    (VVec (CDate x), VVec (CDate y)) -> x == y
    (VVec (CTime x), VVec (CTime y)) -> x == y
    (VVec (CFloat x), VVec (CFloat y)) -> U.length x == U.length y && U.and (U.zipWith closeEnough x y)
    _
        | isAtom a && isAtom b -> matchAtom a b
        | isAtom a || isAtom b -> False
        | otherwise ->
            let xs = items a; ys = items b
             in length xs == length ys && and (zipWith matchValue xs ys)

matchAtom :: Value -> Value -> Bool
matchAtom a b = case (a, b) of
    (VInt x, VInt y) -> x == y
    (VInt x, VFloat y) -> closeEnough (intToFloat x) y
    (VFloat x, VInt y) -> closeEnough x (intToFloat y)
    (VFloat x, VFloat y) -> closeEnough x y
    (VBool x, VBool y) -> x == y
    (VText x, VText y) -> x == y
    (VDate x, VDate y) -> x == y
    (VTime x, VTime y) -> x == y
    _ -> False

closeEnough :: Double -> Double -> Bool
closeEnough x y
    | isNaN x || isNaN y = isNaN x && isNaN y
    | x == y = True
    | otherwise = abs (x - y) <= 1e-9 * max (abs x) (abs y)

typeName :: Value -> Text
typeName = \case
    VInt _ -> "int"
    VFloat _ -> "float"
    VBool _ -> "boolean"
    VText _ -> "text"
    VDate _ -> "date"
    VTime _ -> "time"
    VVec c -> case colType c of
        TInt -> "ints"
        TFloat -> "floats"
        TBool -> "booleans"
        TText -> "texts"
        TDate -> "dates"
        TTime -> "times"
    VList _ -> "list"
    VDict _ _ -> "dictionary"
    VTable _ -> "table"
    VFun _ -> "function"
    VDual _ -> "dual"

-- | One atom as the language writes it.
renderAtom :: Value -> Text
renderAtom = \case
    VInt n -> if n == nullInt then "0N" else T.pack (show n)
    VFloat d
        | isNaN d -> "0n"
        | isInfinite d -> if d > 0 then "0w" else "-0w"
        | d == fromIntegral (round d :: Int64) && abs d < 1e15 -> T.pack (show (round d :: Int64)) <> ".0"
        | otherwise -> trimFloat d
    VBool b -> if b then "1b" else "0b"
    VText t -> T.pack (show (T.unpack t))
    VDate d
        | d == nullDate -> "0Nd"
        | otherwise ->
            let (y, m, dd) = toGregorian (ModifiedJulianDay (40587 + fromIntegral d))
             in T.pack (printf "%04d.%02d.%02d" y m dd)
    VTime t
        | t == nullTime -> "0Nt"
        | otherwise ->
            let (s, ms) = t `divMod` 1000
                (mi, ss) = s `divMod` 60
                (h, mm) = mi `divMod` 60
             in T.pack (printf "%02d:%02d:%02d.%03d" h mm ss ms)
    v -> renderValue v

trimFloat :: Double -> Text
trimFloat d
    | magnitude < -5 || magnitude > 14 = T.pack (printf "%.6e" d)
    | otherwise =
        let t = T.dropWhileEnd (== '0') (T.pack (showFFloat (Just (max 1 (6 - magnitude))) d ""))
         in if T.last t == '.' then t <> "0" else t
  where
    -- seven significant digits, written without an exponent where that stays readable
    magnitude = floor (logBase 10 (abs d)) :: Int

-- | Plain text, in the language's own notation where it has one.
renderValue :: Value -> Text
renderValue = \case
    VVec (CBool v)
        | U.null v -> "()"
        | otherwise -> T.pack (map (\b -> if b then '1' else '0') (U.toList v)) <> "b"
    VVec c
        | colLen c == 0 -> "()"
        | colLen c == 1 -> "," <> renderAtom (colIndex c 0)
        | otherwise -> T.unwords (map renderAtom (colItems c))
    VList v -> "(" <> T.intercalate ";" (map renderValue (V.toList v)) <> ")"
    VDict k v -> "(" <> renderValue k <> ")!(" <> renderValue v <> ")"
    VTable t -> renderTable t
    VFun f -> renderFun f
    VDual d -> renderValue (dPrimal d)
    v -> renderAtom v

renderFun :: Fun -> Text
renderFun = \case
    FPrim n -> n
    FAdverb a f -> renderFun f <> (case a of Over -> "/"; Scan -> "\\"; Each -> "'")
    FLambda{} -> "{…}"
    FAtop f g -> "atop[" <> renderFun f <> ";" <> renderFun g <> "]"
    FOver f g -> "over[" <> renderFun f <> ";" <> renderFun g <> "]"
    FBefore f g -> "before[" <> renderFun f <> ";" <> renderFun g <> "]"
    FAfter f g -> "after[" <> renderFun f <> ";" <> renderFun g <> "]"
    FSwap f -> "swap[" <> renderFun f <> "]"
    FValences f g -> "valences[" <> renderFun f <> ";" <> renderFun g <> "]"
    FConstant v -> "constant[" <> renderValue v <> "]"
    FChoose f gs -> "choose[" <> renderFun f <> ";(" <> T.intercalate ";" (map renderFun gs) <> ")]"
    FCells f -> "cells[" <> renderFun f <> "]"

{- | A function operand: an actual function, or a data value used as a
constant function, as BQN does for non-function operands of combinators.
-}
asFun :: Value -> Fun
asFun = \case
    VFun f -> f
    v -> FConstant v

renderTable :: Table -> Text
renderTable (Table cs) =
    let cell v = case v of VText t -> t; _ -> renderAtom v
        shown = [name : map cell (colItems c) | (name, c) <- cs]
        widths = map (maximum . map T.length) shown
        padded = [map (T.justifyLeft w ' ') col | (w, col) <- zip widths shown]
        rows = map (T.stripEnd . T.intercalate " ") (transpose padded)
     in case rows of
            [] -> "(empty table)"
            (h : rest) -> T.intercalate "\n" (h : T.replicate (T.length h) "-" : rest)
