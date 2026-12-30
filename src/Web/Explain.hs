{-# LANGUAGE OverloadedStrings #-}

{- | The explainer: what an expression is doing, phrase by phrase, with
each phrase's value when the evaluator recorded one and a typeset
mathematical reading of the expression.

The syntax tree is walked right to left, in the same order the evaluator
works, and each phrase is matched to its source span and to the step that
produced it. The mathematics is rendered to MathML on the server, so it
works offline with no new web dependency; the TeX source is kept beside
it for copying.
-}
module Web.Explain (
    explainHtml,
    sourceMathHtml,
    phraseCount,
    sourceTeX,
) where

import Array.Parse (parseExpr)
import Array.Script (statements)
import Array.Syntax (Expr (..), Query (..), QueryKind (..), Step (..), matchSpans, renderExpr)
import Array.Types (Adverb (..), Column (..))
import Array.Value (Value (..), colItems, countValue, isAtom, renderAtom, renderValue, tableCols, tableRows, typeName)
import Control.Applicative ((<|>))
import Control.Monad (forM_)
import Data.Char (isAlpha, isAlphaNum, isDigit)
import Data.List (intersperse, zip4)
import Data.Maybe (fromMaybe, listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Vector qualified as V
import Lucid
import Web.Glossary (WordEntry (..), glossary)
import Web.UI (attr)

-- | A mathematical expression tree, enough for the language's common forms.
data Math
    = MNum Text
    | MVar Text
    | MOp Text
    | MText Text
    | MRow [Math]
    | MFrac Math Math
    | MSup Math Math
    | MSub Math Math
    | MSqrt Math
    | MFn Text [Math]
    | MApply Math [Math]
    | MParen Math
    | MMatrix [[Math]]
    | MRange Math

{- | A phrase in the explanation: its code, where it is in the statement,
its plain meaning, the evaluator's rule when it fired, its value, and its
mathematics.
-}
data Phrase = Phrase
    { phrText :: Text
    , phrSpan :: Maybe (Int, Int)
    , phrDepth :: Int
    , phrMeaning :: Text
    , phrRule :: Maybe Text
    , phrValue :: Maybe Text
    , phrMath :: Math
    }

{- | The phrase-by-phrase explanation of the last statement of @src@, under
a result card. It folds away; short explanations open by default. If the
source is a script, the last statement is the one the result belongs to.
-}
explainHtml :: Text -> Maybe Value -> [Step] -> Html ()
explainHtml src result steps = case sourceTarget src of
    Nothing -> mempty
    Just (stmt, expr) -> explainBlock stmt expr result steps

-- | How many phrases an explanation of @src@ has, for tests and summaries.
phraseCount :: Text -> Int
phraseCount src = maybe 0 (\(stmt, expr) -> length (phrasesFor stmt expr Nothing [])) (sourceTarget src)

-- | Just the mathematics of a source's last statement, for the textbook.
sourceMathHtml :: Text -> Html ()
sourceMathHtml src = case sourceTarget src of
    Nothing -> mempty
    Just (_, expr) ->
        div_ [class_ "explain-math", attr "data-explain-math" ""] $ do
            term "math" [attr "display" "block"] (mathML (toMath expr))
            texSource (mathTeX (toMath expr))

-- | The TeX source for the last statement, when it parses.
sourceTeX :: Text -> Maybe Text
sourceTeX src = mathTeX . toMath . snd <$> sourceTarget src

sourceTarget :: Text -> Maybe (Text, Expr)
sourceTarget src = case reverse (statements src) of
    ((_, stmt) : _) -> case parseExpr stmt of
        Right e -> Just (stmt, e)
        Left _ -> Nothing
    [] -> Nothing

explainBlock :: Text -> Expr -> Maybe Value -> [Step] -> Html ()
explainBlock stmt expr result steps =
    details_
        [class_ "mt-3 explainer", attr "data-explainer" ""]
        $ do
            summary_ [class_ "explain-summary text-sm text-gray-500 hover:text-gray-900"] $ do
                span_ [class_ "explain-summary-label"] $
                    toHtml ("Explain this expression · " <> T.pack (show (length phrases)) <> " " <> plural (length phrases) <> " · ")
                span_ [class_ "explain-summary-math", attr "data-explain-math" ""] (mathElement (toMath expr))
            texSource (mathTeX (toMath expr))
            div_ [class_ "mt-2"] $ do
                p_ [class_ "text-xs text-gray-500"] "Source"
                pre_
                    [ class_ "explain-source mono text-sm bg-muted-50 rounded p-2 mt-1 whitespace-pre-wrap"
                    , attr "aria-label" "Source expression"
                    ]
                    (toHtml stmt)
            div_ [class_ "result-scroll mt-2"] $
                table_ [class_ "text-sm explain-table"] $
                    tbody_ $
                        forM_ (zip [0 :: Int ..] phrases) $ \(idx, ph) ->
                            tr_
                                [ class_ "border-b border-gray-100 explain-row"
                                , attr "tabindex" "0"
                                , attr "data-explain-row" (T.pack (show idx))
                                , attr "data-explain-span" (spanAttr (phrSpan ph))
                                ]
                                $ do
                                    td_ [class_ "pr-2 py-1 text-gray-500 tabular-nums align-top"] (toHtml (show (idx + 1)))
                                    td_ [class_ "pr-3 py-1 align-top"] $
                                        code_
                                            [ class_ "explain-phrase mono text-gray-800"
                                            , style_ ("padding-left: " <> T.pack (show (phrDepth ph * 10)) <> "px")
                                            ]
                                            (toHtml (phrText ph))
                                    td_ [class_ "pr-3 py-1 text-xs text-gray-600 align-top"] $ do
                                        richText (phrMeaning ph)
                                        forM_ (phrRule ph) $ \rule ->
                                            div_ [class_ "text-gray-400 mt-0.5"] (toHtml ("evaluator: " <> rule))
                                    td_ [class_ "pr-3 py-1 align-top explain-inline-math"] (mathElement (phrMath ph))
                                    td_ [class_ "py-1 mono text-xs text-gray-900 align-top max-w-xs whitespace-pre-wrap break-words"] $
                                        toHtml (fromMaybe "—" (phrValue ph))
  where
    phrases = phrasesFor stmt expr result steps

plural :: Int -> Text
plural n = if n == 1 then "phrase" else "phrases"

texSource :: Text -> Html ()
texSource t =
    details_ [class_ "explain-tex mt-2"] $ do
        summary_ [class_ "text-xs text-gray-500"] "TeX source"
        code_ [class_ "mono"] (toHtml t)

spanAttr :: Maybe (Int, Int) -> Text
spanAttr = \case
    Nothing -> ""
    Just (a, b) -> "[" <> T.pack (show a) <> "," <> T.pack (show b) <> "]"

phrasesFor :: Text -> Expr -> Maybe Value -> [Step] -> [Phrase]
phrasesFor stmt expr result steps = [makePhrase i seed txt sp | (i, seed, txt, sp) <- zip4 [0 :: Int ..] seeds rendered spans]
  where
    seeds = collect 0 expr
    rendered = map (renderExpr . seedExpr) seeds
    spans = matchSpans stmt rendered
    makePhrase i seed txt sp =
        let matched = matchingStep txt sp
            rootValue = if i == 0 then result else Nothing
            value = rootValue <|> (stValue <$> matched) <|> literalValue (seedExpr seed)
            shownText = maybe txt (\(a, b) -> T.strip (T.take (b - a) (T.drop a stmt))) sp
         in Phrase
                { phrText = shownText
                , phrSpan = sp
                , phrDepth = seedDepth seed
                , phrMeaning = describeExpr (seedExpr seed)
                , phrRule = if isApplication (seedExpr seed) then stRule <$> matched else Nothing
                , phrValue = phraseValue <$> value
                , phrMath = toMath (seedExpr seed)
                }
    matchingStep txt sp = case [s | s <- steps, stText s == txt, stSpan s == sp] of
        (s : _) -> Just s
        [] -> case [s | s <- steps, stText s == txt] of
            [s] -> Just s
            _ -> Nothing
    isApplication = \case
        EMonad _ _ -> True
        EDyad{} -> True
        ECall _ _ -> True
        _ -> False

data Seed = Seed
    { seedExpr :: Expr
    , seedDepth :: Int
    }

collect :: Int -> Expr -> [Seed]
collect d e = here <> kids
  where
    here = case e of
        EAdverb _ _ -> []
        _ -> [Seed e d]
    kids = case e of
        EMonad f x -> collectCallable (d + 1) f <> collect (d + 1) x
        EDyad x f y -> collect (d + 1) y <> collect (d + 1) x <> collectCallable (d + 1) f
        EAdverb _ _ -> []
        ELambda _ b -> collect (d + 1) b
        ECall f as -> collectCallable (d + 1) f <> concatMap (collect (d + 1)) (reverse as)
        EAssign _ x -> collect (d + 1) x
        ESeq es -> concatMap (collect (d + 1)) es
        EQuery q -> collectQuery (d + 1) q
        EExplain q -> collectQuery (d + 1) q
        EVecLit es -> concatMap (collect (d + 1)) (reverse es)
        _ -> []
    collectCallable dd f = case f of
        EVar _ -> []
        EAdverb _ g -> collectCallable dd g
        ELambda _ _ -> collect dd f
        _ -> collect dd f
    collectQuery dd q =
        collect dd (qFrom q)
            <> concatMap (collect dd) (qWhere q)
            <> concatMap (collect dd . snd) (qCols q)
            <> concatMap (collect dd . snd) (qBy q)

literalValue :: Expr -> Maybe Value
literalValue = \case
    ELit v -> Just v
    _ -> Nothing

phraseValue :: Value -> Text
phraseValue raw = case viewPayload raw of
    Just payload -> phraseValue payload
    Nothing -> case raw of
        VTable t -> T.pack (show (tableRows t)) <> " rows × " <> T.pack (show (length (tableCols t))) <> " columns"
        VFun _ -> "a function"
        v
            | countValue v > 12 -> typeName v <> " · " <> T.pack (show (countValue v)) <> " items"
            | otherwise -> renderValue v
  where
    viewPayload = \case
        VDict (VVec (CText ks)) (VList vs)
            | V.toList ks == ["view", "data"], [VText _, payload] <- V.toList vs -> Just payload
        _ -> Nothing

-- Plain-language descriptions ------------------------------------------------

describeExpr :: Expr -> Text
describeExpr = \case
    ELit v -> describeLiteral v
    EVar v -> describeVar v
    EVecLit es -> "A list of " <> T.pack (show (length es)) <> " expressions, worked out right to left."
    EMonad f x -> describeMonad f x
    EDyad _ f _ -> describeDyad f
    EAdverb a f -> describeAdverb a f
    ELambda ps _ -> describeLambda ps
    ECall f as -> describeCall f as
    EAssign n _ -> "Define `" <> n <> "` as the expression on the right; later statements can use the name."
    ESeq _ -> "Statements in order; the value is the last one's."
    EQuery q -> describeQuery q
    EExplain _ -> "Explain the query without running it: show the plan and what is sent to DuckDB."
    ESave n -> "Save the session table `" <> n <> "` into the store."
    EDrop n -> "Remove the stored table `" <> n <> "` from the store."

describeLiteral :: Value -> Text
describeLiteral v = case v of
    VVec _ -> "A literal vector of " <> T.pack (show (countValue v)) <> " items."
    VList _ -> "A literal list of " <> T.pack (show (countValue v)) <> " items."
    VTable _ -> "A literal table."
    VDict _ _ -> "A literal dictionary of keys and values."
    VText _ -> "The text " <> renderValue v <> "."
    VInt _ -> "The whole number " <> renderValue v <> "."
    VFloat _ -> "The decimal number " <> renderValue v <> "."
    VBool _ -> "The boolean " <> renderValue v <> "."
    VDate _ -> "The date " <> renderValue v <> "."
    VTime _ -> "The time " <> renderValue v <> "."
    VFun _ -> "A function value."
    VDual _ -> "A dual value, carrying its slope."

{- The value is threaded explicitly to avoid an awkward lambda @let@. -}
describeVar :: Text -> Text
describeVar v = case verbMeaning True v of
    Just m -> "The verb `" <> v <> "`: " <> m <> "."
    Nothing -> "Read the value named `" <> v <> "`."

richText :: Text -> Html ()
richText t =
    sequence_
        [ if odd i
            then code_ [class_ "mono text-gray-900"] (toHtml piece)
            else toHtml piece
        | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)
        ]

capitalize :: Text -> Text
capitalize t = case T.uncons t of
    Just (c, rest) -> T.cons (toEnum (fromEnum c - 32)) rest
    Nothing -> t

describeMonad :: Expr -> Expr -> Text
describeMonad f x = case f of
    EAdverb a g -> describeAdverbApply a g [x]
    EVar v -> case verbMeaning True v of
        Just m -> "Monadic `" <> v <> "`: " <> m <> ". It takes its whole right side."
        Nothing -> "Monadic `" <> v <> "` takes its whole right side."
    _ -> "Apply `" <> renderExpr f <> "` to its whole right side."

describeDyad :: Expr -> Text
describeDyad f = case f of
    EVar v -> case verbMeaning False v of
        Just m -> "Dyadic `" <> v <> "`: " <> m <> ". The right side is worked out first."
        Nothing -> "Dyadic `" <> v <> "` combines the left and right values; the right side first."
    EAdverb a g -> capitalize (describeAdverb a g)
    _ -> "Combine the left and right values with `" <> renderExpr f <> "`."

describeAdverb :: Adverb -> Expr -> Text
describeAdverb a g = case a of
    Over
        | unaryLike g -> "The derived verb: repeat `" <> renderExpr g <> "` until the answer settles."
        | otherwise -> "The derived verb: fold `" <> renderExpr g <> "/` over the values on its right."
    Scan
        | unaryLike g -> "The derived verb: repeat `" <> renderExpr g <> "` until the answer settles, keeping every state."
        | otherwise -> "The derived verb: scan `" <> renderExpr g <> "\\` over the values on its right, keeping every running value."
    Each -> "The derived verb: apply `" <> renderExpr g <> "` to every item."

describeAdverbApply :: Adverb -> Expr -> [Expr] -> Text
describeAdverbApply a g args = case a of
    Each -> case args of
        [x] -> "Each `" <> renderExpr g <> "`: apply the step to every item of `" <> renderExpr x <> "`."
        [x, y] -> "Each `" <> renderExpr g <> "`: apply the step item by item to `" <> renderExpr x <> "` and `" <> renderExpr y <> "`."
        xs -> "Each `" <> renderExpr g <> "`: apply the step to every item of the " <> countText (length xs) <> " arguments."
    Over -> foldOrRepeat False g args
    Scan -> foldOrRepeat True g args

foldOrRepeat :: Bool -> Expr -> [Expr] -> Text
foldOrRepeat scan g args = case args of
    [how, x]
        | unaryLike g -> repeatText how x
        | scan -> "Scan `" <> renderExpr g <> "` over `" <> renderExpr x <> "`, starting from `" <> renderExpr how <> "` and keeping every running value."
        | otherwise -> "Fold `" <> renderExpr g <> "` over `" <> renderExpr x <> "`, starting from `" <> renderExpr how <> "`; each item meets the accumulator in turn."
    [x]
        | unaryLike g ->
            "Repeat `" <> renderExpr g <> "` on `" <> renderExpr x <> "` until the answer stops changing" <> (if scan then ", keeping every state along the way." else ".")
        | scan -> "Scan `" <> renderExpr g <> "\\` over `" <> renderExpr x <> "`, keeping every running value."
        | otherwise -> "Fold `" <> renderExpr g <> "/` over `" <> renderExpr x <> "`, combining its items right to left."
    xs -> "Apply the " <> (if scan then "scan" else "fold") <> " of `" <> renderExpr g <> "` to the " <> countText (length xs) <> " arguments."
  where
    repeatText how x = case how of
        ELit (VInt n)
            | unaryLike g ->
                "Repeat `"
                    <> renderExpr g
                    <> "` "
                    <> T.pack (show n)
                    <> " times, starting from `"
                    <> renderExpr x
                    <> "`"
                    <> (if scan then "; keep every state, the starting value included." else "; give the last state.")
        _ ->
            "Repeat `"
                <> renderExpr g
                <> "` while the test `"
                <> renderExpr how
                <> "` is true of the current state"
                <> (if scan then ", keeping every state along the way." else ", giving the last state.")

describeCall :: Expr -> [Expr] -> Text
describeCall f as = case (f, as) of
    (EVar "?", [c, t, e]) ->
        "Choose item by item: where `" <> renderExpr c <> "` is true take `" <> renderExpr t <> "`, otherwise `" <> renderExpr e <> "`."
    (EAdverb adv g, _) -> describeAdverbApply adv g as
    (ELambda ps _, _) -> "Call the function of " <> argList ps <> " on " <> countText (length as) <> "."
    (EVar name, _) -> case verbMeaning False name of
        Just m -> "Call `" <> name <> "` with " <> countText (length as) <> ": " <> m <> "."
        Nothing -> "Call or index `" <> renderExpr f <> "` with " <> countText (length as) <> "."
    _ -> "Call or index `" <> renderExpr f <> "` with " <> countText (length as) <> "."

describeLambda :: [Text] -> Text
describeLambda ps =
    "A function of " <> argList ps <> "; its body is worked out when the function is called."

argList :: [Text] -> Text
argList [] = "no arguments"
argList ps = T.intercalate ", " ["`" <> p <> "`" | p <- ps]

countText :: Int -> Text
countText n = T.pack (show n) <> " argument" <> (if n == 1 then "" else "s")

describeQuery :: Query -> Text
describeQuery q =
    T.concat
        [ if qKind q == Select then "A select query" else "An update query"
        , " on `" <> renderExpr (qFrom q) <> "`"
        , if null (qCols q) then "" else ": " <> (if qKind q == Select then "computes " else "updates ") <> T.pack (show (length (qCols q))) <> " column" <> (if length (qCols q) == 1 then "" else "s")
        , if null (qBy q) then "" else ", grouped by " <> T.pack (show (length (qBy q))) <> " key" <> (if length (qBy q) == 1 then "" else "s")
        , if null (qWhere q) then "" else ", keeping rows that pass " <> T.pack (show (length (qWhere q))) <> " test" <> (if length (qWhere q) == 1 then "" else "s")
        , ". Each clause's expression is worked out right to left."
        ]

verbMeaning :: Bool -> Text -> Maybe Text
verbMeaning monadic name = pick <$> listToMaybe [wMeans w | w <- glossary, wName w == name]
  where
    pick m
        | monadic = monadicPart m
        | otherwise = dyadicPart m

monadicPart :: Text -> Text
monadicPart m =
    let (before, after) = T.breakOn " alone" m
     in T.strip (if T.null after then m else before)

dyadicPart :: Text -> Text
dyadicPart m =
    let (before, rest) = T.breakOn "between" m
     in if T.null rest
            then T.strip m
            else
                let tailAfter = T.strip (T.drop 7 rest)
                    beforePart = T.strip (T.takeWhileEnd (/= ';') before)
                 in if T.null tailAfter
                        then beforePart
                        else
                            let afterColon = fromMaybe tailAfter (T.stripPrefix ":" tailAfter)
                             in T.strip (T.takeWhile (/= ';') afterColon)

unaryLike :: Expr -> Bool
unaryLike = \case
    ELambda ps _ -> length ps == 1
    EAdverb _ g -> unaryLike g
    EVar v -> v `elem` unaryWords
    _ -> False

unaryWords :: [Text]
unaryWords =
    [ "neg"
    , "floor"
    , "sqrt"
    , "sin"
    , "cos"
    , "tan"
    , "tanh"
    , "asin"
    , "acos"
    , "atan"
    , "sinh"
    , "cosh"
    , "exp"
    , "log"
    , "abs"
    , "not"
    , "til"
    , "key"
    , "count"
    , "first"
    , "where"
    , "reverse"
    , "group"
    , "iasc"
    , "idesc"
    , "distinct"
    , "asc"
    , "desc"
    , "enlist"
    , "rank"
    , "gauss"
    , "grid"
    , "circle"
    , "waves"
    , "ruler"
    , "turtle"
    , "last"
    , "med"
    , "dev"
    , "sums"
    , "mins"
    , "maxs"
    , "deltas"
    , "prev"
    , "next"
    , "flip"
    , "trans"
    , "cols"
    , "meta"
    , "shape"
    , "ord"
    , "chr"
    , "upper"
    , "lower"
    , "value"
    , "null"
    , "sum"
    , "avg"
    , "min"
    , "max"
    ]

-- Mathematics ----------------------------------------------------------------

toMath :: Expr -> Math
toMath = \case
    ELit v -> litMath v
    EVar v -> varMath v
    EVecLit es -> MParen (MRow (intersperse (MOp ";") (map childMath es)))
    EMonad f x -> case (f, x) of
        (EVar "til", _) -> tilMath x
        (EVar "!", _) -> tilMath x
        _ -> monadMath f (toMath x)
    EDyad x f y -> dyadMath (childMath x) f (childMath y)
    EAdverb a f -> adverbMath a (toMath f)
    ELambda ps b -> MRow [MText "λ", MRow (intersperse (MOp ",") (map varMath ps)), MOp ".", toMath b]
    ECall f as -> case f of
        EAdverb adv g -> callAdverbMath adv g as
        _ -> callMath f (map childMath as)
    EAssign n e -> MRow [MVar n, MOp ":=", toMath e]
    ESeq es -> MRow (intersperse (MOp ";") (map toMath es))
    EQuery q -> MText ("select " <> ellipsis (renderQueryShort q))
    EExplain q -> MText ("explain " <> ellipsis (renderQueryShort q))
    ESave n -> MText ("save " <> n)
    EDrop n -> MText ("drop " <> n)

childMath :: Expr -> Math
childMath e = case e of
    EDyad{} -> MParen (toMath e)
    ECall _ _ -> MParen (toMath e)
    ESeq _ -> MParen (toMath e)
    _ -> toMath e

tilMath :: Expr -> Math
tilMath = \case
    ELit (VInt n)
        | n <= 0 -> MRow [MOp "{", MOp "}"]
        | n == 1 -> MRow [MOp "{", MNum "0", MOp "}"]
        | otherwise -> rangeMath (MNum (T.pack (show (n - 1))))
    x -> rangeMath (binMath "-" (toMath x) (MNum "1"))
  where
    rangeMath = MRange

renderQueryShort :: Query -> Text
renderQueryShort q =
    T.unwords . filter (not . T.null) $
        [ if qKind q == Select then "select" else "update"
        , if null (qCols q) then "" else T.intercalate ", " [maybe "" (<> ": ") n <> renderExpr e | (n, e) <- qCols q]
        , if null (qBy q) then "" else "by " <> T.intercalate ", " [maybe "" (<> ": ") n <> renderExpr e | (n, e) <- qBy q]
        , "from " <> renderExpr (qFrom q)
        , if null (qWhere q) then "" else "where " <> T.intercalate ", " (map renderExpr (qWhere q))
        ]

ellipsis :: Text -> Text
ellipsis t = if T.length t > 36 then T.take 33 t <> "…" else t

varMath :: Text -> Math
varMath v
    | T.length v <= 2 && T.all (\c -> isAlpha c || isDigit c) v = MVar v
    | otherwise = MVar v

monadMath :: Expr -> Math -> Math
monadMath f x = case f of
    EAdverb a g -> adverbApply a g x
    EVar v -> monadVerbMath v x
    _ -> MApply (toMath f) [x]

monadVerbMath :: Text -> Math -> Math
monadVerbMath v x = case v of
    "-" -> MRow [MOp "-", parenArg x]
    "%" -> MFrac (MNum "1") x
    "_" -> MFn "floor" [x]
    "~" -> MFn "not" [x]
    "sqrt" -> MSqrt x
    "abs" -> MFn "abs" [x]
    "exp" -> MSup (MVar "e") x
    "log" -> MFn "ln" [x]
    "!" -> MFn "til" [x]
    "#" -> MFn "count" [x]
    "@" -> MFn "first" [x]
    "&" -> MFn "where" [x]
    "|" -> MFn "reverse" [x]
    "=" -> MFn "group" [x]
    "<" -> MFn "iasc" [x]
    ">" -> MFn "idesc" [x]
    "?" -> MFn "distinct" [x]
    "^" -> MFn "asc" [x]
    "," -> MFn "enlist" [x]
    "sin" -> MFn "sin" [x]
    "cos" -> MFn "cos" [x]
    "tan" -> MFn "tan" [x]
    "sinh" -> MFn "sinh" [x]
    "cosh" -> MFn "cosh" [x]
    "tanh" -> MFn "tanh" [x]
    "asin" -> MFn "arcsin" [x]
    "acos" -> MFn "arccos" [x]
    "atan" -> MFn "arctan" [x]
    "sum" -> MFn "sum" [x]
    "avg" -> MFn "avg" [x]
    "min" -> MFn "min" [x]
    "max" -> MFn "max" [x]
    "neg" -> MRow [MOp "-", parenArg x]
    "floor" -> MFn "floor" [x]
    "not" -> MFn "not" [x]
    "til" -> MFn "til" [x]
    "count" -> MFn "count" [x]
    "first" -> MFn "first" [x]
    "where" -> MFn "where" [x]
    "reverse" -> MFn "reverse" [x]
    "group" -> MFn "group" [x]
    "iasc" -> MFn "iasc" [x]
    "idesc" -> MFn "idesc" [x]
    "distinct" -> MFn "distinct" [x]
    "asc" -> MFn "asc" [x]
    "desc" -> MFn "desc" [x]
    "enlist" -> MFn "enlist" [x]
    _ -> MFn v [x]

dyadMath :: Math -> Expr -> Math -> Math
dyadMath x f y = case f of
    EVar v -> dyadVerbMath v x y
    EAdverb a g -> MApply (adverbMath a (toMath g)) [x, y]
    _ -> MApply (toMath f) [x, y]

dyadVerbMath :: Text -> Math -> Math -> Math
dyadVerbMath v x y = case v of
    "+" -> binMath "+" x y
    "-" -> binMath "-" x y
    "*" -> binMath "×" x y
    "%" -> MFrac x y
    "=" -> binMath "=" x y
    "<>" -> binMath "≠" x y
    "<" -> binMath "<" x y
    ">" -> binMath ">" x y
    "<=" -> binMath "≤" x y
    ">=" -> binMath "≥" x y
    "~" -> binMath "∼" x y
    "&" -> MFn "min" [x, y]
    "|" -> MFn "max" [x, y]
    "," -> binMath "," x y
    "@" -> MRow [x, MOp "[", y, MOp "]"]
    "#" -> MFn "take" [x, y]
    "_" -> MFn "drop" [x, y]
    "!" -> MFn "dict" [x, y]
    "?" -> MFn "find" [x, y]
    "xexp" -> MSup x y
    "xlog" -> MFn "xlog" [x, y]
    "div" -> MFn "div" [x, y]
    "mod" -> binMath "mod" x y
    "in" -> binMath "∈" x y
    "mm" -> MFn "mm" [x, y]
    "reshape" -> MFn "reshape" [x, y]
    _ -> MFn v [x, y]

binMath :: Text -> Math -> Math -> Math
binMath op x y = MRow [x, MOp op, y]

adverbMath :: Adverb -> Math -> Math
adverbMath a g = MFn (adverbName a) [g]

adverbApply :: Adverb -> Expr -> Math -> Math
adverbApply a g x = case a of
    Over
        | isNamed "+" g -> MFn "sum" [x]
        | isNamed "*" g -> MFn "prod" [x]
        | unaryLike g -> MFn "repeat" [toMath g, x]
        | otherwise -> MFn "fold" [toMath g, x]
    Scan
        | isNamed "+" g -> MFn "runningSum" [x]
        | isNamed "*" g -> MFn "runningProduct" [x]
        | unaryLike g -> MFn "trail" [toMath g, x]
        | otherwise -> MFn "scan" [toMath g, x]
    Each -> MFn "map" [toMath g, x]

isNamed :: Text -> Expr -> Bool
isNamed name = \case
    EVar v -> v == name
    _ -> False

adverbName :: Adverb -> Text
adverbName = \case
    Over -> "/"
    Scan -> "\\"
    Each -> "'"

callMath :: Expr -> [Math] -> Math
callMath f args = case f of
    EVar "?" | length args == 3 -> MFn "choose" args
    _ -> MApply (toMath f) args

callAdverbMath :: Adverb -> Expr -> [Expr] -> Math
callAdverbMath adv g as = case as of
    [how, x] | unaryLike g -> repeatMath adv (toMath g) (toMath how) (toMath x)
    _ -> MFn (if adv == Over then "fold" else if adv == Scan then "scan" else "map") (toMath g : map childMath as)

repeatMath :: Adverb -> Math -> Math -> Math -> Math
repeatMath adv g how x = case (adv, how) of
    (Over, MNum _) -> MApply (MSup (applyBase g) how) [x]
    (Scan, MNum _) -> MFn "trail" [g, how, x]
    (Over, _) -> MFn "while" [g, how, x]
    (Scan, _) -> MFn "trailWhile" [g, how, x]
    (Each, _) -> MFn "map" [g, how, x]
  where
    applyBase m@(MRow _) = MParen m
    applyBase m = m

parenArg :: Math -> Math
parenArg m@(MRow _) = MParen m
parenArg m = m

litMath :: Value -> Math
litMath v = case v of
    VInt _ -> MNum (renderAtom v)
    VFloat _ -> MNum (renderAtom v)
    VBool b -> MText (if b then "true" else "false")
    VText t -> MText ("\"" <> t <> "\"")
    VDate _ -> MText (renderAtom v)
    VTime _ -> MText (renderAtom v)
    VVec c
        | Just ms <- mapM atomMath (colItems c)
        , length ms <= 12
        , not (null ms) ->
            MParen (MRow (intersperse (MOp ",") ms))
        | otherwise -> MText (shortText (renderValue v))
    VList xs
        | not (V.null xs)
        , Just rows <- mapM matrixRow (V.toList xs)
        , (r0 : _) <- rows
        , length rows <= 8
        , all ((== length r0) . length) rows ->
            MMatrix rows
        | V.length xs <= 12 ->
            MParen (MRow (intersperse (MOp ";") (map litMath (V.toList xs))))
        | otherwise -> MText (shortText (renderValue v))
    _ -> MText (shortText (renderValue v))
  where
    atomMath a
        | isAtom a = Just (litMath a)
        | otherwise = Nothing
    matrixRow row = mapM atomMath (colItemsIfVec row)
    colItemsIfVec = \case
        VVec c -> colItems c
        VList xs -> V.toList xs
        x -> [x]

shortText :: Text -> Text
shortText t = if T.length t > 42 then T.take 39 t <> "…" else t

mathElement :: Math -> Html ()
mathElement m = term "math" [] (mathML m)

mathML :: Math -> Html ()
mathML = \case
    MNum t -> term "mn" [] (toHtml t)
    MVar v
        | isWord v -> term "mi" [attr "mathvariant" "normal"] (toHtml v)
        | otherwise -> term "mi" [] (toHtml v)
    MOp o -> term "mo" (fenceAttrs o) (toHtml o)
    MText t -> term "mtext" [] (toHtml t)
    MRow xs -> term "mrow" [] (mapM_ mathML xs)
    MFrac a b -> term "mfrac" [] (mathML a <> mathML b)
    MSup a b -> term "msup" [] (mathML a <> mathML b)
    MSub a b -> term "msub" [] (mathML a <> mathML b)
    MSqrt a -> term "msqrt" [] (mathML a)
    MFn name [x]
        | name == "sum" || name == "prod" ->
            term "mrow" [] (moText (if name == "sum" then "∑" else "∏") <> mathML (parenArg x))
    MFn name args ->
        term "mrow" [] $ do
            term "mi" [attr "mathvariant" "normal"] (toHtml name)
            moText "("
            sequence_ (intersperse (moText ",") (map mathML args))
            moText ")"
    MApply f args ->
        term "mrow" [] $ do
            mathML f
            moText "("
            sequence_ (intersperse (moText ",") (map mathML args))
            moText ")"
    MParen a -> term "mrow" [] (moText "(" <> mathML a <> moText ")")
    MMatrix rows ->
        term "mtable" [] $
            sequence_
                [ term "mtr" [] (sequence_ [term "mtd" [] (mathML x) | x <- row])
                | row <- rows
                ]
    MRange n ->
        term "mrow" [] $ do
            fence "{"
            mathML (MNum "0")
            moText ","
            mathML (MNum "1")
            moText ","
            moText "…"
            moText ","
            mathML n
            fence "}"

moText :: Text -> Html ()
moText t = term "mo" (fenceAttrs t) (toHtml t)

fence :: Text -> Html ()
fence = moText

fenceAttrs :: Text -> [Attributes]
fenceAttrs o
    | o `elem` ["(", ")", "[", "]", "{", "}"] = [attr "stretchy" "false"]
    | otherwise = []

isWord :: Text -> Bool
isWord t = T.length t > 1 && T.all (\c -> isAlphaNum c || c == '_') t

mathTeX :: Math -> Text
mathTeX = \case
    MNum t -> t
    MVar v
        | isWord v -> "\\mathrm{" <> texEscape v <> "}"
        | otherwise -> texEscape v
    MOp o -> opTeX o
    MText t -> if t == "λ" then "\\lambda" else "\\text{" <> texEscape t <> "}"
    MRow xs -> T.intercalate " " (map mathTeX xs)
    MFrac a b -> "\\frac{" <> mathTeX a <> "}{" <> mathTeX b <> "}"
    MSup a b -> "{" <> mathTeX a <> "}^{" <> mathTeX b <> "}"
    MSub a b -> "{" <> mathTeX a <> "}_{" <> mathTeX b <> "}"
    MSqrt a -> "\\sqrt{" <> mathTeX a <> "}"
    MFn name args
        | name == "sum", [x] <- args -> "\\sum " <> texArg x
        | name == "prod", [x] <- args -> "\\prod " <> texArg x
        | name == "floor", [x] <- args -> "\\lfloor " <> mathTeX x <> " \\rfloor"
        | name == "abs", [x] <- args -> "\\left|" <> mathTeX x <> "\\right|"
        | otherwise ->
            let fn = fnTeX name
             in fn <> "\\left(" <> T.intercalate ", " (map mathTeX args) <> "\\right)"
    MApply f args ->
        mathTeX f <> "\\left(" <> T.intercalate ", " (map mathTeX args) <> "\\right)"
    MParen a -> "(" <> mathTeX a <> ")"
    MMatrix rows ->
        "\\begin{pmatrix} "
            <> T.intercalate " \\\\ " [T.intercalate " & " (map mathTeX row) | row <- rows]
            <> " \\end{pmatrix}"
    MRange n -> "\\left\\{0, 1, \\ldots, " <> mathTeX n <> "\\right\\}"

opTeX :: Text -> Text
opTeX = \case
    "×" -> "\\times"
    "≤" -> "\\le"
    "≥" -> "\\ge"
    "≠" -> "\\ne"
    "∈" -> "\\in"
    "∼" -> "\\sim"
    "λ" -> "\\lambda"
    "mod" -> "\\bmod"
    ":" -> ":"
    ":=" -> ":="
    "." -> "."
    "," -> ","
    ";" -> ";"
    o -> o

texArg :: Math -> Text
texArg m@(MRow _) = "\\left(" <> mathTeX m <> "\\right)"
texArg m = mathTeX m

fnTeX :: Text -> Text
fnTeX = \case
    "sin" -> "\\sin"
    "cos" -> "\\cos"
    "tan" -> "\\tan"
    "sinh" -> "\\sinh"
    "cosh" -> "\\cosh"
    "tanh" -> "\\tanh"
    "arcsin" -> "\\arcsin"
    "arccos" -> "\\arccos"
    "arctan" -> "\\arctan"
    "ln" -> "\\ln"
    "floor" -> "\\lfloor"
    "abs" -> "\\left|"
    name -> "\\operatorname{" <> texEscape name <> "}"

texEscape :: Text -> Text
texEscape = T.concatMap $ \c -> case c of
    '\\' -> "\\textbackslash{}"
    '{' -> "\\{"
    '}' -> "\\}"
    '^' -> "\\^{}"
    '_' -> "\\_"
    '&' -> "\\&"
    '%' -> "\\%"
    '#' -> "\\#"
    '$' -> "\\$"
    '~' -> "\\~{}"
    _ -> T.singleton c
