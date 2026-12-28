{- | What the language needs from storage, as a record of functions. The
evaluator and the query planner see only this.
-}
module Array.Store.Api (
    CmpOp (..),
    Pushed (..),
    AggOp (..),
    GroupKey (..),
    GroupAgg (..),
    supportsAgg,
    StoreApi (..),
    cmpSymbol,
    cmpFromSymbol,
    flipCmp,
) where

import Array.Error
import Array.Types
import Data.Text (Text)

data CmpOp = OpEq | OpNe | OpLt | OpGt | OpLe | OpGe
    deriving (Eq, Show)

cmpSymbol :: CmpOp -> Text
cmpSymbol = \case
    OpEq -> "="
    OpNe -> "<>"
    OpLt -> "<"
    OpGt -> ">"
    OpLe -> "<="
    OpGe -> ">="

cmpFromSymbol :: Text -> Maybe CmpOp
cmpFromSymbol = \case
    "=" -> Just OpEq
    "<>" -> Just OpNe
    "<" -> Just OpLt
    ">" -> Just OpGt
    "<=" -> Just OpLe
    ">=" -> Just OpGe
    _ -> Nothing

-- | The same comparison with its operands swapped.
flipCmp :: CmpOp -> CmpOp
flipCmp = \case
    OpLt -> OpGt
    OpGt -> OpLt
    OpLe -> OpGe
    OpGe -> OpLe
    o -> o

-- | A @column op constant@ filter that the store applies while scanning.
data Pushed = Pushed {pCol :: Text, pOp :: CmpOp, pConst :: Value}
    deriving (Show)

-- | A grouped aggregate the store can compute in one pass.
data AggOp = AggSum | AggAvg | AggMin | AggMax | AggCount
    deriving (Eq, Show)

data GroupKey = GroupKey {gkName :: Text, gkColumn :: Text}
    deriving (Eq, Show)

data GroupAgg = GroupAgg {gaName :: Text, gaColumn :: Text, gaOp :: AggOp}
    deriving (Eq, Show)

{- | Whether the store paths can compute this aggregate over this column
type with the language's null and empty-table rules. Bool min/max is
left to the evaluator (its empty-column answer is the identity, not null).
-}
supportsAgg :: AggOp -> ColType -> Bool
supportsAgg op ty = case op of
    AggCount -> True
    AggSum -> ty `elem` [TInt, TFloat, TBool]
    AggAvg -> ty `elem` [TInt, TFloat, TBool]
    AggMin -> ty /= TBool
    AggMax -> ty /= TBool

data StoreApi = StoreApi
    { storeTables :: IO [Text]
    -- ^ stored table names, without those starting with an underscore
    , storeSchema :: Text -> IO (Maybe [(Text, ColType)])
    , storeCount :: Text -> [Pushed] -> IO Int
    , storeScan :: Text -> [Text] -> [Pushed] -> IO Table
    -- ^ table, columns wanted, filters
    , storeGroup :: Text -> [Pushed] -> [GroupKey] -> [GroupAgg] -> IO Table
    -- ^ keys then aggregates, grouped and sorted like the evaluator
    , storeSave :: Text -> Table -> IO (Either EvalError ())
    , storeDrop :: Text -> IO (Either EvalError ())
    , storeLoadFile :: FilePath -> IO (Either EvalError Table)
    }
