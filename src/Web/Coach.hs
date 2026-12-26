{-# LANGUAGE OverloadedStrings #-}

{- | Error coaching: for the failures a learner meets first, one honest
sentence about the rule behind the error — and sometimes a line to try.

The rule is deliberate conservatism: a coaching line is added only for
error shapes the project is sure about, and never instead of the error.
The original message stays exactly as it was; the coach sits under it.
-}
module Web.Coach (Advice (..), coach) where

import Array.Error
import Array.Eval (prelude)
import Array.Prim (prims)
import Data.List (minimumBy)
import Data.Map.Strict qualified as M
import Data.Ord (comparing)
import Data.Text (Text)
import Data.Text qualified as T

-- | One coaching line, and a line of the language to try, when there is one.
data Advice = Advice
    { adviceLine :: Text
    , adviceTry :: Maybe Text
    }

{- | What to say about an error. The expression comes in because parse
errors are coached by where they sit in it, and a missing name is coached
differently when it stands after a @from@. @Nothing@ means no advice: most
errors are honest as they are.
-}
coach :: Text -> EvalError -> Maybe Advice
coach src e = case errKind e of
    NameErr -> named src (errMessage e)
    RankErr -> arity (errMessage e)
    LengthErr -> shapes (errMessage e)
    TypeErr -> typed (errMessage e)
    LimitErr -> limits (errMessage e)
    ParseErr -> parseTrap src
    NyiErr -> nyi (errMessage e)
    _ -> Nothing

-- The words the evaluator knows: the primitives, and the prelude's names.
knownNames :: [Text]
knownNames = M.keys prims <> map fst prelude

named :: Text -> Text -> Maybe Advice
named src msg
    | Just word <- T.stripSuffix " is not defined" msg = case suggest word of
        Just c -> Just (Advice ("Did you mean `" <> c <> "`?") Nothing)
        Nothing
            | namesTable src word ->
                Just
                    ( Advice
                        ("No table called `" <> word <> "`. `from` names a table in the store — the Tables page lists them — or a name you made from a select: `t: select …`.")
                        (Just "t2: flip (,\"k\")!,1 2")
                    )
            | otherwise ->
                Just
                    ( Advice
                        "A name is defined with `name: expression`, and then stands for its value."
                        (Just "rate: {(sum x)%count x}")
                    )
    | Just _ <- T.stripSuffix " is a word of the language and cannot be given a new meaning" msg =
        Just (Advice "The language's own words keep their meanings; pick another name." Nothing)
    | otherwise = Nothing

{- | Whether the word stands where @from@ names a table: right after a
@from@ in the line that failed.
-}
namesTable :: Text -> Text -> Bool
namesTable src word = case T.breakOn " from " src of
    (_, rest) -> case T.words (T.drop (T.length " from ") rest) of
        (candidate : _) -> candidate == word
        [] -> False

{- | The known name nearest to a mistyped one, when it is near enough to be
worth naming. A tiny edit distance; no dependency was added for it.
-}
suggest :: Text -> Maybe Text
suggest word = case candidates of
    [] -> Nothing
    _ -> Just (minimumBy (comparing (\c -> (editDistance word c, c))) candidates)
  where
    candidates =
        [ c
        | c <- knownNames
        , c /= word
        , let d = editDistance word c
        , d > 0
        , d <= limit (T.length word) (T.length c)
        ]
    limit a b
        | n <= 3 = 1
        | n <= 6 = 2
        | otherwise = 3
      where
        n = max a b

editDistance :: Text -> Text -> Int
editDistance a b = go (T.unpack a) (T.unpack b)
  where
    go [] ys = length ys
    go xs [] = length xs
    go (x : xt) (y : yt)
        | x == y = go xt yt
        | otherwise = 1 + minimum [go xt (y : yt), go (x : xt) yt, go xt yt]

{- | A lambda given the wrong number of arguments, or a verb called between
brackets as if it were a function.
-}
arity :: Text -> Maybe Advice
arity msg
    | "arguments, given " `T.isInfixOf` msg =
        Just
            ( Advice
                "A lambda takes its parameters from the names x, y, z it mentions; name a local anything else, and hand the arguments over between brackets."
                (Just "{[x;y] x+y}[1;2]")
            )
    | "takes one or two arguments" `T.isSuffixOf` msg =
        Just
            ( Advice
                "A verb takes one argument, on its right, or two with one on each side: `%2`, or `10%4`."
                (Just "10%4")
            )
    | otherwise = Nothing

-- | Two sides that do not pair. The verb names the family of mistake.
shapes :: Text -> Maybe Advice
shapes msg = case T.breakOn ": " msg of
    (v, rest)
        | not (T.null rest)
        , v `elem` pairVerbs
        , isCount (T.drop 2 rest) ->
            Just
                ( Advice
                    "These shapes do not agree. An atom extends to a whole vector, but two vectors must have the same length."
                    (Just "1 2 3+10")
                )
    ("'", _) ->
        Just
            ( Advice
                "Each wants both sides the same length, or an atom to reach every item."
                (Just "{x*10}'1 2 3")
            )
    ("mm", _) ->
        Just
            ( Advice
                "For `mm` the inner sizes must agree: the left side's row length meets the right side's row count."
                (Just "((2 3) reshape 1.0+til 6) mm ((3 2) reshape 1.0+til 6)")
            )
    ("reshape", _) ->
        Just
            ( Advice
                "The shape's lengths, multiplied, must equal the number of items: `2 3 reshape` wants six."
                (Just "2 3 reshape til 6")
            )
    _ -> Nothing

{- | The verbs that pair two sides item by item, whose length errors read
@verb: 3 against 2@.
-}
pairVerbs :: [Text]
pairVerbs = ["+", "-", "*", "%", "min", "max", "&", "|", "<", ">", "=", "<>", "<=", ">=", "div", "mod", "like", "in"]

-- | @3 against 2@: two whole numbers, the counts of the two sides.
isCount :: Text -> Bool
isCount t = case T.splitOn " against " t of
    [a, b] -> T.all isDigit a && T.all isDigit b
    _ -> False
  where
    isDigit c = c `elem` ("0123456789" :: String)

typed :: Text -> Maybe Advice
typed msg
    | " indexed by boolean" `T.isSuffixOf` msg =
        Just
            ( Advice
                "A comparison is not an index. Say the index first, in parentheses: `(w@0)<150`."
                (Just "(1 2 3@1)<10")
            )
    | " indexed by " `T.isInfixOf` msg =
        Just
            ( Advice
                "Indexes are whole numbers. `where` turns yes-and-no into positions: `t@where cond`."
                (Just "1 2 3@where 110b")
            )
    | "-: " `T.isPrefixOf` msg
    , "function against" `T.isInfixOf` msg =
        Just
            ( Advice
                "After a word, a minus before anything at all subtracts: `exp -x` is `exp` less `x`. To negate first, use the word `neg`: `exp neg x`."
                (Just "exp neg 1.0")
            )
    | otherwise = Nothing

nyi :: Text -> Maybe Advice
nyi msg
    | "+: no meaning with one argument" `T.isPrefixOf` msg =
        Just
            ( Advice
                "`+` is the add verb, not a sign: positive numbers need no sign, while a negative number is written with `-` directly before it, as `-5`."
                (Just "-5")
            )
    | otherwise = Nothing

limits :: Text -> Maybe Advice
limits msg
    | "took longer than" `T.isPrefixOf` msg =
        Just
            ( Advice
                "This stopped at its time limit. Narrow the rows with a where the database can apply, or work on a sample first."
                Nothing
            )
    | "numbers to vary" `T.isSuffixOf` msg =
        Just
            ( Advice
                "`grad` varies every number of the point at once, and stops past ten thousand. Vary fewer numbers, or derive the slope by hand as the books do."
                Nothing
            )
    | otherwise = Nothing

{- | A parse error near a trap the project has named. The caret is already
drawn by the error card; these add the rule the trap keeps catching. The
three shapes here are the sure ones: a text left open, a query missing its
shape, and a definition waiting for its expression.
-}
parseTrap :: Text -> Maybe Advice
parseTrap src
    | odd (T.count "\"" src) =
        Just (Advice "A text runs from one double quote to the next." Nothing)
    | any (`T.isPrefixOf` src') ["select ", "update ", "explain "] =
        Just
            ( Advice
                "A query reads `select … from t …`: from names the table, `by` makes groups, `where` keeps rows."
                Nothing
            )
    | ":" `T.isSuffixOf` src' =
        Just
            ( Advice
                "A name is defined with `name: expression`; write the expression after the colon."
                Nothing
            )
    | otherwise = Nothing
  where
    src' = T.strip src
