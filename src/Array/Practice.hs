{- | Seeded practice variations off Learn: small, deterministic exercises
generated from a concept slug and a seed, checked by the real evaluator.

Nothing here touches the store's tables or the console session. A practice
is just a concept slug, a visible seed, a prompt, setup lines and a
reference answer; checking an expression compares its value with the
target using 'matchValue', exactly as a Learn puzzle does.
-}
module Array.Practice (
    Practice (..),
    practiceConcepts,
    findPractice,
    nextPracticeSeed,
    practiceTarget,
    checkPractice,
) where

import Array.Error
import Array.Lang
import Array.Puzzles (CheckResult (..))
import Array.Store.Api (StoreApi)
import Array.Value
import Data.List (nub)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Clock (addUTCTime, getCurrentTime)

{- | One generated practice. All of it is visible on the page: the concept
slug, the title, the prompt, any setup lines, the reference answer used to
compute the target, a short hint, and the seed that produced it.
-}
data Practice = Practice
    { prcConcept :: Text
    , prcTitle :: Text
    , prcPrompt :: Text
    , prcSetup :: [Text]
    -- ^ statements run before the answer, e.g. @x: 1 2 3@
    , prcAnswer :: Text
    -- ^ the reference answer; any expression with the same value passes
    , prcHint :: Text
    , prcSeed :: Int
    }
    deriving (Eq, Show)

{- | The stable, ordered practice concepts: slug and page title. Slugs and
titles must stay unique so links and tests can address them directly.
-}
practiceConcepts :: [(Text, Text)]
practiceConcepts
    | unique (map fst concepts) && unique (map snd concepts) = concepts
    | otherwise = error "practice concepts: slugs and titles must be unique"
  where
    concepts =
        [ ("add-to-vector", "Add to every item")
        , ("keep-above", "Keep items above a threshold")
        , ("running-total", "Running totals")
        , ("group-count", "Count each group")
        , ("harmonics", "Harmonics")
        , ("caesar-shift", "Caesar shift")
        ]
    unique xs = length (nub xs) == length xs

{- | The next seed offered by the New variation control. Wraps rather than
overflowing at 'maxBound'; every 'Int' remains a valid seed.
-}
nextPracticeSeed :: Int -> Int
nextPracticeSeed s = if s == maxBound then minBound else s + 1

{- | Generate a practice for a concept slug and any seed. Unknown concepts
give 'Nothing'; a seed always produces a deterministic practice.
-}
findPractice :: Text -> Int -> Maybe Practice
findPractice concept seed = case lookup concept generators of
    Nothing -> Nothing
    Just make -> Just (make seed)

generators :: [(Text, Int -> Practice)]
generators =
    [ ("add-to-vector", addToVector)
    , ("keep-above", keepAbove)
    , ("running-total", runningTotal)
    , ("group-count", groupCount)
    , ("harmonics", harmonics)
    , ("caesar-shift", caesarShift)
    ]

-- Seeded draws ---------------------------------------------------------------

{- | The 2^64 LCG state stream for a seed. Taking the seed modulo 2^64 makes
negative seeds and 'minBound' work just as well as small positive ones.
-}
seedWords :: Int -> [Integer]
seedWords seed = drop 1 (iterate step (toInteger seed `mod` modulus))
  where
    modulus = 18446744073709551616
    step x = (x * 6364136223846793005 + 1442695040888963407) `mod` modulus

{- | A value in @[lo, hi]@ from one word, using the high bits so neighbouring
seeds diverge quickly.
-}
draw :: Integer -> Int -> Int -> Int
draw word lo hi
    | hi <= lo = lo
    | otherwise = lo + fromInteger ((word `div` 4294967296) `mod` toInteger (hi - lo + 1))

drawAt :: [Integer] -> Int -> Int -> Int -> Int
drawAt words' i = draw (words' !! i)

showInts :: [Int] -> Text
showInts = T.unwords . map (T.pack . show)

showWords :: [Text] -> Text
showWords = T.unwords . map (\w -> "\"" <> w <> "\"")

-- Generators -----------------------------------------------------------------

addToVector :: Int -> Practice
addToVector seed =
    let ws = seedWords seed
        xs = [drawAt ws i 1 9 | i <- [0 .. 3]]
        k = drawAt ws 4 2 12
     in Practice
            { prcConcept = "add-to-vector"
            , prcTitle = "Add to every item"
            , prcPrompt = "Add " <> tshow k <> " to every item of x. Any expression that gives the resulting vector passes."
            , prcSetup = ["x: " <> showInts xs]
            , prcAnswer = "x+" <> tshow k
            , prcHint = "A number next to a vector applies to every item: try x+" <> tshow k <> "."
            , prcSeed = seed
            }

keepAbove :: Int -> Practice
keepAbove seed =
    let ws = seedWords seed
        k = drawAt ws 0 4 8
        below = drawAt ws 1 1 (k - 1)
        above = drawAt ws 2 (k + 1) 20
        xs = [below, above] <> [drawAt ws i 1 20 | i <- [3 .. 5]]
     in Practice
            { prcConcept = "keep-above"
            , prcTitle = "Keep items above a threshold"
            , prcPrompt = "Keep only the items of x that are greater than " <> tshow k <> ". Any expression that gives the resulting vector passes."
            , prcSetup = ["x: " <> showInts xs]
            , prcAnswer = "x@where x>" <> tshow k
            , prcHint = "x@where x>k picks the positions where x is greater than k; here k is " <> tshow k <> "."
            , prcSeed = seed
            }

runningTotal :: Int -> Practice
runningTotal seed =
    let ws = seedWords seed
        len = drawAt ws 0 5 8
        xs = [drawAt ws i 1 9 | i <- [1 .. len]]
     in Practice
            { prcConcept = "running-total"
            , prcTitle = "Running totals"
            , prcPrompt = "Give the running totals of x, one for each item."
            , prcSetup = ["x: " <> showInts xs]
            , prcAnswer = "+\\x"
            , prcHint = "+\\ is like +/ but keeps every step: +\\x gives the running totals of x."
            , prcSeed = seed
            }

groupCount :: Int -> Practice
groupCount seed =
    let ws = seedWords seed
        letters = ["a", "b", "c", "d"]
        len = drawAt ws 0 6 8
        xs = [letters !! drawAt ws i 0 3 | i <- [1 .. len]]
     in Practice
            { prcConcept = "group-count"
            , prcTitle = "Count each group"
            , prcPrompt = "Count how many times each letter of x appears."
            , prcSetup = ["x: " <> showWords xs]
            , prcAnswer = "count'group x"
            , prcHint = "group collects equal items; count' applies count to each group that group x found."
            , prcSeed = seed
            }

harmonics :: Int -> Practice
harmonics seed =
    let ws = seedWords seed
        f = drawAt ws 0 110 440
        n = drawAt ws 1 5 9
     in Practice
            { prcConcept = "harmonics"
            , prcTitle = "Harmonics"
            , prcPrompt = "A string vibrates " <> tshow f <> " times a second. Its harmonics are " <> tshow f <> ", " <> tshow (2 * f) <> ", " <> tshow (3 * f) <> ", ... Give its first " <> tshow n <> "."
            , prcSetup = ["f: " <> tshow f, "n: " <> tshow n]
            , prcAnswer = "f*1+til n"
            , prcHint = "Multiply f by the numbers 1 to n: f*1+til n."
            , prcSeed = seed
            }

caesarShift :: Int -> Practice
caesarShift seed =
    let ws = seedWords seed
        alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        len = drawAt ws 0 5 7
        letters = [T.singleton (alphabet !! drawAt ws i 0 25) | i <- [1 .. len]]
        k = drawAt ws 8 1 25
     in Practice
            { prcConcept = "caesar-shift"
            , prcTitle = "Caesar shift"
            , prcPrompt = "Shift every letter of the word \"" <> T.concat letters <> "\" by " <> tshow k <> " places along the alphabet. caesar[text;n] in the setup shifts text by n."
            , prcSetup =
                [ "caesar: {\"\" sv chr 65+(y+(ord \"\" vs x)-65) mod 26}"
                , "word: " <> T.singleton '"' <> T.concat letters <> T.singleton '"'
                , "k: " <> tshow k
                ]
            , prcAnswer = "caesar[word;k]"
            , prcHint = "Apply caesar to word and k: caesar[word;k]."
            , prcSeed = seed
            }

tshow :: Int -> Text
tshow = T.pack . show

-- Checking --------------------------------------------------------------------

{- | Run a practice's setup and then some text in a fresh environment built on
the prelude, under the same ten-second deadline as a Learn puzzle. Nothing
is written to the store and the console session is never involved.
-}
runPracticeIn :: StoreApi -> Practice -> Text -> IO (Either EvalError Value)
runPracticeIn store p src = do
    now <- getCurrentTime
    let deadline = Deadline (addUTCTime 10 now)
        go env [] = fmap fst <$> runText store deadline env src
        go env (s : rest) =
            runText store deadline env s >>= \case
                Left e -> pure (Left e)
                Right (_, env') -> go env' rest
    go baseEnv (prcSetup p)

-- | The value a practice asks for: its reference answer, evaluated.
practiceTarget :: StoreApi -> Practice -> IO (Either EvalError Value)
practiceTarget store p = runPracticeIn store p (prcAnswer p)

{- | Evaluate an answer and compare it with the target by value and shape.
Any expression that gives the target passes, however it was written. The
store is read-only here; no progress, guide or worksheet table is touched.
-}
checkPractice :: StoreApi -> Practice -> Text -> IO CheckResult
checkPractice store p src =
    runPracticeIn store p src >>= \case
        Left e -> pure (Failed e)
        Right mine ->
            practiceTarget store p >>= \case
                Left e -> pure (Failed e)
                Right target
                    | matchValue mine target -> pure (Solved mine)
                    | otherwise -> pure (Wrong mine target)
