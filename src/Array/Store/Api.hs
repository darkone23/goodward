{- | What the language needs from storage, as a record of functions. The
evaluator and the query planner see only this.
-}
module Array.Store.Api (
    CmpOp (..),
    Pushed (..),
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

data StoreApi = StoreApi
    { storeTables :: IO [Text]
    -- ^ stored table names, without those starting with an underscore
    , storeSchema :: Text -> IO (Maybe [(Text, ColType)])
    , storeCount :: Text -> [Pushed] -> IO Int
    , storeScan :: Text -> [Text] -> [Pushed] -> IO Table
    -- ^ table, columns wanted, filters
    , storeSave :: Text -> Table -> IO (Either EvalError ())
    , storeDrop :: Text -> IO (Either EvalError ())
    , storeLoadFile :: FilePath -> IO (Either EvalError Table)
    }
