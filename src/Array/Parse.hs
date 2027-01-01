{- | Text to syntax tree.

The shape is ksimple's: read a term; a verb first applies monadically to
the rest; a noun first, if anything follows, takes the next verb dyadically
with the rest. Everything else here is literals and the query form.
-}
module Array.Parse (
    parseExpr,
    symbolVerbs,
    dyadicWords,
) where

import Array.Error
import Array.Syntax (exprNames)
import Array.Value
import Control.Monad (void, when)
import Control.Monad.Trans.Reader (ReaderT, ask, runReaderT)
import Data.Char (isAlpha, isAlphaNum, isDigit, isSpace)
import Data.Int (Int32)
import Data.List.NonEmpty qualified as NE
import Data.Maybe (fromMaybe, isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (Day (..), fromGregorianValid)
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U
import Data.Void (Void)
import Text.Megaparsec
import Text.Megaparsec.Char

-- | The parser, carrying the whole input so it can look one character back.
type P = ReaderT Text (Parsec Void Text)

-- | Symbol verbs, longest first.
symbolVerbs :: [Text]
symbolVerbs = ["<>", "<=", ">=", "+", "-", "*", "%", "!", "#", "_", ",", "@", "&", "|", "=", "<", ">", "~", "?", "^"]

-- | Words that are dyadic when a noun stands on their left.
dyadicWords :: [Text]
dyadicWords = ["like", "lj", "mm", "reshape", "rotate", "windows", "replicate", "xasc", "xdesc", "div", "mod", "in", "vs", "sv", "xexp", "xlog", "wavg", "cor", "bin", "mavg", "msum", "mmax", "mmin", "lsq"]

reserved :: [Text]
reserved = ["select", "update", "explain", "from", "by"]

{- | Where an expression ends early: at a comma (inside query lists) and at
the query words that may follow it.
-}
data Stop = Stop {stopComma :: Bool, stopWords :: [Text], stopValence :: Bool}

noStop :: Stop
noStop = Stop False [] False

sc :: P ()
sc = void (takeWhileP Nothing (\c -> c == ' ' || c == '\t' || c == '\n' || c == '\r'))

identStart, identChar :: Char -> Bool
identStart = isAlpha
identChar c = isAlphaNum c || c == '_'

name :: P Text
name = T.cons <$> satisfy identStart <*> takeWhileP Nothing identChar <?> "name"

keyword :: Text -> P ()
keyword k = try (string k *> notFollowedBy (satisfy identChar)) *> sc

parseExpr :: Text -> Either EvalError Expr
parseExpr input
    | T.null (T.strip input) = Left (EvalError ParseErr "nothing to run" (Just 0))
    | "/" `T.isPrefixOf` T.stripStart input && isComment = Left (EvalError ParseErr "nothing to run" (Just 0))
    | otherwise = case parse (runReaderT (sc *> statement <* eof) input) "" input of
        Right e -> Right e
        Left bundle ->
            let e = NE.head (bundleErrors bundle)
                msg = T.intercalate "; " (filter (not . T.null) (map T.strip (T.lines (T.pack (parseErrorTextPretty e)))))
             in Left (EvalError ParseErr msg (Just (errorOffset e)))
  where
    isComment = case T.uncons (T.drop 1 (T.stripStart input)) of
        Nothing -> True
        Just (c, _) -> c == ' '

statement :: P Expr
statement = sequenced one
  where
    one =
        choice
            [ ESave <$> (keyword "save" *> name <* sc)
            , EDrop <$> (keyword "drop" *> name <* sc)
            , expr noStop
            ]

-- | One statement, or several with @;@ between them.
sequenced :: P Expr -> P Expr
sequenced one = do
    first <- one
    rest <- many (try (char ';' *> sc *> one))
    _ <- optional (char ';' *> sc)
    pure (if null rest then first else ESeq (first : rest))

endsHere :: Stop -> P Bool
endsHere st =
    option False . lookAhead . try $
        True
            <$ choice
                ( [eof, void (oneOf [')', ']', '}', ';'])]
                    <> [void (char ',') | stopComma st]
                    <> [void (try (string "||")) | stopValence st]
                    <> [try (string w *> notFollowedBy (satisfy identChar)) | w <- stopWords st]
                )

expr :: Stop -> P Expr
expr st = assignment <|> chain
  where
    assignment = try (EAssign <$> (name <* sc <* char ':' <* notFollowedBy (char ':') <* sc)) <*> expr st
    chain = do
        t <- term st
        end <- endsHere st
        if end
            then pure t
            else
                if isVerb t
                    then EMonad t <$> operand
                    else do
                        mv <- optional (try (dyadVerb st))
                        case mv of
                            Just v -> do
                                done <- endsHere st
                                when done (fail "a verb needs something on its right")
                                EDyad t v <$> operand
                            Nothing -> EMonad t <$> operand
    -- A bare verb is a noun only when it is a whole expression, as in @f[+;x]@.
    operand = do
        r <- expr st
        when (isVerb r) (fail "a verb needs something on its right")
        pure r

-- | A symbol, alone or under adverbs, is a verb; everything else is a noun.
isVerb :: Expr -> Bool
isVerb = \case
    EVar s -> s `elem` symbolVerbs
    EAdverb _ e -> isVerb e
    _ -> False

symbolVerb :: Stop -> P Expr
symbolVerb st = do
    s <- choice (map string symbolVerbs) <?> "verb"
    when (stopComma st && s == ",") (fail "comma")
    pure (EVar s)

dyadVerb :: Stop -> P Expr
dyadVerb st = do
    number <- negativeNumberAhead
    when number (fail "a negative number")
    -- a verb followed at once by a bracket is being called, as in ?[a;b;c], not standing between two things
    (adverbs =<< (symbolVerb st <|> word)) <* notFollowedBy (char '[') <* sc
  where
    {- As in q: a minus is part of a negative constant when it is
    immediately next to a positive constant (no space between), except
    that it is the subtract verb when the token immediately to its left
    is a name, a constant, @)@ or @]@ with no space between. So
    @3.5 -1@ is a numeric list and @x -1@ applies x to -1, while
    @3.5-1@, @x-1@, @x - 1@ and @(a+b)- 1@ subtract. -}
    negativeNumberAhead = do
        here <- getOffset
        full <- ask
        ahead <- optional (lookAhead (try (char '-' *> satisfy isDigit)))
        pure (isJust ahead && here > 0 && isSpace (T.index full (here - 1)))
    word = try $ do
        w <- name
        if w `elem` dyadicWords then pure (EVar w) else fail "not a dyadic word"

adverbs :: Expr -> P Expr
adverbs e =
    option e $ do
        a <- choice [Over <$ char '/', Scan <$ char '\\', Each <$ char '\'']
        adverbs (EAdverb a e)

calls :: Expr -> P Expr
calls e =
    option e $ do
        args <- between (char '[' *> sc) (char ']') (expr noStop `sepBy` (char ';' *> sc))
        calls (ECall e args)

term :: Stop -> P Expr
term st = (base >>= adverbs >>= calls) <* sc
  where
    base =
        choice
            [ parens
            , lambda
            , ELit <$> literalRun
            , named
            , symbolVerb st
            ]
    parens = do
        es <- between (char '(' *> sc) (char ')') (expr noStop `sepBy` (char ';' *> sc))
        pure $ case es of
            [] -> ELit (VList V.empty)
            [e] -> e
            _ -> EVecLit es
    lambda = do
        _ <- char '{' *> sc
        -- q's two ways to name parameters: @{[a;b] …}@ says them, and
        -- without that they are whichever of x, y, z the body uses
        (ps1, b1) <- lambdaHalf True
        other <- optional (try (string "||" *> sc *> lambdaHalf False))
        _ <- char '}'
        case other of
            Nothing -> pure (ELambda ps1 b1)
            Just (ps2, b2) -> do
                when (length ps1 /= 1) (fail "the monadic body of a valenced lambda takes one parameter")
                when (length ps2 /= 2) (fail "the dyadic body of a valenced lambda takes two parameters")
                pure (ECall (EVar "valences") [ELambda ps1 b1, ELambda ps2 b2])
    lambdaHalf stopBar = do
        given <- optional (between (char '[' *> sc) (char ']' *> sc) ((name <* sc) `sepBy` (char ';' *> sc)))
        body <- sequenced (expr noStop{stopValence = stopBar})
        pure (fromMaybe (lambdaParams body) given, body)
    named = do
        w <- lookAhead name
        if
            | w `elem` stopWords st -> fail ("unexpected " <> T.unpack w)
            | w == "select" -> name *> sc *> (EQuery <$> selectQuery st)
            | w == "update" -> name *> sc *> (EQuery <$> updateQuery st)
            | w == "explain" -> name *> sc *> keyword "select" *> (EExplain <$> selectQuery st)
            | w `elem` reserved -> fail ("unexpected " <> T.unpack w)
            | otherwise -> EVar <$> name

-- | Parameters of a lambda are whichever of x, y, z its body uses.
lambdaParams :: Expr -> [Text]
lambdaParams body
    | "z" `elem` used = ["x", "y", "z"]
    | "y" `elem` used = ["x", "y"]
    | otherwise = ["x"]
  where
    used = exprNames' body
    -- names used directly, not inside a nested lambda
    exprNames' = \case
        ELambda _ _ -> []
        EMonad f x -> exprNames' f <> exprNames' x
        EDyad x f y -> exprNames' x <> exprNames' f <> exprNames' y
        EVecLit es -> concatMap exprNames' es
        EAdverb _ e -> exprNames' e
        ECall f as -> exprNames' f <> concatMap exprNames' as
        EAssign _ e -> exprNames' e
        ESeq es -> concatMap exprNames' es
        -- a query's names are mostly columns, which are not parameters
        EQuery _ -> []
        EExplain _ -> []
        e -> exprNames e

comma :: P ()
comma = char ',' *> sc

columnList :: Stop -> P [(Maybe Text, Expr)]
columnList st = column `sepBy1` comma
  where
    column = (,) <$> optional (try (name <* sc <* char ':' <* sc)) <*> chainOnly
    chainOnly = expr st

selectQuery :: Stop -> P Query
selectQuery outer = do
    let nextIs w = option False (True <$ lookAhead (try (string w *> notFollowedBy (satisfy identChar))))
    noCols <- (||) <$> nextIs "from" <*> nextIs "by"
    cols <- if noCols then pure [] else columnList (Stop True ["by", "from"] False)
    by <- option [] (keyword "by" *> columnList (Stop True ["from"] False))
    (from, wh) <- fromWhere outer
    pure (Query Select cols by from wh)

updateQuery :: Stop -> P Query
updateQuery outer = do
    cols <- columnList (Stop True ["from"] False)
    (from, wh) <- fromWhere outer
    pure (Query Update cols [] from wh)

fromWhere :: Stop -> P (Expr, [Expr])
fromWhere outer = do
    keyword "from" <?> "from"
    from <- expr (Stop (stopComma outer) ("where" : stopWords outer) (stopValence outer))
    wh <- option [] (keyword "where" *> (expr (Stop True (stopWords outer) (stopValence outer)) `sepBy1` comma))
    pure (from, wh)

-- Literals -----------------------------------------------------------------

-- | One literal, or several of one kind side by side making a vector.
literalRun :: P Value
literalRun = do
    first <- literal
    more <- many (try (takeWhile1P Nothing isSpace *> literal))
    case more of
        [] -> pure first
        _ -> case traverse atomOf (first : more) >>= fromItems of
            Just col -> pure (VVec col)
            Nothing -> fail "literals side by side must be of one kind"
  where
    atomOf v = if isAtom v then Just v else Nothing

literal :: P Value
literal = choice [textLit, try dateLit, try timeLit, try boolLit, try nullLit, try floatLit, try intLit] <?> "literal"

textLit :: P Value
textLit = VText . T.pack <$> (char '"' *> many ch <* char '"')
  where
    ch = (char '\\' *> escape) <|> satisfy (\c -> c /= '"' && c /= '\\')
    escape = choice ['"' <$ char '"', '\\' <$ char '\\', '\n' <$ char 'n', '\t' <$ char 't']

digits :: Int -> P Int
digits n = read <$> count n (satisfy isDigit)

noMoreIdent :: P ()
noMoreIdent = notFollowedBy (satisfy (\c -> identChar c || c == '.'))

dateLit :: P Value
dateLit = do
    y <- digits 4 <* char '.'
    m <- digits 2 <* char '.'
    d <- digits 2 <* noMoreIdent
    case fromGregorianValid (fromIntegral y) m d of
        Just day -> pure (VDate (fromIntegral (toModifiedJulianDay day - 40587)))
        Nothing -> fail "not a date"

timeLit :: P Value
timeLit = do
    h <- digits 2 <* char ':'
    m <- digits 2 <* char ':'
    s <- digits 2
    ms <- option 0 (char '.' *> digits 3)
    noMoreIdent
    when (h > 23 || m > 59 || s > 59) (fail "not a time")
    pure (VTime (fromIntegral (((h * 60 + m) * 60 + s) * 1000 + ms) :: Int32))

boolLit :: P Value
boolLit = do
    bs <- some (oneOf ['0', '1']) <* char 'b' <* noMoreIdent
    pure $ case bs of
        [b] -> VBool (b == '1')
        _ -> VVec (CBool (U.fromList (map (== '1') bs)))

nullLit :: P Value
nullLit = (VInt nullInt <$ string "0N" <|> VFloat nullFloat <$ string "0n") <* noMoreIdent

sign :: (Num a) => P (a -> a)
sign = option id (negate <$ char '-')

floatLit :: P Value
floatLit = do
    f <- sign
    whole <- some (satisfy isDigit)
    frac <- char '.' *> some (satisfy isDigit)
    ex <- option "" $ do
        _ <- oneOf ['e', 'E']
        neg <- option "" ("-" <$ char '-' <|> "" <$ char '+')
        ds <- some (satisfy isDigit)
        pure ("e" <> neg <> ds)
    noMoreIdent
    pure (VFloat (f (read (whole <> "." <> frac <> ex))))

intLit :: P Value
intLit = do
    f <- sign
    ds <- some (satisfy isDigit)
    notFollowedBy (satisfy identStart)
    let n = read ds :: Integer
    when (n > 9223372036854775807) (fail "integer too large")
    pure (VInt (f (fromInteger n)))
