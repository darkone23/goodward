{- | The syntax tree (defined in "Array.Types") and two readings of it: the
names an expression mentions, and the expression written back as text.
-}
module Array.Syntax (
    Adverb (..),
    Expr (..),
    QueryKind (..),
    Query (..),
    exprNames,
    queryNames,
    renderExpr,
) where

import Array.Types
import Array.Value (renderValue)
import Data.Text (Text)
import Data.Text qualified as T

-- | Every name an expression mentions, left to right, lambdas included.
exprNames :: Expr -> [Text]
exprNames = \case
    ELit _ -> []
    EVar v -> [v]
    EVecLit es -> concatMap exprNames es
    EMonad f x -> exprNames f <> exprNames x
    EDyad x f y -> exprNames x <> exprNames f <> exprNames y
    EAdverb _ e -> exprNames e
    ELambda _ b -> exprNames b
    ECall f as -> exprNames f <> concatMap exprNames as
    EAssign _ e -> exprNames e
    ESeq es -> concatMap exprNames es
    EQuery q -> queryNames q
    EExplain q -> queryNames q
    ESave _ -> []
    EDrop _ -> []

queryNames :: Query -> [Text]
queryNames q =
    concatMap (exprNames . snd) (qCols q)
        <> concatMap (exprNames . snd) (qBy q)
        <> exprNames (qFrom q)
        <> concatMap exprNames (qWhere q)

-- | An expression as text that parses back to the same tree.
renderExpr :: Expr -> Text
renderExpr = \case
    ELit v -> renderValue v
    EVar v -> v
    EVecLit es -> "(" <> T.intercalate ";" (map renderExpr es) <> ")"
    EMonad f x -> renderExpr f <> sep f <> renderExpr x
    EDyad x f y -> noun x <> " " <> renderExpr f <> " " <> renderExpr y
    EAdverb a e -> renderExpr e <> (case a of Over -> "/"; Scan -> "\\"; Each -> "'")
    ELambda ps b -> "{" <> (if ps `elem` [["x"], ["x", "y"], ["x", "y", "z"]] then "" else "[" <> T.intercalate ";" ps <> "] ") <> renderExpr b <> "}"
    ECall f as -> noun f <> "[" <> T.intercalate ";" (map renderExpr as) <> "]"
    EAssign n e -> n <> ": " <> renderExpr e
    ESeq es -> T.intercalate "; " (map renderExpr es)
    EQuery q -> renderQuery q
    EExplain q -> "explain " <> renderQuery q
    ESave n -> "save " <> n
    EDrop n -> "drop " <> n
  where
    noun e = case e of
        ELit _ -> renderExpr e
        EVar _ -> renderExpr e
        EVecLit _ -> renderExpr e
        ELambda _ _ -> renderExpr e
        _ -> "(" <> renderExpr e <> ")"
    sep f = case f of
        EVar v | T.all (`elem` ("+-*%!#_,@&|=<>~?^" :: String)) v -> ""
        EAdverb _ _ -> ""
        _ -> " "

renderQuery :: Query -> Text
renderQuery q =
    T.unwords . filter (not . T.null) $
        [ case qKind q of Select -> "select"; Update -> "update"
        , list (qCols q)
        , if null (qBy q) then "" else "by " <> list (qBy q)
        , "from " <> renderExpr (qFrom q)
        , if null (qWhere q) then "" else "where " <> T.intercalate ", " (map renderExpr (qWhere q))
        ]
  where
    list = T.intercalate ", " . map (\(n, e) -> maybe "" (<> ": ") n <> renderExpr e)
