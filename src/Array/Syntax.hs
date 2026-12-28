{- | The syntax tree (defined in "Array.Types") and two readings of it: the
names an expression mentions, and the expression written back as text.
-}
module Array.Syntax (
    Adverb (..),
    Expr (..),
    QueryKind (..),
    Query (..),
    Step (..),
    exprNames,
    queryNames,
    renderExpr,
    sourceNumbers,
    sourceNumberSpans,
    matchSpans,
    stepRuleFor,
) where

import Array.Types
import Array.Value (countValue, isAtom, renderValue)
import Data.Char (isAlphaNum, isDigit, isSpace)
import Data.Text (Text)
import Data.Text qualified as T

{- | One step of an evaluation, as the console and the teaching pages show
it: the expression that was applied with its value, a plain phrase naming
the rule that fired, and the character span of the subexpression in the
source statement (when the formatter can line it up). The source itself is
carried so a step can point at it even after the page has swapped.
-}
data Step = Step
    { stText :: Text
    , stValue :: Value
    , stRule :: Text
    , stSpan :: Maybe (Int, Int)
    , stSource :: Text
    }
    deriving (Eq, Show)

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

{- | Tokens of a source text with their character spans, ignoring
whitespace and parentheses (the formatter adds grouping parentheses that
may not be in the source). Used only to line steps up with the source a
learner typed; it is deliberately forgiving about spacing and grouping.
-}
data SrcToken = SrcToken
    { tokText :: Text
    , tokStart :: Int
    , tokEnd :: Int
    }

sourceTokens :: Text -> [SrcToken]
sourceTokens src = go 0 []
  where
    n = T.length src
    at = T.index src
    go i acc
        | i >= n = reverse acc
        | isSpace c = go (i + 1) acc
        | c == '(' || c == ')' = go (i + 1) acc
        | c == '"' =
            let j = stringEnd (i + 1)
             in go j (SrcToken (T.take (j - i) (T.drop i src)) i j : acc)
        | isWordChar c =
            let j = wordEnd (i + 1)
             in go j (SrcToken (T.take (j - i) (T.drop i src)) i j : acc)
        | otherwise = go (i + 1) (SrcToken (T.singleton c) i (i + 1) : acc)
      where
        c = at i
    isWordChar c = isAlphaNum c || c == '_' || c == '.'
    wordEnd j
        | j < n && isWordChar (at j) = wordEnd (j + 1)
        | otherwise = j
    stringEnd j
        | j >= n = n
        | at j == '\\' = stringEnd (min n (j + 2))
        | at j == '"' = j + 1
        | otherwise = stringEnd (j + 1)

{- | For each rendered step expression in evaluation order, the span of the
matching subexpression in the source. Parentheses and whitespace are
ignored when matching; when a subexpression occurs twice, the rightmost
still-unused occurrence wins, since evaluation runs right to left.
-}
matchSpans :: Text -> [Text] -> [Maybe (Int, Int)]
matchSpans src = go []
  where
    toks = sourceTokens src
    go _ [] = []
    go used (e : rest) =
        let want = map tokText (sourceTokens e)
            cands = matches want
            fresh = [sp | sp <- cands, sp `notElem` used]
            pick = case reverse fresh of
                (sp : _) -> Just sp
                [] -> case reverse cands of
                    (sp : _) -> Just sp
                    [] -> Nothing
         in pick : go (maybe used (: used) pick) rest
    matches want
        | null want = []
        | otherwise = [spanOf seg | seg <- windows (length want) toks, map tokText seg == want]
    spanOf seg = case (seg, reverse seg) of
        (firstTok : _, lastTok : _) -> (tokStart firstTok, tokEnd lastTok)
        _ -> (0, 0)
    windows k xs = case splitAt k xs of
        (prefix, _) -> if length prefix < k then [] else prefix : windows k (drop 1 xs)

{- | One honest phrase naming the rule that fired in a step: monadic verb
taking its whole right side, dyad right-to-left, scalar extension, a fold
or scan or each, a call or an index. What happens inside a function is not
listed as a step, as the stepping rule says.
-}
stepRuleFor :: Expr -> Maybe Value -> [Value] -> Text
stepRuleFor e mfun args = case e of
    EMonad f _ -> case f of
        EAdverb Over g -> "fold " <> label g <> "/: combines the items right to left"
        EAdverb Scan g -> "scan " <> label g <> "\\: keeps every step"
        EAdverb Each g -> "each " <> label g <> "': runs on every item"
        _ -> "monadic " <> label f <> " takes its whole right side"
    EDyad _ f _ -> case args of
        [x, y]
            | isAtom x /= isAtom y -> "scalar extension: one atom meets every item"
            | isAtom x && isAtom y -> "dyad " <> label f <> " on two atoms, right side first"
            | countValue x /= countValue y -> "dyad " <> label f <> ": shapes meet by row and column"
            | otherwise -> "dyad " <> label f <> " item by item, right side first"
        _ -> "dyad " <> label f <> " with its whole right side"
    ECall f _ -> case mfun of
        Just (VFun _) -> "call " <> label f <> " with its arguments"
        _ -> "index " <> label f <> " with its argument"
    _ -> "evaluated"
  where
    label = \case
        EVar v -> v
        EAdverb a v -> label v <> case a of Over -> "/"; Scan -> "\\"; Each -> "'"
        other -> renderExpr other

{- | The number literals a source text was written with, in order: each with
how many identical literals came before it. A date, a time, a boolean or a
name is not a number to scrub, and a digit that continues a name belongs to
the name. These are the numbers the console offers to a hand.
-}
sourceNumbers :: Text -> [(Int, Text)]
sourceNumbers src = go [] (sourceNumberSpans src)
  where
    go _ [] = []
    go seen ((_, _, tok) : rest) =
        let nth = length (filter (== tok) seen)
         in (nth, tok) : go (tok : seen) rest

{- | The same number literals with their character span in the source, so a
control can rewrite one literal without depending on repeated text.
-}
sourceNumberSpans :: Text -> [(Int, Int, Text)]
sourceNumberSpans src = reverse (go 0 '\n' [])
  where
    n = T.length src
    char = T.index src
    charAt j = if j < n then char j else '\n'
    go i prev acc
        | i >= n = acc
        | c == '-' && i + 1 < n && isDigit (charAt (i + 1)) && signPrev prev =
            let end = numberEnd (i + 2)
                tok = T.take (end - i) (T.drop i src)
                acc' = if plain prev tok end then (i, end, tok) : acc else acc
             in go end (charAt end) acc'
        | isDigit c && not (isName prev) =
            let end = numberEnd (i + 1)
                tok = T.take (end - i) (T.drop i src)
                acc' = if plain prev tok end then (i, end, tok) : acc else acc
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
    -- a minus is the literal's sign unless it follows a name, a constant,
    -- @)@ or @]@ with no space, the by-now rule of Array.Parse
    signPrev prev = not (isName prev) && prev /= ')' && prev /= ']'
