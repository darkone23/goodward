{- | Errors the language reports. Short and named, after ksimple: the kind,
then the verb or a brief clause.
-}
module Array.Error (
    ErrKind (..),
    EvalError (..),
    kindName,
    err,
    renderError,
    SqlError (..),
) where

import Control.Exception (Exception)
import Data.Text (Text)

data ErrKind
    = ParseErr
    | TypeErr
    | LengthErr
    | RankErr
    | NameErr
    | NyiErr
    | LimitErr
    | AssertErr
    | StoreErr
    | SysErr
    deriving (Eq, Show)

data EvalError = EvalError
    { errKind :: ErrKind
    , errMessage :: Text
    , errPos :: Maybe Int
    -- ^ character offset into the input, for parse errors
    }
    deriving (Eq, Show)

kindName :: ErrKind -> Text
kindName = \case
    ParseErr -> "parse"
    TypeErr -> "type"
    LengthErr -> "length"
    RankErr -> "rank"
    NameErr -> "name"
    NyiErr -> "nyi"
    LimitErr -> "limit"
    AssertErr -> "assert"
    StoreErr -> "store"
    SysErr -> "unexpected"

err :: ErrKind -> Text -> EvalError
err k m = EvalError k m Nothing

renderError :: EvalError -> Text
renderError e = kindName (errKind e) <> " " <> errMessage e

-- | A failure reported by the database.
newtype SqlError = SqlError Text
    deriving (Show)

instance Exception SqlError
