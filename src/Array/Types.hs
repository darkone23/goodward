{- | The data types of the language: values and the syntax tree. They live in
one module because a function value holds syntax and a literal holds a value.
-}
module Array.Types (
    Column (..),
    Table (..),
    Value (..),
    Fun (..),
    ColType (..),
    Adverb (..),
    Expr (..),
    QueryKind (..),
    Query (..),
) where

import Data.Int (Int32, Int64)
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U

-- | A typed vector. Numbers are unboxed.
data Column
    = CInt !(U.Vector Int64)
    | CFloat !(U.Vector Double)
    | CBool !(U.Vector Bool)
    | CText !(V.Vector Text)
    | CDate !(U.Vector Int32)
    | CTime !(U.Vector Int32)
    deriving (Eq, Show)

-- | Named columns in order; all the same length.
newtype Table = Table [(Text, Column)]
    deriving (Eq, Show)

data ColType = TInt | TFloat | TBool | TText | TDate | TTime
    deriving (Eq, Show)

data Value
    = VInt !Int64
    | VFloat !Double
    | VBool !Bool
    | VText !Text
    | -- | days since 1970-01-01
      VDate !Int32
    | -- | milliseconds since midnight
      VTime !Int32
    | VVec !Column
    | VList !(V.Vector Value)
    | -- | keys and values, equal count
      VDict Value Value
    | VTable !Table
    | VFun !Fun
    deriving (Eq, Show)

data Fun
    = -- | a primitive, by name
      FPrim Text
    | FAdverb Adverb Fun
    | -- | parameters, body, and the names it remembers from where it was made
      FLambda [Text] Expr (M.Map Text Value)
    deriving (Eq, Show)

data Adverb = Over | Scan | Each
    deriving (Eq, Show)

data Expr
    = ELit Value
    | EVar Text
    | -- | @(a;b;c)@
      EVecLit [Expr]
    | -- | @f x@
      EMonad Expr Expr
    | -- | @x f y@, stored as left, verb, right
      EDyad Expr Expr Expr
    | EAdverb Adverb Expr
    | ELambda [Text] Expr
    | -- | @f[x;y]@
      ECall Expr [Expr]
    | EAssign Text Expr
    | -- | statements in order; the value is the last one's
      ESeq [Expr]
    | EQuery Query
    | EExplain Query
    | ESave Text
    | EDrop Text
    deriving (Eq, Show)

data QueryKind = Select | Update
    deriving (Eq, Show)

data Query = Query
    { qKind :: QueryKind
    , qCols :: [(Maybe Text, Expr)]
    , qBy :: [(Maybe Text, Expr)]
    , qFrom :: Expr
    , qWhere :: [Expr]
    }
    deriving (Eq, Show)
