{- | The data types of the language: values and the syntax tree. They live in
one module because a function value holds syntax and a literal holds a value.
-}
module Array.Types (
    Column (..),
    Table (..),
    Value (..),
    Dual (..),
    Back (..),
    ShareOp (..),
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
    | {- | a dual: a value that remembers how it was made, for exact
      slopes. The primal is the ordinary value; the backs say, for each
      dual it was made from, how a gradient flowing into this one
      reaches that one (see 'ShareOp').
      -}
      VDual !Dual
    deriving (Eq, Show)

{- | A dual: its serial (its place in the order duals were made, which is
also a topological order for the backward walk), its ordinary value,
and the edges back to the duals it was made from.
-}
data Dual = Dual
    { dSerial :: !Int
    , dPrimal :: Value
    , dBacks :: [Back]
    }
    deriving (Eq, Show)

{- | One edge of the graph: the parent dual (nothing, for a constant),
and how a gradient reaching this dual is turned into the parent's share.
-}
data Back = Back
    { backTo :: Maybe Dual
    , backOps :: [ShareOp]
    }
    deriving (Eq, Show)

{- | One step of a share, applied to a gradient z. The steps run in order.
All are eager transforms with values the forward pass already computed;
the backward walk applies them with the language's own kernels.
-}
data ShareOp
    = -- | z times a value
      SMul !Value
    | -- | z divided by a value
      SDiv !Value
    | -- | z negated
      SNeg
    | {- | z reduced to the shape of a value: summed whole, summed by
      column, or taken as it is, as the two shapes say
      -}
      SSumDown !Value
    | -- | z scattered into a zeros shape of a value, at one row
      SRow !Int !Value
    | {- | the outer product of z with a value: @True@ makes z the left
      (column) factor, @False@ the right (row) factor
      -}
      SOuter !Value !Bool
    | {- | a matrix product of z with a value; @True@ puts the value on
      the left, @False@ on the right
      -}
      SMm !Value !Bool
    | -- | z transposed
      STrans
    | {- | item @i@ of z, z being shaped like the value: one row of a
      gradient on its way to the row it belongs to
      -}
      STake !Int !Value
    deriving (Eq, Show)

data Fun
    = -- | a primitive, by name
      FPrim Text
    | FAdverb Adverb Fun
    | -- | parameters, body, and the names it remembers from where it was made
      FLambda [Text] Expr (M.Map Text Value)
    | -- | first-class combinators: each takes one or two arguments
      FAtop Fun Fun
    | FOver Fun Fun
    | FBefore Fun Fun
    | FAfter Fun Fun
    | FSwap Fun
    | FValences Fun Fun
    | FConstant Value
    | FChoose Fun [Fun]
    | -- | cells[f]: apply f to each major cell of one value
      FCells Fun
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
