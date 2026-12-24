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
    sourceNumbers,
) where

import Array.Types
import Array.Value (renderValue)
import Data.Char (isAlphaNum, isDigit)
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

{- | The number literals a source text was written with, in order: each with
how many identical literals came before it. A date, a time, a boolean or a
name is not a number to scrub, and a digit that continues a name belongs to
the name. These are the numbers the console offers to a hand.
-}
sourceNumbers :: Text -> [(Int, Text)]
sourceNumbers src = go 0 '\n' []
  where
    n = T.length src
    char = T.index src
    charAt j = if j < n then char j else '\n'
    go i prev acc
        | i >= n = reverse acc
        | isDigit c && not (isName prev) =
            let end = numberEnd (i + 1)
                tok = T.take (end - i) (T.drop i src)
                nth = length (filter ((== tok) . snd) acc)
                acc' = if plain prev tok end then (nth, tok) : acc else acc
             in go end (charAt end) acc'
        | otherwise = go (i + 1) c acc
      where
        c = char i
    -- where the run of digits and dots ends, an exponent taken with it
    numberEnd j
        | j < n, isDigit (char j) || char j == '.' = numberEnd (j + 1)
        | j < n, char j == 'e' || char j == 'E' = expo (j + 1)
        | otherwise = j
    expo j
        | j < n, char j == '+' || char j == '-' = digits (j + 1)
        | otherwise = digits j
    digits j
        | j < n, isDigit (char j) = digits (j + 1)
        | otherwise = j
    -- one dot at most (a date has two), no name character or colon after
    -- (a boolean, a time), and not straight after a colon (a time's part)
    plain prev tok end =
        T.count "." tok <= 1
            && prev /= ':'
            && (end >= n || (not (isName (charAt end)) && charAt end /= ':'))
    -- the same name characters the parser reads (Array.Parse.identChar)
    isName c = isAlphaNum c || c == '_'
