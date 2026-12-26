-- | The learning game: puzzles as data, checked by the real evaluator.
module Array.Puzzles (
    Chapter (..),
    Puzzle (..),
    CheckResult (..),
    Progress (..),
    puzzles,
    chapters,
    chapterTitle,
    chapterBlurb,
    chapterNeeds,
    chapterWords,
    chapterVariation,
    findPuzzle,
    nextInChapter,
    isOpen,
    targetOf,
    checkAnswer,
    loadProgress,
    recordTry,
    resetProgress,
) where

import Array.Error
import Array.Lang
import Array.Store.Api
import Array.Store.DuckDB
import Array.Value
import Data.Int (Int64)
import Data.List (find)
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Time.Clock (addUTCTime, getCurrentTime)
import Data.Vector.Unboxed qualified as U

data Chapter = Arrays | TradingDay | AdExchange | Movies | Ciphers | Harmony | Sequences
    deriving (Eq, Ord, Show, Enum, Bounded)

chapters :: [Chapter]
chapters = [minBound .. maxBound]

chapterTitle :: Chapter -> Text
chapterTitle = \case
    Arrays -> "Arrays"
    TradingDay -> "A trading day"
    AdExchange -> "An ad exchange day"
    Movies -> "The movie database"
    Ciphers -> "Ciphers"
    Harmony -> "Pythagoras and harmony"
    Sequences -> "Number sequences"

chapterBlurb :: Chapter -> Text
chapterBlurb = \case
    Arrays -> "Whole vectors at a time, read right to left."
    TradingDay -> "A million trades over five days: the questions these tools were built for."
    AdExchange -> "A million auctions as a bidder sees them: site, device, exchange, floor, bid, win, click. Prices are per thousand impressions."
    Movies -> "Every title in a public film database: too big to read whole, so the plan matters."
    Ciphers -> "Newspaper-puzzle cryptography: text as a vector of letters, letters as numbers, and arithmetic on the lot."
    Harmony -> "Why some notes sound good together: a string, its harmonics, and the simple ratios Pythagoras found between them. No music needed, only division."
    Sequences -> "Twenty famous integer series and the hailstone walks, stored row by row — query them like any other table."

-- | Stored tables a chapter's puzzles read.
chapterNeeds :: Chapter -> [Text]
chapterNeeds = \case
    Arrays -> []
    TradingDay -> ["trades", "syms"]
    AdExchange -> ["auctions"]
    Movies -> ["titles"]
    Ciphers -> []
    Harmony -> []
    Sequences -> ["sequences"]

{- | The words a chapter has put to work, in the order they were met. Shown
on the chapter's recap card when its last puzzle is solved.
-}
chapterWords :: Chapter -> [Text]
chapterWords = \case
    Arrays -> ["+", "*", "til", "+/", "+\\", "avg", "#", "where", "@", "asc", "desc", "{x*x}", "'", "group", "count'"]
    TradingDay -> ["select", "by", "where", "sum", "first", "max", "min", "last", "deltas", "maxs", "lj", "xdesc", "#"]
    AdExchange -> ["select", "by", "avg", "sum", "%", "where", "sums", "won", "minwin", "_bid"]
    Movies -> ["select", "by", "where", "count", "avg", "div", "like", "xdesc", "#", "explain"]
    Ciphers -> ["vs", "ord", "chr", "sv", "caesar", "mod", "group", "count'", "flip", "!", "til", "'"]
    Harmony -> ["til", "xexp", "xlog", "log", "asc", "sin", "%", "_"]
    Sequences -> ["select", "by", "where", "count", "sum", "xdesc", "#", "name", "idx", "value"]

{- | One ungraded line offered on a chapter's recap: a small change to make
and run in the console, which never touches the puzzle progress.
-}
chapterVariation :: Chapter -> Text
chapterVariation = \case
    Arrays -> "1 2 3 4 5+100"
    TradingDay -> "select sum size by sym from trades where date=2026.01.06"
    AdExchange -> "select rate: avg won by exchange from auctions where format=\"banner\""
    Movies -> "count select id from titles where kind=\"movie\", year=1980"
    Ciphers -> "\"\" sv chr 65+(5+(ord \"\" vs \"GOODWARD\")-65) mod 26"
    Harmony -> "1.5 xexp til 8"
    Sequences -> "select idx, value from sequences where name=\"fib\", value<100"

data Puzzle = Puzzle
    { pzId :: Int
    , pzChapter :: Chapter
    , pzTitle :: Text
    , pzText :: Text
    , pzHint :: Text
    , pzHint2 :: Text
    -- ^ a more concrete hint, offered after a second miss
    , pzSetup :: [Text]
    -- ^ statements run before the answer, e.g. @x: 5 1 4 2@
    , pzAnswer :: Text
    -- ^ one answer that works; any expression giving the same value passes
    }

puzzles :: [Puzzle]
puzzles =
    zipWith
        (\i p -> p{pzId = i})
        [1 ..]
        [ -- Arrays
          Puzzle 0 Arrays "Add to every item" "Verbs work on whole vectors. Add 10 to each of 1 2 3." "A number next to a vector applies to every item: try 1 2 3*2 first." "Put the vector on the left and add 10 on the right: 1 2 3+10, but with the numbers of the question." [] "1 2 3+10"
        , Puzzle 0 Arrays "Right to left" "There is no precedence: 2*3+4 is 14, because 3+4 happens first. Make 10 from 2*3+4 by adding parentheses." "Wrap the part that should happen first." "The multiplication 2*3 has to happen before the addition, so put parentheses around 2*3: (2*3)+4." [] "(2*3)+4"
        , Puzzle 0 Arrays "Count up" "til 5 is 0 1 2 3 4. Make the numbers 1 to 10." "Add one to every item of til 10." "Start from til 10 and add 1 on the left: 1+til 10." [] "1+til 10"
        , Puzzle 0 Arrays "Fold" "An adverb changes a verb. +/ puts + between every item. Add up the numbers 1 to 100." "+/ in front of the vector from the last puzzle, made longer." "Write +/ followed by 1+til 100." [] "+/1+til 100"
        , Puzzle 0 Arrays "Scan" "+\\ is like +/ but keeps every step. Give the running total of 1 to 10." "Swap the slash for a backslash." "Take +/1+til 10 and replace / with a backslash: +\\1+til 10." [] "+\\1+til 10"
        , Puzzle 0 Arrays "Average" "x holds six numbers. Find their average." "There is a word for it; or fold with + and divide (%) by the count (#x)." "One word does it: avg x. Or (+/x)%#x gives the same value." ["x: 4 8 15 16 23 42"] "avg x"
        , Puzzle 0 Arrays "Keep some" "x>3 gives a boolean for each item; where turns trues into positions; @ picks by position. Keep the items of x greater than 3." "x@where … with the comparison on the right." "x@where x>3 picks the positions where x is greater than 3." ["x: 5 1 4 2 9 3"] "x@where x>3"
        , Puzzle 0 Arrays "Sort" "Put x in descending order." "asc sorts upwards and reverse turns a vector round; or there is desc." "desc x puts x in descending order." ["x: 5 1 4 2 9 3"] "desc x"
        , Puzzle 0 Arrays "Your own function" "{x*x} is a function of x. The adverb ' applies a function to each item. Square each of 1 to 5." "{x*x}' in front of the vector." "{x*x}'1+til 5 applies the squaring function to each item of 1 to 5." [] "{x*x}'1+til 5"
        , Puzzle 0 Arrays "Group and count" "group gives, for each distinct item, the positions where it appears. Count how many times each letter appears in x." "count' applies count to each group." "count'group x counts each group that group x found; count' applies count to every group." ["x: \"a\" \"b\" \"a\" \"c\" \"a\""] "count'group x"
        , -- A trading day
          Puzzle 0 TradingDay "Volume by symbol" "trades has a row per trade: date, time, sym, price, size. Total the size for each sym." "select <aggregate> by <key> from trades" "The aggregate is sum size and the key is sym: select sum size by sym from trades." [] "select sum size by sym from trades"
        , Puzzle 0 TradingDay "One day only" "The same, for 2026.01.05 only. A where clause comparing a stored column with a constant is applied by the database as it scans." "Add where date=2026.01.05 at the end." "Take select sum size by sym from trades and append where date=2026.01.05." [] "select sum size by sym from trades where date=2026.01.05"
        , Puzzle 0 TradingDay "Volume-weighted price" "The volume-weighted average price is the total of price*size divided by the total size. Compute it per sym, in a column named vwap." "vwap: (sum price*size)%sum size" "Name the column vwap in select: select vwap: (sum price*size)%sum size by sym from trades." [] "select vwap: (sum price*size)%sum size by sym from trades"
        , Puzzle 0 TradingDay "Open, high, low, close" "For 2026.01.05, give each sym's first, highest, lowest and last price, in columns named open, high, low and close." "first and last take the ends of each group; rows are in time order." "Group by sym after where date=2026.01.05, naming open: first price, high: max price, low: min price, close: last price." [] "select open: first price, high: max price, low: min price, close: last price by sym from trades where date=2026.01.05"
        , Puzzle 0 TradingDay "The biggest trades" "Give the five largest trades of 2026.01.09 by size, largest first, with all their columns." "\"size\" xdesc sorts a table by a column; 5# takes the first five rows." "Take 5# of \"size\" xdesc applied to select from trades where date=2026.01.09." [] "5#\"size\" xdesc select from trades where date=2026.01.09"
        , Puzzle 0 TradingDay "The biggest jump" "deltas gives each price less the one before. For each sym, find the largest single upward move, in a column named jump. Drop the first delta, which is the first price itself." "max 1_deltas price" "In the select by sym, name jump: max 1_deltas price." [] "select jump: max 1_deltas price by sym from trades"
        , Puzzle 0 TradingDay "The worst drawdown" "maxs is the running maximum. A drawdown is how far the price sits below its peak so far, as a fraction of the peak. Find each sym's worst, in a column named worst." "min (price-maxs price)%maxs price" "Name worst in select by sym: select worst: min (price-maxs price)%maxs price by sym from trades." [] "select worst: min (price-maxs price)%maxs price by sym from trades"
        , Puzzle 0 TradingDay "Volume by sector" "syms gives each sym's sector. lj joins it on to trades by the column they share. Total size by sector." "from trades lj syms" "Select sum size by sector from trades lj syms." [] "select sum size by sector from trades lj syms"
        , -- An ad exchange day
          Puzzle 0 AdExchange "Win rate" "auctions has a row per auction we bid in. won is a boolean, and the average of a boolean is the share that are true. Give the win rate per exchange, in a column named rate." "rate: avg won" "Select rate: avg won by exchange from auctions." [] "select rate: avg won by exchange from auctions"
        , Puzzle 0 AdExchange "Spend" "paid is what a won auction cost, per thousand impressions, and null when we lost. Give each campaign's spend in dollars, in a column named spend." "Sum paid (nulls are skipped) and divide by 1000." "Select spend: (sum paid)%1000 by campaign from auctions." [] "select spend: (sum paid)%1000 by campaign from auctions"
        , Puzzle 0 AdExchange "Click-through rate" "Give clicks per won auction for each format, in a column named ctr." "The sum of a boolean counts its trues: (sum clicked)%sum won" "Select ctr: (sum clicked)%sum won by format from auctions." [] "select ctr: (sum clicked)%sum won by format from auctions"
        , Puzzle 0 AdExchange "Cost per click" "Give dollars spent per click for each format, in a column named cpc." "Spend in dollars, divided by the number of clicks." "Select cpc: ((sum paid)%1000)%sum clicked by format from auctions." [] "select cpc: ((sum paid)%1000)%sum clicked by format from auctions"
        , Puzzle 0 AdExchange "Pacing" "For 2026.01.05, give the spend in dollars accumulated through the day: columns hour and spent. A select can read from another select." "First spend by hour; then sums over it: select hour, spent: sums spend from select …" "Inner query: select spend: (sum paid)%1000 by hour from auctions where date=2026.01.05; outer: select hour, spent: sums spend from it." [] "select hour, spent: sums spend from select spend: (sum paid)%1000 by hour from auctions where date=2026.01.05"
        , Puzzle 0 AdExchange "Left on the table" "minwin is the least that would have won. On auctions we won, bid-minwin is what we paid beyond what was needed. Give its average per exchange, in a column named over." "A boolean column can be a where clause by itself: where won" "Select over: avg bid-minwin by exchange from auctions where won." [] "select over: avg bid-minwin by exchange from auctions where won"
        , Puzzle 0 AdExchange "The win curve" "How does the chance of winning rise with the bid? For banner auctions, give the win rate for each 50-cent step of bid: columns bid and rate." "A key can be computed: by bid: 0.5*_bid%0.5 rounds each bid down to a step." "Select rate: avg won by bid: 0.5*_bid%0.5 from auctions where format=\"banner\"." [] "select rate: avg won by bid: 0.5*_bid%0.5 from auctions where format=\"banner\""
        , Puzzle 0 AdExchange "Bid ten per cent less" "Of the auctions we won, what share would we still have won bidding 10% less? Per exchange, in a column named kept." "Still won means minwin<=0.9*bid; average that boolean." "Select kept: avg minwin<=0.9*bid by exchange from auctions where won." [] "select kept: avg minwin<=0.9*bid by exchange from auctions where won"
        , -- The movie database
          Puzzle 0 Movies "A year of films" "titles has a row for everything in the database: id, kind, title, year, minutes, genres, rating, votes. How many films (kind \"movie\") are from 1999?" "count select id from titles where …, …" "Count select id from titles where kind=\"movie\", year=1999." [] "count select id from titles where kind=\"movie\", year=1999"
        , Puzzle 0 Movies "Films per decade" "Count films by decade: columns decade and n. Titles with no year have a null year, and any comparison with a null is false." "by decade: 10*year div 10, and where year>0 to leave the nulls out." "Select n: count id by decade: 10*year div 10 from titles where kind=\"movie\", year>0." [] "select n: count id by decade: 10*year div 10 from titles where kind=\"movie\", year>0"
        , Puzzle 0 Movies "Best rated" "Give title, year and rating of the ten best-rated films that have more than 100000 votes, best first." "Select the three columns with both conditions, sort with \"rating\" xdesc, take 10." "10#\"rating\" xdesc select title, year, rating from titles where kind=\"movie\", votes>100000." [] "10#\"rating\" xdesc select title, year, rating from titles where kind=\"movie\", votes>100000"
        , Puzzle 0 Movies "Running times" "Have films got longer? Give the average minutes by decade for films with a known year and running time." "The films-per-decade query, with avg minutes and one more where." "Select avg minutes by decade: 10*year div 10 from titles where kind=\"movie\", year>0, minutes>0." [] "select avg minutes by decade: 10*year div 10 from titles where kind=\"movie\", year>0, minutes>0"
        , Puzzle 0 Movies "A genre" "genres is text such as \"Horror,Thriller\". For films with more than 1000 votes whose genres include Horror, give the count (as n) and the average rating." "like matches a pattern with * for anything: genres like \"*Horror*\"" "Select n: count id, avg rating from titles where kind=\"movie\", votes>1000, genres like \"*Horror*\"." [] "select n: count id, avg rating from titles where kind=\"movie\", votes>1000, genres like \"*Horror*\""
        , Puzzle 0 Movies "Read the plan" "explain shows what the database does and what the evaluator does. Only the leading clauses that compare a column with a constant go to the database. Run explain select title from titles where kind=\"movie\", genres like \"*Noir*\", year=1950, then reorder the clauses so both comparisons go to DuckDB." "Put the like clause last." "After where kind=\"movie\", put year=1950 before genres like \"*Noir*\" in the explain query." [] "explain select title from titles where kind=\"movie\", year=1950, genres like \"*Noir*\""
        , -- Ciphers
          Puzzle 0 Ciphers "Letters" "vs splits text at a separator, and an empty separator splits it into its letters. Split HELLO into letters." "\"\" vs \"HELLO\"" "Use an empty string as the left argument of vs: \"\" vs \"HELLO\"." [] "\"\" vs \"HELLO\""
        , Puzzle 0 Ciphers "Letters as numbers" "ord gives each letter's code: A is 65, Z is 90. Give the codes of the letters of HELLO." "ord in front of the last answer." "ord each letter: ord \"\" vs \"HELLO\"." [] "ord \"\" vs \"HELLO\""
        , Puzzle 0 Ciphers "A Caesar cipher" "Shift every letter of HELLO three places along the alphabet. Take 65 off the codes to get 0 to 25, add 3, wrap round with mod 26, add 65 back, turn the codes into letters with chr and join them with sv." "\"\" sv chr 65+(3+(ord \"\" vs \"HELLO\")-65) mod 26" "Keep the outer shape: \"\" sv chr 65+(3+(ord \"\" vs \"HELLO\")-65) mod 26." [] "\"\" sv chr 65+(3+(ord \"\" vs \"HELLO\")-65) mod 26"
        , Puzzle 0 Ciphers "Try every shift" "caesar[text;n] shifts text by n. Somebody shifted a word to get KHOOR. Give all 26 shifts of it, as a list; one of them is the word." "{caesar[\"KHOOR\";x]}'til 26" "Apply the function {caesar[\"KHOOR\";x]} to each shift in til 26." ["caesar: {\"\" sv chr 65+(y+(ord \"\" vs x)-65) mod 26}"] "{caesar[\"KHOOR\";x]}'til 26"
        , Puzzle 0 Ciphers "Count the letters" "Solving a cryptogram starts with counting letters, since the commonest is probably E. Count each letter of the message in msg: columns c and n." "Make a one-column table of the letters and group it: select n: count c by c from flip (,\"c\")!,\"\" vs msg" "Use select n: count c by c from flip (,\"c\")!,\"\" vs msg." ["msg: \"WKHTXLFNEURZQIRAMXPSVRYHUWKHODCBGRJ\""] "select n: count c by c from flip (,\"c\")!,\"\" vs msg"
        , Puzzle 0 Ciphers "A Vigenere cipher" "Vigenere shifts each letter by a different amount, taken from a key word repeated along the message. Encipher ATTACKATDAWN with the key word LEMON, held in kw. Taking more items than a vector has starts it again from the front." "The shifts are (count \"\" vs msg)#(ord \"\" vs kw)-65; add them to the message's own 0-to-25 codes." "Wrap with \"\" sv chr 65+(((ord \"\" vs msg)-65)+(count \"\" vs msg)#(ord \"\" vs kw)-65) mod 26." ["msg: \"ATTACKATDAWN\"", "kw: \"LEMON\""] "\"\" sv chr 65+(((ord \"\" vs msg)-65)+(count \"\" vs msg)#(ord \"\" vs kw)-65) mod 26"
        , -- Pythagoras and harmony
          Puzzle 0 Harmony "Harmonics" "A stretched string does not make one sound. It vibrates as a whole, and also in halves, thirds, quarters and so on, all at once. If the whole string vibrates 110 times a second, the halves vibrate 220 times, the thirds 330. These are its harmonics. Give the first eight." "Multiply 110 by the numbers 1 to 8." "110*1+til 8 multiplies 110 by 1 through 8." [] "110*1+til 8"
        , Puzzle 0 Harmony "Intervals are ratios" "Pythagoras noticed that what the ear hears between two notes is the ratio of their speeds, not the difference. h holds the eight harmonics. Divide each one by the one below it. The first three answers are the most pleasing intervals there are: 2 (an octave), 1.5 (a fifth) and 1.333 (a fourth)." "1_h drops the first item and -1_h drops the last, so the two line up each harmonic with the one below." "Divide the dropped-first vector by the dropped-last vector: (1_h)%-1_h." ["h: 110*1+til 8"] "(1_h)%-1_h"
        , Puzzle 0 Harmony "Stacking fifths" "A fifth is the ratio 1.5. Going up a fifth, then another, then another, multiplies by 1.5 each time. xexp raises a number to a power: 1.5 xexp 2 is 1.5 times 1.5. Give the ratios reached by going up 0, 1, 2, 3 and 4 fifths from a starting note." "1.5 xexp til 5" "Use xexp with 1.5 on the left and til 5 on the right: 1.5 xexp til 5." [] "1.5 xexp til 5"
        , Puzzle 0 Harmony "A scale from fifths" "Doubling a note's speed gives the same note an octave higher, so any ratio can be halved or doubled until it lies between 1 and 2. r holds seven fifths in a row, starting one fifth below the home note. Bring each into the range 1 to 2 and sort them. The result is the major scale, made from nothing but the ratio 3 to 2." "How many times does 2 go into r? That is _(log r)%log 2. Divide r by 2 xexp that, then sort with asc. Or work in logs to base 2, where an octave is exactly 1: 2 xexp {asc x-_x} 2 xlog r" "Divide r by 2 xexp _(log r)%log 2, then sort with asc: asc r%2 xexp _(log r)%log 2." ["r: 1.5 xexp -1+til 7"] "asc r%2 xexp _(log r)%log 2"
        , Puzzle 0 Harmony "The comma" "Twelve fifths in a row should land on the same note as seven octaves. They do not quite. Divide one by the other to find the small gap, called the Pythagorean comma. It is why a piano is tuned slightly off these pure ratios." "Twelve fifths is 1.5 xexp 12 and seven octaves is 2 xexp 7." "Divide the two ratios: (1.5 xexp 12)%2 xexp 7." [] "(1.5 xexp 12)%2 xexp 7"
        , Puzzle 0 Harmony "Two notes, one wave" "Sound is a wave, and two notes played together simply add. t holds 400 moments in time. sin t is a pure note; sin 1.5*t is the note a fifth above it. Add them and look at the chart: the shape repeats neatly, and that regularity is what the ear hears as harmony." "(sin t)+sin 1.5*t" "Add sin t to sin 1.5*t: (sin t)+sin 1.5*t." ["t: 6.2832*(til 400)%100"] "(sin t)+sin 1.5*t"
        , Puzzle 0 Harmony "The Lambdoma" "Hans Kayser set the harmonics out as a table, the Lambdoma: across the top the harmonics 1, 2, 3, 4 of a string, and down the side the same numbers as divisors, the subharmonics. Each cell is a number across divided by a number down. n holds 1 2 3 4. Give the table as four rows, one for each divisor. Every cell on the diagonal is 1: the same note, reached in different ways." "A small function that divides n by its argument, applied to each item of n: {n%x}'n" "Apply {n%x} to each item of n with the adverb ': {n%x}'n." ["n: 1+til 4"] "{n%x}'n"
        , -- Number sequences
          Puzzle 0 Sequences "The table of series" "sequences has name, idx, value: one row per term of twenty famous integer series. Select the values of fib." "select <column> from sequences where name=\"fib\"" "Select value from sequences where name=\"fib\"." [] "select value from sequences where name=\"fib\""
        , Puzzle 0 Sequences "Count the terms" "Give each series' name and how many terms it has, in a column n." "Group by name, and count the value column in each group." "Select n: count value by name from sequences." [] "select n: count value by name from sequences"
        , Puzzle 0 Sequences "Total each series" "Give each series' name and the sum of its values, in a column total." "The same shape as the last puzzle, with sum instead of count." "Select total: sum value by name from sequences." [] "select total: sum value by name from sequences"
        , Puzzle 0 Sequences "The longest hailstone walk" "In the hailstone rows, idx is the starting number and value is the number of steps to 1. Give idx and value of the longest walk under 100, longest first, one row." "\"value\" xdesc sorts a table by a column, largest first; 1# takes the first row." "Take 1#\"value\" xdesc select idx, value from sequences where name=\"hailstone\"." [] "1#\"value\" xdesc select idx, value from sequences where name=\"hailstone\""
        , Puzzle 0 Sequences "The series with the most terms" "Give the name and term count (column n) of the series with the most rows." "Count the value column by name, sort by n descending, take one row." "1#\"n\" xdesc select n: count value by name from sequences." [] "1#\"n\" xdesc select n: count value by name from sequences"
        , Puzzle 0 Sequences "Powers above 100" "The series named powers2 holds its terms by idx. Give its idx and value for the terms above 100." "Two where clauses separated by a comma both have to hold: name=\"powers2\", value>100." "Select idx, value from sequences where name=\"powers2\", value>100." [] "select idx, value from sequences where name=\"powers2\", value>100"
        ]

findPuzzle :: Int -> Maybe Puzzle
findPuzzle i = find ((== i) . pzId) puzzles

-- | The puzzle after this one in the same chapter.
nextInChapter :: Puzzle -> Maybe Puzzle
nextInChapter p = find (\q -> pzId q == pzId p + 1 && pzChapter q == pzChapter p) puzzles

data Progress = Progress {prTries :: Int, prSolved :: Bool}
    deriving (Eq, Show)

{- | A puzzle is open when it starts its chapter or the one before it in the
chapter is solved. Chapters do not depend on each other.
-}
isOpen :: M.Map Int Progress -> Puzzle -> Bool
isOpen progress p = case find (\q -> pzId q == pzId p - 1 && pzChapter q == pzChapter p) puzzles of
    Nothing -> True
    Just before -> maybe False prSolved (M.lookup (pzId before) progress)

data CheckResult
    = Solved Value
    | Wrong {got :: Value, wanted :: Value}
    | Failed EvalError

-- | Run a puzzle's setup and then some text, in a session of its own.
runIn :: StoreApi -> Puzzle -> Text -> IO (Either EvalError Value)
runIn store p src = do
    now <- getCurrentTime
    let deadline = Deadline (addUTCTime 10 now)
        go env [] = fmap fst <$> runText store deadline env src
        go env (s : rest) =
            runText store deadline env s >>= \case
                Left e -> pure (Left e)
                Right (_, env') -> go env' rest
    go baseEnv (pzSetup p)

-- | The value a puzzle asks for: its reference answer, evaluated.
targetOf :: StoreApi -> Puzzle -> IO (Either EvalError Value)
targetOf store p = runIn store p (pzAnswer p)

{- | Evaluate an answer and compare it with the target by value and shape.
How the answer was written does not matter.
-}
checkAnswer :: StoreApi -> Puzzle -> Text -> IO CheckResult
checkAnswer store p src =
    runIn store p src >>= \case
        Left e -> pure (Failed e)
        Right mine ->
            targetOf store p >>= \case
                Left e -> pure (Failed e)
                Right target
                    | matchValue mine target -> pure (Solved mine)
                    | otherwise -> pure (Wrong mine target)

ensureProgressTable :: StoreHandle -> IO ()
ensureProgressTable h = runSql h "CREATE TABLE IF NOT EXISTS _progress(puzzle_id BIGINT PRIMARY KEY, tries BIGINT, solved BOOLEAN)" []

loadProgress :: StoreHandle -> IO (M.Map Int Progress)
loadProgress h = do
    ensureProgressTable h
    Table cs <- queryTable h "SELECT puzzle_id, tries, solved FROM _progress" []
    pure $ case (lookup "puzzle_id" cs, lookup "tries" cs, lookup "solved" cs) of
        (Just (CInt ids), Just (CInt tries), Just (CBool solved)) ->
            M.fromList [(fromIntegral i, Progress (fromIntegral t) s) | (i, t, s) <- zip3 (U.toList ids) (U.toList tries) (U.toList solved)]
        _ -> M.empty

-- | Count one try at a puzzle. Once solved, a puzzle stays solved.
recordTry :: StoreHandle -> Int -> Bool -> IO ()
recordTry h puzzle solved = do
    ensureProgressTable h
    runSql
        h
        "INSERT INTO _progress VALUES (?, 1, ?) ON CONFLICT (puzzle_id) DO UPDATE SET tries = _progress.tries + 1, solved = _progress.solved OR excluded.solved"
        [PInt (fromIntegral puzzle :: Int64), PBool solved]

{- | Forget every puzzle's progress. The sample tables, the guide's ticks and
worksheets are untouched.
-}
resetProgress :: StoreHandle -> IO ()
resetProgress h = do
    ensureProgressTable h
    runSql h "DELETE FROM _progress" []
