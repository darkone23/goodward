-- | Which names a stored table may have.
module Array.Store.Names (checkTableName) where

import Array.Error
import Array.Parse (dyadicWords, symbolVerbs)
import Array.Prim (prims)
import Data.Char (isAsciiLower, isDigit)
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T

{- | Lower-case letters, digits and underscores, starting with a letter, and
not a word the language already uses. Names starting with an underscore
are kept for the program's own tables.
-}
checkTableName :: Text -> Either EvalError ()
checkTableName name
    | T.null name = no "a table needs a name"
    | T.head name == '_' = no (name <> " is reserved")
    | not (isAsciiLower (T.head name)) || T.any (not . ok) name = no (name <> ": use lower-case letters, digits and underscores, starting with a letter")
    | name `elem` taken = no (name <> " is a word of the language")
    | otherwise = Right ()
  where
    ok c = isAsciiLower c || isDigit c || c == '_'
    no = Left . err NameErr
    taken =
        M.keys prims
            <> symbolVerbs
            <> dyadicWords
            <> ["select", "update", "explain", "from", "by", "where", "save", "drop", "tables", "load"]
            <> ["til", "count", "first", "reverse", "group", "iasc", "idesc", "not", "distinct", "asc", "desc", "enlist", "floor", "neg", "key"]
