-- | The pages: one chassis, and a view for each of Console, Learn and Tables.
module Web.Pages (
    page,
    consoleView,
    historyPanel,
    learnView,
    puzzleView,
    practiceView,
    practiceCheckCard,
    checkCard,
    hintCard,
    answerCard,
    tablesView,
    TableCard (..),
    hx,
    attr,
    glyphs,
    examples,
    quickStartView,
    quickStartProgram,
    quickStartSnippets,
    booksView,
    booksSnippets,
    chapterMap,
    MapEntry (..),
) where

import Array.Error (EvalError)
import Array.Practice
import Array.Puzzles
import Array.Value (ColType (..), Value)
import Control.Monad (forM_, unless, when)
import Data.Aeson qualified as A
import Data.Map.Strict qualified as M
import Data.Maybe (isJust, listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import Data.Text.Lazy qualified as TL
import Data.Text.Lazy.Encoding qualified as TLE
import Lucid
import Network.HTTP.Types (urlEncode)
import Web.Assets
import Web.Companion (CompanionFile (..), CompanionSection (..), companionDocs, companionFileHref, companionHref, companionSectionFor)
import Web.Explore (experiments)
import Web.Glossary (wordPanel)
import Web.Guide (Frame (..), Lesson (..), firstUnsolved, frameHref, lessons)
import Web.Render
import Web.UI (attr, hx)
import Web.UI qualified as UI

{- | The whole page around a view. Assets load once here; views are swapped
into @#view@ by htmx after that. The header groups the room's surfaces by
purpose — Work, Learn, Reference — so a page does not have to be found by
trial and error. The active link is marked both visually and with
@aria-current@.
-}
page :: Text -> Text -> Html () -> Html ()
page version path view =
    doctypehtml_ $ do
        head_ $ do
            meta_ [charset_ "utf-8"]
            meta_ [name_ "viewport", content_ "width=device-width, initial-scale=1"]
            title_ "Goodward"
            link_ [rel_ "stylesheet", href_ (assetPath litewind), integrity_ (assetIntegrity litewind)]
            link_ [rel_ "stylesheet", href_ "/assets/theme.css"]
            link_ [rel_ "stylesheet", href_ "/assets/app.css"]
            vendoredScript htmx []
            vendoredScript echarts []
            script_ [src_ "/assets/app.js"] ("" :: Text)
            vendoredScript alpine [defer_ ""]
        body_ [class_ "min-h-screen bg-gray-50 text-gray-900", attr "x-data" ""] $ do
            a_ [href_ "#view", class_ "skip-link"] "Skip to content"
            header_ [class_ "site-header"] $
                div_ [class_ "max-w-7xl mx-auto px-6 py-3 flex flex-wrap items-center gap-x-4 gap-y-2"] $ do
                    div_ [class_ "flex items-center gap-2"] $ do
                        a_ [href_ "/console", class_ "site-brand"] "Goodward"
                        UI.badgeMuted "local"
                    nav_ [class_ "site-nav ml-auto", attr "aria-label" "Main navigation"] $ do
                        navGroup "Work" [("/console", "Console"), ("/explore", "Explore")]
                        navGroup "Learn" [("/start", "Quick start"), ("/guide", "Guide"), ("/learn", "Learn"), ("/books", "Books")]
                        navGroup "Reference" [("/primer", "Primer"), ("/recursion", "Recursion"), ("/tables", "Tables")]
            main_ [id_ "view", class_ "max-w-7xl mx-auto px-6 py-6"] view
            footer_ [class_ "max-w-7xl mx-auto px-6 py-6 text-xs text-gray-500"] $ do
                toHtml ("goodward " <> version <> " · a small array language over DuckDB, written in Haskell · ")
                a_ [href_ "/teach", class_ "text-gray-400 hover:text-gray-700 hover:underline"] "Teaching"
  where
    teacherSuffixFromPath = if "?teacher=1" `T.isSuffixOf` path then "?teacher=1" else ""
    vendoredScript a extra = script_ ([src_ (assetPath a), integrity_ (assetIntegrity a)] <> extra) ("" :: Text)
    navGroup :: Text -> [(Text, Text)] -> Html ()
    navGroup label links =
        div_ [class_ "nav-group"] $ do
            span_ [class_ "nav-group-label"] (toHtml label)
            div_ [class_ "nav-links"] $
                forM_ links $ \(base, text) -> do
                    let href = if base == "/learn" then base <> teacherSuffixFromPath else base
                        active = base `T.isPrefixOf` path
                        linkClass = "nav-link" <> (if active then " is-active" else "")
                        currentAttrs = [attr "aria-current" "page" | active]
                    a_
                        ( [ href_ href
                          , hx "get" href
                          , hx "target" "#view"
                          , hx "push-url" "true"
                          , class_ linkClass
                          , attr "data-nav-link" ""
                          , attr "data-nav-base" base
                          ]
                            <> currentAttrs
                        )
                        (toHtml text)

-- | The kernel glyphs: what each means alone and between two things.
glyphs :: [(Text, Text, Text)]
glyphs =
    [ ("+", "", "add")
    , ("-", "negate", "subtract")
    , ("*", "", "multiply")
    , ("%", "reciprocal", "divide")
    , ("!", "til", "make dictionary")
    , ("#", "count", "take")
    , ("_", "floor", "drop")
    , (",", "enlist", "join")
    , ("@", "first", "index")
    , ("&", "where", "min / and")
    , ("|", "reverse", "max / or")
    , ("=", "group", "equals")
    , ("<", "iasc", "less")
    , (">", "idesc", "greater")
    , ("~", "not", "match")
    , ("?", "distinct", "find")
    , ("^", "asc", "")
    ]

{- | Things to run, by subject. The last group makes its data up as it
goes: random steps, waves and noise, the same every time for a given seed.
-}
examples :: [(Text, [(Text, Text)])]
examples =
    [
        ( "Arrays"
        ,
            [ ("Count to ten", "1+til 10")
            , ("Running total", "+\\1+til 10")
            ]
        )
    ,
        ( "The books"
        ,
            [ ("The slope of x squared at 3, measured by nudging", "grad[{x*x};3]")
            , ("Walk downhill to the bottom of x squared", "{x-0.01*grad[{+/x*x};x]}/[200;1.0 1.0]")
            , ("A matrix product: two rows of three against three rows of two", "((2 3) reshape 1.0+til 6) mm ((3 2) reshape 1.0+til 6)")
            , ("Standard normals from a seed: the average and spread of ten thousand", "(avg gauss 10000),dev gauss 10000")
            , ("A softmax: three scores become chances", "sm: {[z] e: exp z-max z; e%sum e}\nsm 0.3 1.2 -0.7")
            , ("The same softmax at a score of 1200, where it must not overflow", "sm: {[z] e: exp z-max z; e%sum e}\nsm 0.3 1200.0 -0.7")
            , ("Transpose: rows become columns", "trans ((1 2 3);(4 5 6))")
            , ("A table is its columns; trans makes rows of them", "t2: flip (\"k\";\"v\")!(\"a\" \"b\";3.0 4.0)\nfirst trans value t2")
            , ("A column meets rows of its width: a bias, with no lambda", "((2 3) reshape 1.0+til 6)+(10.0 20.0 30.0)")
            , ("A bias reaches every row of a batch", "rows: (17 4) reshape 0.0+til 68\n{x+1.0 2.0 3.0 4.0}'rows")
            , ("Dropout: zero half the items, the average kept", "dropout[1+til 8;0.5;7]")
            , ("Dropout on a batch: whole rows go", "rows: (3 4) reshape 1.0+til 12\ndropout[rows;0.5;7]")
            ]
        )
    ,
        ( "Gann"
        ,
            [ ("Square of nine: the spiral, two hundred turns of 89 degrees", "turtle 200#89")
            , ("Square of nine levels: the odd squares", "{(1+2*x)*1+2*x}'til 5")
            , ("The wheel: every eighth of a turn, in degrees", "360*(til 8)%8")
            , ("Cycles: one turn of the circle is one cycle", "circle 360*(til 12)%12")
            , ("Days of the year: the day count folded into a turn", "mod[500;360]")
            , ("Swing highs: the running high of the walk", "maxs 100 104 102 108 105 112 109 106 103 99 101 97.0")
            , ("Retracements of a range from 100 to 200", "lo: 100.0; hi: 200.0; lo+(hi-lo)*0 0.382 0.5 0.618 1")
            , ("Price bands: the ladder a price falls into", "0 1 2 4 8 bin 0.5 1.5 3 9")
            , ("The trend line: start and slope of a rising line", "x: 0.1*til 10; y: 101+2*x; y lsq (1+0*x;x)")
            , ("The moving picture: a three-day average", "3 mavg 10 20 30 40 50")
            , ("The honest backtest: a seeded walk, the rule against random entries", "sg: {[seed;n] m: (n+1) div 2; r: rand[seed;2*m]; b: 0=(til 2*m) mod 2; u: r@&b; v: r@&~b; n#(((sqrt -2*log u)*cos 6.283185307179586*v),((sqrt -2*log u)*sin 6.283185307179586*v))}\nwalk: {[seed;n] 100+sums 0.5+sg[seed;n]}\npick: {[k;n;s] (til n) in k#idesc rand[s;n]}\nruleRet: {[seed] w: walk[seed;250]; ret: w%prev w; pos: w>10 mavg w; sum ret*pos}\nrandRet: {[seed] w: walk[seed;250]; ret: w%prev w; k: sum w>10 mavg w; rp: pick[k;count w;seed+1000]; sum ret*rp}\nruleRet'1 2 3 4 5\nrandRet'1 2 3 4 5")
            ]
        )
    ,
        ( "Boas"
        ,
            [ ("Complex numbers by pairs: add, multiply, and i squared is -1", "mul: {[z;w] (((z@0)*(w@0))-(z@1)*(w@1);((z@0)*(w@1))+(z@1)*(w@0))}\n(3.0 4.0)+(1.0 -2.0)\nmul[1.0 2.0;3.0 4.0]\nmul[0.0 1.0;0.0 1.0]")
            , ("A geometric series: the sum of 1/2^k to k=29 is 2", "+/2 xexp neg til 30")
            , ("The exponential as its power series", "fac: {*/1+til x}\nsum {1%fac x}'til 12")
            , ("The sine series equals sin 1", "fac: {*/1+til x}\nsink: {[k] ((-1 xexp k)*1%fac (2*k)+1)}\nsum {sink x}'til 10")
            , ("The hyperbolics the book's series lean on", "sinh 1.0\ncosh 1.0\ntanh 0.5")
            , ("Partial derivatives at once, exactly: df/dx, df/dy of x^2 y + y^3 at (2,3)", "f2: {[p] a: first p; b: p@1; (a*a*b)+(b*b*b)}\ngrad[f2;2 3.0]")
            , ("Quadrature: the trapezoid rule on x^2, and Simpson's rule", "trap: {[f;a;b;n] h: (b-a)%n; x: a+h*til n+1; y: f'x; h*((sum y)-((0.5*first y)+(0.5*last y)))}\ntrap[{x*x};0.0;1.0;1000]")
            , ("Dot product and cross product", "dot: {sum x*y}\ndot[1 2 3.0;4 5 6.0]\ncross: {[a;b] (((a@1)*b@2)-(a@2)*b@1;((a@2)*b@0)-(a@0)*b@2;((a@0)*b@1)-(a@1)*b@0)}\ncross[1 0 0.0;0 1 0.0]")
            , ("An ODE step: Euler and RK4 on y' = y to x = 1", "estep: {[ff;hh;st] x: st@0; y: st@1; (x+hh;y+hh*ff[x;y])}\neuler: {[f;x0;y0;h;n] g: {estep[f;h;x]}; g/[n;(x0;y0)]}\nryn: {[x;y] y}\neuler[ryn;0.0;1.0;0.1;10]")
            , ("A Legendre polynomial from its formula: P2(1) = 1", "leg2: {((3*x*x)-1)%2}\nleg2 1.0")
            , ("Bessel J0 as a power series", "fac: {*/1+til x}\nj0: {[z] k: til 20; +/{[n] ((-1 xexp n)*((z%2) xexp 2*n))%(fac n)*fac n}'k}\nj0 1.0")
            , ("Probability: pi by Monte Carlo, a hundred thousand points", "4*avg 1>+/{x*x}'(rand[1;100000];rand[2;100000])")
            ]
        )
    ,
        ( "Turtle"
        ,
            [ ("A square: four right turns", "turtle 4#90")
            , ("A triangle: three turns of a third", "turtle 3#120")
            , ("A five-pointed star", "turtle 5#144")
            , ("A circle, from thirty-six small turns", "turtle 36#10")
            , ("The golden spiral: 89 degrees, two hundred times", "turtle 200#89")
            ]
        )
    ,
        ( "Trading"
        ,
            [ ("Average price by symbol", "select avg price by sym from trades")
            , ("Volume-weighted price on one day", "select vwap: (sum price*size)%sum size by sym from trades where date=2026.01.05")
            ]
        )
    ,
        ( "Ad auctions"
        , adExamples
        )
    ,
        ( "Simulated auctions"
        ,
            [ ("A clearing price that wanders: a random walk", "sums rand[7;500]-0.5")
            , ("A day of bid requests: a wave plus noise", "100+(40*sin 6.2832*(til 96)%96)+10*rand[5;96]-0.5")
            , ("Win rate for each bid against a made-up market", "{x!{avg x>={1+3*x*x} rand[3;10000]}'x} 0.5*1+til 12")
            , ("Budget spent through a day of random wins", "sums 2.5*rand[9;300]<0.35")
            , ("Pick at random in proportion to a score: scores 1, 3 and 9, a thousand picks", "count'group (\"a\";\"b\";\"c\")@{+/x>0.0769 0.3077}'rand[4;1000]")
            , ("A bid spread: 4.00 moved up or down by as much as a tenth, five thousand times", "select n: count bid by step: 0.1*_bid%0.1 from flip (,\"bid\")!,4*0.9+0.2*rand[6;5000]")
            , ("Change the seed (the first number) and run again", "sums rand[8;500]-0.5")
            ]
        )
    ,
        ( "Repeating and simulating"
        ,
            [ ("Double five times, keeping each value", "{x*2}\\[5;1]")
            , ("Newton's method: improve a guess at the square root of 2 until it stops changing", "{(x+2%x)%2}\\ 1.0")
            , ("Halve an interval forty times to trap the square root of 2", "{m: avg x; ?[2>m*m; m,x@1; (x@0),m]}/[40;1 2.0]")
            , ("Monte Carlo: estimate pi from a hundred thousand random points", "4*avg 1>+/{x*x}'(rand[1;100000];rand[2;100000])")
            , ("A day's spend, an auction at a time, until a budget of 20 runs out", "{?[x<20;x+2.5*y<0.35;x]}\\[0;rand[9;300]]")
            , ("A thousand simulated days of spend, sorted: the range to expect", "asc {sum 2.5*rand[x;300]<0.35}'til 1000")
            , ("A forest of three one-question trees voting on each bid", "{avg x>2 3.5 5}'0.5*1+til 12")
            ]
        )
    ,
        ( "Statistics"
        ,
            [ ("A price averaged by size, the short way", "select vwap: size wavg price by sym from trades where date=2026.01.05")
            , ("Does the least winning price follow the floor? A correlation for each format", "select follows: floor cor minwin by format from auctions")
            , ("A wandering price and its 25-step moving average", "25 mavg sums rand[7;500]-0.5")
            , ("Which price band each bid falls in: bands start at 0, 1, 2, 4 and 8", "0 1 2 4 8 bin 0.5 1.5 3 9")
            , ("Spend counted into those bands", "select spend: (sum paid)%1000 by band: 0 1 2 4 8@0 1 2 4 8 bin bid from auctions where won")
            , ("Fit a straight line to noisy points made from 3 plus 2 times x: start and slope", "{(3+(2*x)+rand[5;50]-0.5) lsq (1+0*x;x)} 0.1*1+til 50")
            , ("How win rate rises with bid on one exchange, as a fitted line", "{(x@\"rate\") lsq (1+0*x@\"bid\";x@\"bid\")} select rate: avg won by bid: 0.5*_bid%0.5 from auctions where exchange=\"mesa\"")
            ]
        )
    ,
        ( "Learning from data"
        ,
            [ ("A line, as a function that makes a function", learnerLine <> "\n(line 2 1 4 3.0) 1.0 0.5")
            , ("How wrong a guess is: the loss of the line through nothing", learnerLoss <> "\nobj 0 0.0")
            , ("Which way is downhill: the slope of the loss for each number of the guess", learnerLoss <> "\ngrad[obj;0 0.0]")
            , ("Walk downhill a thousand small steps: the line that fits", learnerLoss <> "\n{x-0.01*grad[obj;x]}/[1000;0 0.0]")
            , ("Watch the loss fall over the first sixty steps", learnerLoss <> "\nobj'{x-0.01*grad[obj;x]}\\[60;0 0.0]")
            , ("The shape of a list of lists", "shape ((1 2 3);(4 5 6))")
            , ("Win rates that should rise with the bid but wobble, made to rise: isotonic regression", pavSource <> "\nrates: 0.05 0.12 0.10 0.22 0.31 0.28 0.45 0.60 0.58 0.74\nbids: 0.5*1+til 10\nbids!pav[rates;10#1.0]")
            ]
        )
    ,
        ( "Project Euler"
        ,
            [ ("1. Add up the numbers below 1000 that 3 or 5 divides", "x: til 1000\nsum x@&(0=x mod 3)|0=x mod 5")
            , ("2. Add up the even Fibonacci numbers below four million", "f: {x,sum -2#x}/[{4000000>last x};1 2]\nsum f@&(0=f mod 2)&f<4000000")
            , ("3. The largest prime that divides 600851475143", "first {?[0=(x@0) mod x@1;((x@0) div x@1),x@1;(x@0),1+x@1]}/[{(x@0)>=(x@1)*x@1};600851475143 2]")
            , ("5. The smallest number that every number from 1 to 20 divides", "gcd: {[a;b] first {(x@1),(x@0) mod x@1}/[{0<x@1};a,b]}\n{[a;b] (a*b) div gcd[a;b]}/1+til 20")
            , ("6. The square of the sum of 1 to 100, less the sum of their squares", "{((sum x)*sum x)-sum x*x} 1+til 100")
            , ("9. The right triangle whose whole-number sides add up to 1000: multiply its sides", "a: 1+til 499\nb: (500000-1000*a)%1000-a\nk: first where (b=_b)&b>a\n(a@k)*(b@k)*1000-(a@k)+b@k")
            , ("15. The number of routes across a 20 by 20 grid", "_0.5+*/(21+til 20)%1+til 20")
            ]
        )
    ,
        ( "Ciphers"
        ,
            [ ("A Caesar cipher: every letter three along", "\"\" sv chr 65+(3+(ord \"\" vs \"HELLO\")-65) mod 26")
            , ("Every shift of a secret word; one of them reads", "{\"\" sv chr 65+(x+(ord \"\" vs \"KHOOR\")-65) mod 26}'til 26")
            , ("A Vigenere cipher: shifts from a repeating key", "{\"\" sv chr 65+(((ord \"\" vs x)-65)+(count \"\" vs x)#(ord \"\" vs y)-65) mod 26}[\"ATTACKATDAWN\";\"LEMON\"]")
            , ("Count the letters of a message", "\"n\" xdesc select n: count c by c from flip (,\"c\")!,\"\" vs \"WKHTXLFNEURZQIRAMXPSVRYHUWKHODCBGRJ\"")
            ]
        )
    ,
        ( "Harmony"
        ,
            [ ("The ways a string can vibrate: its first six harmonics, drawn one above the next", "waves {sin 3.14159*x*(til 200)%199}'1+til 6")
            , ("Where to stop a string to hear each interval: half way for the octave, two thirds for the fifth", "ruler (\"fourth\";\"fifth\";\"octave\";\"whole string\")!(1%4%3),(1%1.5),(1%2),1.0")
            , ("Each harmonic over the one below: octave, fifth, fourth, and smaller", "{(1_x)%-1_x} 1+til 8")
            , ("A string's sound: the harmonics, each quieter than the last, and their sum", "waves {((sin x);(sin 2*x)%2;(sin 3*x)%3;(sin 4*x)%4;(sin x)+((sin 2*x)%2)+((sin 3*x)%3)+(sin 4*x)%4)} 6.2832*(til 400)%200")
            , ("A note with its fifth (steady) and with a near neighbour (it swells and fades)", "waves {((sin x)+sin 1.5*x;(sin x)+sin 1.06*x)} 6.2832*(til 1200)%40")
            , ("The octave as a circle: the major scale built from seven stacked fifths", "circle (\"C\";\"D\";\"E\";\"F\";\"G\";\"A\";\"B\")!{asc x-_x} 2 xlog 1.5 xexp -1+til 7")
            , ("Twelve fifths round the circle: the thirteenth note lands just past the first, by the comma", "circle {x-_x} 2 xlog 1.5 xexp til 13")
            , ("How far each note of that scale sits from a piano's equal steps, in cents", "(\"C\";\"D\";\"E\";\"F\";\"G\";\"A\";\"B\")!(1200*{asc x-_x} 2 xlog 1.5 xexp -1+til 7)-100*0 2 4 5 7 9 11")
            , ("The comma itself, in cents", "1200*2 xlog (1.5 xexp 12)%2 xexp 7")
            , ("The Lambdoma: every ratio of the first eight harmonics, across over down", "grid {n: 1+til x; {n%x}'n} 8")
            , ("The Lambdoma as notes: equal shades are the same note in different octaves", "grid {n: 1+til x; {v: 2 xlog n%x; v-_v}'n} 8")
            , ("Ratios built from 3 and 5, placed round the octave", "circle {x-_x} 2 xlog ,/{x*5 xexp til 3}'3 xexp til 4")
            , ("The same idea in a week of bid requests: a daily wave, a weekly wave, and their sum", "waves {((30*sin 6.2832*x%24);(15*sin 6.2832*x%168);100+(30*sin 6.2832*x%24)+15*sin 6.2832*x%168)} til 168")
            ]
        )
    ]

-- | The opening of a well-known course on learning: a line, and how wrong it is.
learnerLine, learnerLoss, pavSource :: Text
learnerLine = "line: {[x] {[th] (x*th@0)+th@1}}"
learnerLoss =
    T.intercalate
        "\n"
        [ learnerLine
        , "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "obj: (l2 line)[2 1 4 3.0;1.8 1.2 4.2 3.3]"
        ]
pavSource = "pav: {[y;w] n: count y; means: {[g] e: (where g<>next g),n-1; (deltas (sums y*w)@e)%deltas (sums w)@e}; merge: {[g] m: means g; v: where (1_m)<-1_m; ?[0=count v;{g};{g-g>first v}] 0}; g: merge/ til n; (means g)@g}"

adExamples :: [(Text, Text)]
adExamples =
    [ ("Win rate against the bid, in 50-cent steps", "select rate: avg won by bid: 0.5*_bid%0.5 from auctions")
    , ("Where winning prices cluster: banner auctions in 25-cent steps", "select n: count minwin by price: 0.25*_minwin%0.25 from auctions where format=\"banner\"")
    , ("Click rate for every site, device and exchange with enough wins", "20#\"ctr\" xdesc select from (select ctr: (sum clicked)%sum won, wins: sum won by site, device, exchange from auctions) where wins>300")
    , ("What the store does for a query", "explain select avg bid by exchange from auctions where date=2026.01.05, won")
    ]

consoleView :: Text -> [Text] -> M.Map (Int, Int) Bool -> M.Map Int Progress -> [Text] -> Html ()
consoleView prefill history guideProgress progress stored = do
    UI.pageHead
        "Console"
        "Ask the data"
        "Type an expression and it answers as you type; Run keeps the answer. Every line is a conversation with the data."
        $ do
            a_ (UI.viewLinkAttrs "/explore" <> [class_ UI.btnSecondaryClass]) "Explore experiments →"
            a_ (UI.viewLinkAttrs "/start" <> [class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)]) "Quick start"
    form_ [hx "post" "/eval", hx "target" "#result", hx "swap" "innerHTML", class_ "console-panel console-form"] $ do
        div_ [class_ "console-panel-head"] $ do
            label_ [for_ "expr", class_ "text-xs font-medium text-gray-500"] "Expression"
            div_ [class_ "ml-auto flex flex-wrap items-center gap-2 text-xs"] $ do
                a_
                    [ href_ (consoleLink prefill)
                    , attr "data-share" ""
                    , title_ "Copy a link that opens the console with this line"
                    , class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)
                    ]
                    "Copy link"
                button_
                    [ type_ "button"
                    , attr "data-download" ""
                    , title_ "Save these lines as a script file, one statement a line"
                    , class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)
                    ]
                    "Download as script"
        textarea_
            [ id_ "expr"
            , name_ "expr"
            , rows_ (T.pack (show (max 3 (length (T.lines prefill)))))
            , class_ "console-input bg-white border border-gray-300 rounded-lg p-3"
            , placeholder_ "select avg price by sym from trades"
            , autofocus_
            , spellcheck_ "false"
            , attr "aria-label" "Expression"
            ]
            (toHtml prefill)
        div_ [class_ "mt-2 flex flex-wrap items-center gap-x-3 gap-y-1"] $ do
            button_ [type_ "submit", class_ (UI.btnPrimaryClass <> " run-btn")] "Run"
            span_ [class_ "text-xs text-gray-500"] $ do
                kbd_ "⌘"
                " or "
                kbd_ "Ctrl"
                " + "
                kbd_ "Enter"
                " runs it. It reads right to left: "
                code_ [class_ "mono"] "2*3+4"
                " is 14."
            a_
                ( UI.viewLinkAttrs "/guide"
                    <> [class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass <> " ml-auto")]
                )
                "New here? Try the Guide →"
    div_ [class_ "console-grid"] $ do
        section_ [class_ "result-hud", attr "aria-label" "Console result"] $ do
            div_ [class_ "hud-head"] $ do
                span_ [class_ "hud-title"] "Result"
                span_ [class_ "hud-meta"] "answers as you type · Run keeps it"
                div_ [class_ "hud-controls"] $ do
                    button_
                        [ type_ "button"
                        , attr "aria-pressed" "false"
                        , attr "aria-label" "Focus result"
                        , attr "data-result-focus" ""
                        , class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)
                        ]
                        "Focus"
                    button_
                        [ type_ "button"
                        , attr "aria-pressed" "false"
                        , attr "aria-label" "Compact table rows"
                        , attr "data-result-density" ""
                        , class_ (UI.btnGhostClass <> " " <> UI.btnSmallClass)
                        ]
                        "Compact"
            div_ [id_ "result", class_ "hud-body"] $
                if null history && T.null (T.strip prefill)
                    then emptyState guideProgress progress stored
                    else UI.card (p_ [class_ "text-sm text-gray-500"] "Results appear here. Run something of your own, or pick an example from the side panels.")
        -- The side column keeps the reference and examples one compact panel
        -- high each, and every panel is visible so nothing is hidden behind
        -- a click to discover that it exists.
        aside_ [class_ "side-dock", attr "aria-label" "Console tools"] $ do
            section_ [id_ "panel-examples", class_ "dock-panel", attr "aria-label" "Examples"] examplesPanel
            section_ [id_ "panel-history", class_ "dock-panel", attr "aria-label" "History"] (historyPanel False history)
            section_ [id_ "panel-glyphs", class_ "dock-panel", attr "aria-label" "Glyphs"] glyphsPanel
            section_ [id_ "panel-words", class_ "dock-panel", attr "aria-label" "Words"] wordPanel

{- | One group, and one example inside it, at a time. Every subject is
visible as a chip so the catalogue can be browsed without opening a picker;
the full list rides along as data for the chips and arrow buttons, and the
active example itself is a normal @data-expr@ button that fills and runs
the console exactly like every other example.
-}
examplesPanel :: Html ()
examplesPanel =
    div_
        [ id_ "examples"
        , class_ "dock-card gw-panel"
        , attr "data-example-group" "0"
        , attr "data-example-index" "0"
        ]
        $ do
            div_ [class_ "gw-panel-head"] $ do
                h2_ [class_ "gw-section-title"] "Examples"
                span_
                    [ class_ "gw-section-meta tabular-nums"
                    , attr "data-example-count" ""
                    , attr "aria-live" "polite"
                    ]
                    (toHtml ("1 / " <> T.pack (show (length firstEntries))))
            p_ [class_ "gw-panel-note"] $
                toHtml
                    ( T.pack (show (length examples))
                        <> " subjects · "
                        <> T.pack (show totalExamples)
                        <> " runnable lines. Pick a subject, then click the active line to run it."
                    )
            div_
                [ id_ "example-group"
                , class_ "gw-chip-row"
                , attr "role" "group"
                , attr "aria-label" "Example subjects"
                ]
                $ forM_ (zip [0 :: Int ..] examples)
                $ \(i, (group, _)) ->
                    button_
                        [ type_ "button"
                        , attr "data-example-group-pick" (T.pack (show i))
                        , attr "aria-pressed" (if i == 0 then "true" else "false")
                        , class_ "gw-chip"
                        , title_ ("Show the " <> group <> " examples")
                        ]
                        (toHtml group)
            div_ [class_ "mt-2"] $ do
                button_
                    [ type_ "button"
                    , id_ "example-run"
                    , attr "data-expr" firstSrc
                    , title_ firstSrc
                    , attr "aria-label" ("Run example: " <> firstLabel)
                    , class_ "example-item example-active"
                    ]
                    $ do
                        span_ [class_ "example-label text-sm font-medium text-gray-800"] (toHtml firstLabel)
                        span_ [class_ "example-code mono text-xs"] (toHtml firstSrc)
                div_ [class_ "mt-2 flex items-center gap-2"] $ do
                    let prevAttrs =
                            [ type_ "button"
                            , class_ "example-step"
                            , attr "data-example-step" "-1"
                            , attr "aria-label" "Previous example"
                            , attr "disabled" "disabled"
                            ]
                        nextAttrs =
                            [ type_ "button"
                            , class_ "example-step"
                            , attr "data-example-step" "1"
                            , attr "aria-label" "Next example"
                            ]
                                <> [attr "disabled" "disabled" | length firstEntries <= 1]
                    button_ prevAttrs "←"
                    span_ [class_ "text-xs text-gray-500", attr "data-example-group-label" ""] (toHtml firstGroup)
                    span_ [class_ "ml-auto text-xs text-gray-400"] "click to run"
                    button_ nextAttrs "→"
            script_ [id_ "examples-data", type_ "application/json"] examplesDataJson
  where
    (firstGroup, firstEntries) = case examples of
        (g : _) -> g
        [] -> ("", [])
    (firstLabel, firstSrc) = case firstEntries of
        (e : _) -> e
        [] -> ("", "")
    totalExamples = sum (map (length . snd) examples)

-- | The full example catalogue, safe to put inside a script element.
examplesDataJson :: Text
examplesDataJson =
    T.replace "<" "\\u003c" . TL.toStrict . TLE.decodeUtf8 $ A.encode examples

glyphsPanel :: Html ()
glyphsPanel =
    div_ [id_ "glyphs", class_ "dock-card gw-panel"] $ do
        UI.panelHead "Glyphs" (T.pack (show (length glyphs)) <> " symbols")
        p_ [class_ "gw-panel-note"] "What each symbol means alone and between two things."
        div_ [class_ "dock-scroll"] $
            table_ [class_ "glyph-table text-sm min-w-full"] $ do
                thead_ $ tr_ $ do
                    th_ [class_ "text-left font-medium text-gray-500"] ""
                    th_ [class_ "text-left font-medium text-gray-500"] "alone"
                    th_ [class_ "text-left font-medium text-gray-500"] "between"
                tbody_ $ forM_ glyphs $ \(g, alone, between) -> tr_ $ do
                    td_ [class_ "mono pr-3"] (toHtml g)
                    td_ [class_ "text-gray-700 pr-3"] (toHtml alone)
                    td_ [class_ "text-gray-700"] (toHtml between)
        p_ [class_ "text-xs text-gray-500 mt-2"] $ do
            "Adverbs follow a verb: "
            code_ [class_ "mono"] "+/"
            " reduce, "
            code_ [class_ "mono"] "+\\"
            " scan, "
            code_ [class_ "mono"] "f'"
            " each."

{- | The room's map: the routes from first contact — learn the language
(Guide), practise (Learn), play with the ideas (Explore), use it on a book
(Books) — each with its one-line promise, current progress from the
existing tables when there is any, and the next step. A second row makes
the remaining reference surfaces visible too. Shown on the console's empty
state and on Quick start.
-}
waysIn :: M.Map (Int, Int) Bool -> M.Map Int Progress -> [Text] -> Html ()
waysIn guideSolved puzzleProgress stored =
    section_
        [ class_ "mt-4 rounded-lg border border-gray-200 p-4"
        , attr "data-room-map" ""
        , attr "aria-label" "Ways into the room"
        ]
        $ do
            p_ [class_ "text-sm font-medium text-gray-700"] "Ways in"
            div_ [class_ "mt-2 grid gap-2 md:grid-cols-2"] $ do
                wayIn
                    "Learn the language"
                    "Guide"
                    guideStatus
                    "Take the Guide: a primer you type into, one small checked idea per frame."
                    guideHref
                    guideAction
                wayIn
                    "Practise"
                    "Learn"
                    learnStatus
                    "Practise with the Learn puzzles: any expression that gives the target passes, whatever its form."
                    nextLearnHref
                    learnAction
                wayIn
                    "Explore and play"
                    "Explore"
                    (T.pack (show (length experiments)) <> " experiments · worksheet")
                    "Move a knob on a working line and keep three what-ifs side by side in the worksheet."
                    "/explore"
                    "Open the experiment shelf →"
                wayIn
                    "Use it on a book"
                    "Books"
                    booksStatus
                    "Read The Little Learner or Dive into Deep Learning beside checked companion lines."
                    "/books"
                    "Open the chapter map →"
            p_ [class_ "mt-4 text-xs font-semibold uppercase tracking-wide text-gray-500"] "More in the room"
            div_ [class_ "mt-2 gw-tool-grid"] $ do
                UI.toolCard "Reference" "Primer" "Every rule of the language on one screen, with runnable examples." "/primer"
                UI.toolCard "Reference" "Recursion" "Recursion habits from SICP and The Little Schemer, side by side." "/recursion"
                UI.toolCard "Data" "Tables" "What is stored, its columns, and a query to start from." "/tables"
  where
    tshow :: (Show a) => a -> Text
    tshow = T.pack . show

    wayIn :: Text -> Text -> Text -> Text -> Text -> Text -> Html ()
    wayIn title tag status promise href action =
        div_ [class_ "gw-way"] $ do
            div_ [class_ "flex flex-wrap items-baseline gap-x-2"] $ do
                h3_ [class_ "text-sm font-medium text-gray-900"] (toHtml title)
                span_ [class_ "text-xs text-gray-500"] (toHtml tag)
                unless (T.null status) $
                    span_ [class_ "ml-auto text-xs text-gray-500 tabular-nums"] (toHtml status)
            p_ [class_ "text-xs text-gray-700 mt-1"] (toHtml promise)
            a_
                ( UI.viewLinkAttrs href
                    <> [class_ "inline-block mt-1 text-sm text-accent-600 hover:text-accent-700 hover:underline"]
                )
                (toHtml action)

    guideTotal = length [() | l <- lessons, f <- leFrames l, isJust (frExpected f)]
    guideSolvedCount =
        length
            [ ()
            | l <- lessons
            , f <- leFrames l
            , isJust (frExpected f)
            , M.lookup (leNo l, frNo f) guideSolved == Just True
            ]
    guideStatus = tshow guideSolvedCount <> " of " <> tshow guideTotal <> " checked"
    (guideHref, guideAction) = case firstUnsolved guideSolved of
        Just (l, f) ->
            ( frameHref l f
            , (if guideSolvedCount == 0 then "Start with " else "Pick up at ")
                <> "Lesson "
                <> tshow (leNo l)
                <> ", frame "
                <> tshow (frNo f)
                <> ": "
                <> frTitle f
                <> " →"
            )
        Nothing -> ("/guide", "All " <> tshow guideTotal <> " checked — revisit the Guide →")

    puzzleTotal = length puzzles
    puzzleSolvedCount = length [() | p <- puzzles, solvedP p]
    solvedP p = maybe False prSolved (M.lookup (pzId p) puzzleProgress)
    learnStatus = tshow puzzleSolvedCount <> " of " <> tshow puzzleTotal <> " solved"
    nextPuzzle =
        listToMaybe
            [ p
            | p <- puzzles
            , not (solvedP p)
            , isOpen puzzleProgress p
            , all (`elem` stored) (chapterNeeds (pzChapter p))
            ]
    (nextLearnHref, learnAction) = case nextPuzzle of
        Just p ->
            ( "/learn/" <> tshow (pzId p)
            , (if puzzleSolvedCount == 0 then "Start with " else "Continue with ")
                <> "puzzle "
                <> tshow (pzId p)
                <> ": "
                <> pzTitle p
                <> " →"
            )
        Nothing
            | puzzleSolvedCount == puzzleTotal -> ("/learn", "All " <> tshow puzzleTotal <> " solved — open the chapters →")
            | otherwise -> ("/learn", "Open the chapters →")

    booksStatus =
        tshow (length chapterMap)
            <> " books · "
            <> tshow (sum (map (length . snd) chapterMap))
            <> " chapters"

{- | The invitation a fresh console shows in place of an empty result panel:
two first steps, each one click, then the room's map. Once something has
run, the plain placeholder comes back — the invitation is for first contact
only.
-}
emptyState :: M.Map (Int, Int) Bool -> M.Map Int Progress -> [Text] -> Html ()
emptyState guideProgress progress stored =
    UI.card $ do
        p_ [class_ "text-sm text-gray-500"] "Results appear here."
        p_ [class_ "text-sm text-gray-700 mt-3 font-medium"] "First steps:"
        ol_ [class_ "mt-2 ml-5 text-sm text-gray-700 list-decimal space-y-2"] $ do
            li_ $ do
                "It reads right to left: "
                starter "2*3+4"
            li_ $ do
                "One verb, a whole list at once: "
                starter "1 2 3+10"
        waysIn guideProgress progress stored
  where
    starter :: Text -> Html ()
    starter src =
        button_
            [ type_ "button"
            , attr "data-expr" src
            , title_ src
            , class_ "mono mx-1 rounded border border-gray-200 px-1.5 py-0.5 text-xs text-gray-700 hover:border-accent-500 hover:text-accent-600"
            ]
            (toHtml src)

{- | What was run, newest first. With the flag set it replaces the panel
already on the page (an htmx out-of-band swap). The panel is always visible
in the side stack; its count makes an empty history distinguishable at a
glance.
-}
historyPanel :: Bool -> [Text] -> Html ()
historyPanel oob history =
    div_
        ([id_ "history", class_ "dock-card gw-panel"] <> [hx "swap-oob" "true" | oob])
        $ do
            UI.panelHead "History" (if null history then "empty" else T.pack (show (length history)) <> " runs")
            when (null history) $
                p_ [class_ "gw-panel-note"] "Nothing run yet. Lines you run collect here, ready to click again."
            div_ [class_ "history-list"] $
                forM_ history $ \src ->
                    button_ [type_ "button", attr "data-expr" src, title_ src, class_ "history-item mono text-sm py-1 text-gray-700 hover:text-accent-600"] (toHtml src)

-- Learn ---------------------------------------------------------------------

pill :: Text -> Text -> Html ()
pill colours = span_ [class_ ("inline-flex rounded px-2 text-xs font-medium " <> colours)] . toHtml

-- | What to run when a chapter's tables are missing.
missingCard :: [Text] -> Html ()
missingCard missing =
    UI.card $ do
        p_ [class_ "text-sm text-gray-700"] $ do
            "This chapter reads "
            code_ [class_ "mono"] (toHtml (T.intercalate ", " missing))
            ", which is not in the database yet."
        p_ [class_ "text-sm text-gray-700 mt-2"] $
            if "titles" `elem` missing
                then do
                    "Run "
                    code_ [class_ "mono"] "just fetch-movies"
                    " to download the public movie files and unlock it."
                else do
                    "Run "
                    code_ [class_ "mono"] "just reset-data"
                    " to restore the sample data."

-- | The query string that carries teacher mode across Learn links.
teacherSuffix :: Bool -> Text
teacherSuffix True = "?teacher=1"
teacherSuffix False = ""

learnHref :: Bool -> Text
learnHref teacher = "/learn" <> teacherSuffix teacher

-- | A practice link carrying its concept, seed and teacher mode.
practiceHref :: Bool -> Text -> Int -> Text
practiceHref teacher concept seed =
    "/learn/practice?concept=" <> concept <> "&seed=" <> T.pack (show seed) <> teacherParam
  where
    teacherParam = if teacher then "&teacher=1" else ""

-- | The first practice concept, used when the page is opened with no choice.
defaultPracticeConcept :: Text
defaultPracticeConcept = maybe "" fst (listToMaybe practiceConcepts)

-- | A link that switches teacher mode on or off, keeping the current page.
teacherToggle :: Bool -> Text -> Html ()
teacherToggle teacher basePath =
    div_ [class_ "flex items-center gap-3 text-sm"] $ do
        if teacher
            then do
                span_ [class_ "inline-flex rounded px-2 text-xs font-medium bg-accent-50 text-accent-700"] "Teacher mode: on"
                span_ [class_ "text-xs text-gray-500"] "Answers are held back until you ask."
                a_ [href_ basePath, hx "get" basePath, hx "target" "#view", hx "push-url" "true", class_ "text-xs text-gray-500 hover:text-gray-900 hover:underline"] "Turn off"
            else
                a_ [href_ (basePath <> teacherSuffix True), hx "get" (basePath <> teacherSuffix True), hx "target" "#view", hx "push-url" "true", title_ "Hold the answer back on misses; reveal it only when you ask.", class_ "text-xs text-gray-500 hover:text-gray-900 hover:underline"] "Teacher mode: off"

-- | Every chapter with its puzzles and how far the player has got.
learnView :: Bool -> M.Map Int Progress -> [Text] -> Html ()
learnView teacher progress stored = do
    div_ [class_ "flex flex-wrap items-center gap-4 mb-6"] $ do
        p_ [class_ "text-sm text-gray-700"] "Each puzzle asks for a value. Any expression that gives it passes. Chapters are independent; start wherever you like."
        div_ [class_ "ml-auto flex items-center gap-4"] $ do
            a_
                ( UI.viewLinkAttrs (practiceHref teacher defaultPracticeConcept 1)
                    <> [class_ (UI.btnSecondaryClass <> " " <> UI.btnSmallClass)]
                )
                "Practice variations"
            teacherToggle teacher "/learn"
            form_
                [ hx "post" "/learn/reset"
                , hx "target" "#view"
                , hx "swap" "innerHTML"
                , title_ "Forgets which puzzles you have solved. Sample tables, Guide progress and worksheets are untouched."
                ]
                $ do
                    when teacher (input_ [type_ "hidden", name_ "teacher", value_ "1"])
                    button_ [type_ "submit", class_ (UI.btnDangerClass <> " " <> UI.btnSmallClass)] "Reset progress"
    forM_ chapters $ \chapter -> do
        let mine = filter ((== chapter) . pzChapter) puzzles
            done = length (filter (\p -> maybe False prSolved (M.lookup (pzId p) progress)) mine)
            missing = filter (`notElem` stored) (chapterNeeds chapter)
        div_ [class_ "mb-8"] $ do
            div_ [class_ "flex items-center mb-1"] $ do
                h2_ [class_ "text-lg font-light text-gray-500"] (toHtml (chapterTitle chapter))
                span_ [class_ "ml-3 text-xs text-gray-500 tabular-nums"] (toHtml (T.pack (show done) <> " of " <> T.pack (show (length mine)) <> " solved"))
            p_ [class_ "text-sm text-gray-500 mb-3"] (toHtml (chapterBlurb chapter))
            if not (null missing)
                then missingCard missing
                else div_ [class_ "card-grid"] $ forM_ mine $ \p -> do
                    let solved = maybe False prSolved (M.lookup (pzId p) progress)
                        open = isOpen progress p
                        href = "/learn/" <> T.pack (show (pzId p)) <> teacherSuffix teacher
                        inside = do
                            div_ [class_ "flex items-center"] $ do
                                span_ [class_ "text-xs text-gray-500 tabular-nums"] (toHtml (T.pack (show (pzId p))))
                                span_ [class_ "ml-auto"] $
                                    if
                                        | solved -> pill "bg-good-50 text-good-900" "Solved"
                                        | open -> pill "bg-accent-50 text-accent-700" "Open"
                                        | otherwise -> pill "bg-gray-100 text-gray-500" "Locked"
                            p_ [class_ ("mt-1 text-sm font-medium " <> (if open then "text-gray-900" else "text-gray-500"))] (toHtml (pzTitle p))
                    if open
                        then a_ [href_ href, hx "get" href, hx "target" "#view", hx "push-url" "true", class_ "gw-card block hover:bg-accent-50"] inside
                        else div_ [class_ "gw-card"] inside

-- | One puzzle: what is asked, the data, the target, and where to answer.
puzzleView :: Bool -> Puzzle -> Progress -> Either EvalError Value -> Html ()
puzzleView teacher p progress target = do
    let base = "/learn/" <> T.pack (show (pzId p))
        back = learnHref teacher
    a_ [href_ back, hx "get" back, hx "target" "#view", hx "push-url" "true", class_ "text-sm text-gray-500 hover:text-gray-900"] (toHtml ("← " <> chapterTitle (pzChapter p)))
    h2_ [class_ "text-xl font-medium text-gray-900 mt-2"] (toHtml (T.pack (show (pzId p)) <> ". " <> pzTitle p))
    p_ [class_ "text-sm text-gray-700 mt-2 mb-4"] (toHtml (pzText p))
    div_ [class_ "mb-4"] (teacherToggle teacher base)
    div_ [class_ "console-grid"] $ do
        div_ $ do
            unless (null (pzSetup p)) $
                div_ [class_ "mb-4"] $
                    UI.card $ do
                        UI.sectionTitle "Given"
                        forM_ (pzSetup p) (p_ [class_ "mono text-sm"] . toHtml)
            form_ [hx "post" (base <> "/check"), hx "target" "#puzzle-result", hx "swap" "innerHTML"] $ do
                when teacher (input_ [type_ "hidden", name_ "teacher", value_ "1"])
                textarea_ [id_ "answer", name_ "expr", rows_ "2", class_ "console-input bg-white border border-gray-300 rounded-lg p-3", autofocus_, spellcheck_ "false", attr "aria-label" "Your answer"] ""
                div_ [class_ "mt-2 flex items-center"] $ do
                    button_ [type_ "submit", class_ UI.btnPrimaryClass] "Check"
                    button_ [type_ "button", hx "post" (base <> "/hint"), hx "target" "#hint", hx "swap" "innerHTML", class_ "ml-3 text-sm text-gray-500 hover:text-gray-900 hover:underline"] "Hint"
                    when teacher $
                        button_ [type_ "button", hx "post" (base <> "/reveal"), hx "target" "#puzzle-result", hx "swap" "innerHTML", class_ "ml-3 text-sm text-gray-500 hover:text-gray-900 hover:underline"] "Reveal answer"
                    when (prSolved progress) (span_ [class_ "ml-auto"] (pill "bg-good-50 text-good-900" "Solved before"))
            div_ [id_ "hint", class_ "mt-3"] mempty
            div_ [id_ "puzzle-result", class_ "mt-4"] mempty
        div_ $
            UI.card $ do
                UI.sectionTitle "Target"
                either (renderErrorCard "") valueHtml target

{- | A seeded practice variation: concept chips, the visible seed and its
controls, the generated prompt, its target and an answer form. Ungraded;
nothing here reads or writes progress.
-}
practiceView :: Bool -> Practice -> Either EvalError Value -> Html ()
practiceView teacher p target = do
    let seed = prcSeed p
        concept = prcConcept p
        seedText = T.pack (show seed)
        back = learnHref teacher
        nextHref = practiceHref teacher concept (nextPracticeSeed seed)
    a_ [href_ back, hx "get" back, hx "target" "#view", hx "push-url" "true", class_ "text-sm text-gray-500 hover:text-gray-900"] "← Back to Learn"
    UI.pageHead
        "Practice"
        (prcTitle p)
        (prcPrompt p)
        ( a_
            ( UI.viewLinkAttrs nextHref
                <> [class_ (UI.btnPrimaryClass <> " " <> UI.btnSmallClass), attr "data-practice-next" ""]
            )
            "New variation →"
        )
    div_ [class_ "flex flex-wrap items-center gap-2 mb-4"] $ do
        span_ [class_ "text-xs font-medium uppercase tracking-wide text-gray-500"] "Concept"
        forM_ practiceConcepts $ \(slug, title) -> do
            let active = slug == concept
                classes =
                    if active
                        then UI.btnPrimaryClass <> " " <> UI.btnSmallClass
                        else UI.btnSecondaryClass <> " " <> UI.btnSmallClass
            a_
                ( UI.viewLinkAttrs (practiceHref teacher slug seed)
                    <> [class_ classes, attr "data-practice-concept" slug]
                )
                (toHtml title)
    div_ [class_ "flex flex-wrap items-end gap-4 mb-4"] $ do
        div_ [class_ "flex items-center gap-2"] $ do
            span_ [class_ "text-xs font-medium uppercase tracking-wide text-gray-500"] "Seed"
            span_ [class_ "mono text-sm tabular-nums", attr "data-practice-seed" seedText] (toHtml seedText)
        form_
            [ method_ "get"
            , action_ "/learn/practice"
            , hx "get" "/learn/practice"
            , hx "target" "#view"
            , hx "push-url" "true"
            , class_ "flex items-center gap-2"
            ]
            $ do
                input_ [type_ "hidden", name_ "concept", value_ concept]
                when teacher (input_ [type_ "hidden", name_ "teacher", value_ "1"])
                input_ [type_ "number", name_ "seed", value_ seedText, class_ "bg-white border border-gray-300 rounded-lg px-2 py-1 text-sm mono w-28", attr "aria-label" "Seed"]
                button_ [type_ "submit", class_ (UI.btnSecondaryClass <> " " <> UI.btnSmallClass)] "Go to seed"
    p_ [class_ "text-xs text-gray-500 mb-6"] "Practice is ungraded. Checking an answer never changes your puzzle, Guide or worksheet progress, and nothing is saved."
    div_ [class_ "console-grid"] $ do
        div_ $ do
            unless (null (prcSetup p)) $
                div_ [class_ "mb-4"] $
                    UI.card $ do
                        UI.sectionTitle "Given"
                        forM_ (prcSetup p) (p_ [class_ "mono text-sm"] . toHtml)
            form_ [hx "post" "/learn/practice/check", hx "target" "#practice-result", hx "swap" "innerHTML"] $ do
                input_ [type_ "hidden", name_ "concept", value_ concept]
                input_ [type_ "hidden", name_ "seed", value_ seedText]
                when teacher (input_ [type_ "hidden", name_ "teacher", value_ "1"])
                textarea_ [id_ "answer", name_ "expr", rows_ "2", class_ "console-input bg-white border border-gray-300 rounded-lg p-3", autofocus_, spellcheck_ "false", attr "aria-label" "Your answer"] ""
                div_ [class_ "mt-2 flex items-center"] $ do
                    button_ [type_ "submit", class_ UI.btnPrimaryClass] "Check"
                    details_ [class_ "ml-3 text-sm text-gray-500"] $ do
                        summary_ [class_ "hover:text-gray-900"] "Hint"
                        p_ [class_ "mt-2 text-sm text-gray-700"] (toHtml (prcHint p))
            div_ [id_ "practice-result", class_ "mt-4"] mempty
        div_ $
            UI.card $ do
                UI.sectionTitle "Target"
                either (renderErrorCard "") valueHtml target

{- | The answer to a practice check: solved (not recorded), wrong (both
values), or a failure rendered by the usual error card.
-}
practiceCheckCard :: Bool -> Practice -> Text -> CheckResult -> Html ()
practiceCheckCard teacher p src = \case
    Solved _ ->
        div_ [class_ "bg-good-50 rounded-lg p-4"] $ do
            p_ [class_ "text-sm font-medium text-good-900"] "Solved."
            p_ [class_ "text-sm text-good-900 mt-1"] "Notes are not recorded — practice never changes your progress."
            let href = practiceHref teacher (prcConcept p) (nextPracticeSeed (prcSeed p))
            a_ (UI.viewLinkAttrs href <> [class_ "inline-block mt-2 text-sm text-good-900 hover:underline"]) "Try another seed →"
    Wrong mine target -> do
        p_ [class_ "text-sm text-gray-700 mb-2"] "Not yet — any expression that gives the target passes."
        div_ [class_ "card-grid"] $ do
            UI.card (UI.sectionTitle "You got" >> valueHtml mine)
            UI.card (UI.sectionTitle "Target" >> valueHtml target)
    Failed e -> renderErrorCard src e

-- | The chapter's bow: the words it used and an ungraded line to vary.
recapCard :: Chapter -> Html ()
recapCard chapter = div_ [class_ "bg-good-50 rounded-lg p-4"] $ do
    p_ [class_ "text-sm font-medium text-good-900"] (toHtml ("Chapter complete: " <> chapterTitle chapter))
    p_ [class_ "mt-2 text-xs font-medium uppercase tracking-wide text-good-900"] "Words used"
    div_ [class_ "mt-1 flex flex-wrap gap-1"] $
        forM_ (chapterWords chapter) $ \w ->
            span_ [class_ "mono text-xs bg-white rounded px-1.5 py-0.5 text-gray-700"] (toHtml w)
    p_ [class_ "mt-3 text-sm text-gray-700"] "Try your own variation in the console. It is ungraded and never changes your progress."
    a_
        [ href_ (consoleLink (chapterVariation chapter))
        , class_ "mono inline-block mt-1 text-sm text-good-900 hover:underline"
        ]
        (toHtml ("Try your own variation: " <> chapterVariation chapter <> " →"))

-- | The answer to a check: solved, wrong (with both values), or an error.
checkCard :: Bool -> Puzzle -> Progress -> Text -> CheckResult -> Html ()
checkCard teacher p progress src = \case
    Solved _ ->
        div_ [class_ "bg-good-50 rounded-lg p-4"] $ do
            p_ [class_ "text-sm font-medium text-good-900"] "Solved."
            case nextInChapter p of
                Just q -> do
                    let href = "/learn/" <> T.pack (show (pzId q)) <> teacherSuffix teacher
                    a_ [href_ href, hx "get" href, hx "target" "#view", hx "push-url" "true", class_ "text-sm text-good-900 hover:underline"] (toHtml ("Next: " <> pzTitle q <> " →"))
                Nothing -> do
                    recapCard (pzChapter p)
                    let back = learnHref teacher
                    a_ [href_ back, hx "get" back, hx "target" "#view", hx "push-url" "true", class_ "inline-block mt-3 text-sm text-good-900 hover:underline"] "Back to the chapters →"
    Wrong mine target -> do
        div_ [class_ "card-grid"] $ do
            UI.card (UI.sectionTitle "You got" >> valueHtml mine)
            UI.card (UI.sectionTitle "Target" >> valueHtml target)
        reveal
    Failed e -> renderErrorCard src e >> reveal
  where
    reveal =
        unless (prSolved progress) $ case prTries progress of
            tries
                | tries == 1 -> hintLevel "Hint" (pzHint p)
                | tries == 2 -> hintLevel "A stronger hint" (pzHint2 p)
                | tries >= 3 && not teacher ->
                    details_ [class_ "mt-3 text-sm text-gray-700"] $ do
                        summary_ [class_ "text-gray-500 hover:text-gray-900"] "Show an answer"
                        p_ [class_ "mono mt-2"] (toHtml (pzAnswer p))
                | otherwise -> mempty
    hintLevel :: Text -> Text -> Html ()
    hintLevel label text =
        div_ [class_ "mt-3 bg-note-50 rounded-lg p-3 text-sm text-note-900"] $ do
            span_ [class_ "font-medium"] (toHtml (label <> ": "))
            toHtml text

hintCard :: Puzzle -> Html ()
hintCard p =
    div_ [class_ "bg-note-50 rounded-lg p-3 text-sm text-note-900"] $ do
        span_ [class_ "font-medium"] "Hint: "
        toHtml (pzHint p)
        p_ [class_ "mt-1 text-xs text-note-900 opacity-80"] "Still stuck? Submit an answer and a more concrete hint appears."

-- | The reference answer, for the teacher's explicit Reveal answer button.
answerCard :: Puzzle -> Html ()
answerCard p =
    div_ [class_ "bg-note-50 rounded-lg p-4 text-sm text-note-900"] $ do
        p_ [class_ "font-medium mb-1"] "Answer"
        p_ [class_ "mono"] (toHtml (pzAnswer p))

-- Tables --------------------------------------------------------------------

data TableCard = TableCard {tcName :: Text, tcRows :: Int, tcColumns :: [(Text, ColType)]}

tablesView :: [TableCard] -> Html ()
tablesView cards = do
    p_ [class_ "text-sm text-gray-700 mb-6"] $ do
        "Tables kept in the database file. Make one from a query with "
        code_ [class_ "mono"] "t: select …"
        " then "
        code_ [class_ "mono"] "save t"
        "; read a file with "
        code_ [class_ "mono"] "load \"path.csv\""
        "."
    when (null cards) (UI.card (p_ [class_ "text-sm text-gray-500"] "No tables yet."))
    div_ [class_ "card-grid"] $ forM_ cards $ \tc ->
        UI.card $ do
            div_ [class_ "flex items-center"] $ do
                h2_ [class_ "mono text-lg font-medium text-gray-900"] (toHtml (tcName tc))
                span_ [class_ "ml-auto"] (pill "bg-muted-50 text-muted-500" (thousands (tcRows tc) <> " rows"))
            table_ [class_ "text-sm min-w-full mt-3"] $
                tbody_ $
                    forM_ (tcColumns tc) $ \(name, ty) -> tr_ $ do
                        td_ [class_ "mono text-gray-900 pr-3"] (toHtml name)
                        td_ [class_ "text-gray-500"] (toHtml (typeWord ty))
            let query = starter (tcName tc)
                href = "/console?expr=" <> T.replace " " "%20" (T.replace "\"" "%22" (T.replace "=" "%3D" (T.replace "," "%2C" query)))
            a_ [href_ href, class_ "inline-block mt-3 text-sm text-accent-600 hover:text-accent-700 hover:underline"] "Query it →"
  where
    typeWord = \case TInt -> "int" :: Text; TFloat -> "float"; TBool -> "boolean"; TText -> "text"; TDate -> "date"; TTime -> "time"
    starter name = case name of
        "titles" -> "select from titles where kind=\"movie\", year=1999"
        "trades" -> "select from trades where date=2026.01.05"
        "auctions" -> "select from auctions where date=2026.01.05"
        _ -> "select from " <> name

-- Quick start ---------------------------------------------------------------

{- | The program the quick start takes apart: a day's bidding report. It is
shown whole first, then a piece at a time.
-}
quickStartProgram :: [Text]
quickStartProgram =
    [ "/ a day's bidding report"
    , "day: select from auctions where date=2026.01.05"
    , "rate: {(sum x)%count x}"
    , "report: select wins: sum won, winrate: rate won, spend: (sum paid)%1000 by exchange from day"
    , "shade: {[t;cut] select kept: avg minwin<=(1-cut)*bid by exchange from t where won}"
    , "pick: {[scores;n] c: sums scores%sum scores; count'group {+/x>c}'rand[4;n]}"
    , "report"
    ]

-- | Each piece the page lets you try: the lines it needs first, then the line itself.
quickStartSnippets :: [([Text], Text)]
quickStartSnippets =
    [ ([], "count select from auctions where date=2026.01.05")
    , ([dayDef], "count day")
    , ([], "explain select from auctions where date=2026.01.05")
    , ([rateDef], "rate 1101b")
    , ([], "(sum 1 1 0 1)%count 1 1 0 1")
    , ([dayDef, rateDef, reportDef], "report")
    , ([dayDef, shadeDef], "shade[day;0.1]")
    , ([dayDef, shadeDef], "shade[day;0.25]")
    , ([], "sums 1 3 9%sum 1 3 9")
    , ([pickDef], "pick[1 3 9;1000]")
    , ([pickDef], "pick[5 5 1;1000]")
    ]
  where
    dayDef = quickStartProgram !! 1
    rateDef = quickStartProgram !! 2
    reportDef = quickStartProgram !! 3
    shadeDef = quickStartProgram !! 4
    pickDef = quickStartProgram !! 5

-- | A link that opens the console with this text in the input, ready to run.
consoleLink :: Text -> Text
consoleLink src = "/console?expr=" <> TE.decodeUtf8 (urlEncode True (TE.encodeUtf8 src))

-- | A piece of code with a link that opens it, with what it needs, in the console.
snippet :: Int -> Html ()
snippet i =
    let (needs, line) = quickStartSnippets !! i
     in div_ [class_ "snippet mt-2 mb-2"] $ do
            pre_ [class_ "mono text-sm"] (toHtml line)
            a_ [href_ (consoleLink (T.intercalate "\n" (needs <> [line]))), class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"] "Open in the console ↗"

-- | A note for readers who know another language.
aside :: Text -> Html () -> Html ()
aside from body =
    div_ [class_ "bg-muted-50 rounded p-3 text-sm text-gray-700 mt-2 mb-2"] $ do
        span_ [class_ "font-medium"] (toHtml (from <> ": "))
        body

quickStartView :: M.Map (Int, Int) Bool -> M.Map Int Progress -> [Text] -> Html ()
quickStartView guideProgress progress stored = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "Quick start"
    para "This page walks through one small program, slowly, a line at a time. You do not need to have programmed before. Every piece has a link that opens it in the console, so you can run it, see the answer, change a number and run it again. Nothing you do here can break anything: the data is made up, and `just reset-data` puts it back."
    para "The program is a day's bidding report. By the end you will have worked out, for one day of ad auctions: how often we won, what we spent, how many wins a lower bid would have kept, and how to pick things at random in proportion to a score."
    waysIn guideProgress progress stored

    part "First, what an auction is"
    para "When a web page or an app with space for an ad loads, the space is sold in an auction that takes a fraction of a second. An exchange runs the auction. Buyers like us each send a bid: a price we are willing to pay. The highest bid wins and pays what it bid. Prices are quoted for a thousand showings of an ad, so a bid of 4.00 means four dollars for a thousand."
    para "The table called `auctions` has a million rows. Each row is one auction we bid in. These are the columns this page uses:"
    table_ [class_ "text-sm mt-2"]
        $ tbody_
        $ forM_
            [ ("date", "the day of the auction")
            , ("exchange", "which exchange ran it")
            , ("bid", "what we offered, in dollars for a thousand showings")
            , ("minwin", "the least bid that would have won that auction")
            , ("won", "yes or no: did we win")
            , ("paid", "what we paid if we won; empty if we lost")
            ]
        $ \(name, meaning) -> tr_ $ do
            td_ [class_ "mono pr-3 py-1 text-gray-900"] name
            td_ [class_ "py-1 text-gray-700"] meaning

    part "Why this is worth learning here"
    para "Most of the numbers the business runs on are simple arithmetic over millions of rows like these: what share of auctions we win, what we spend, what a click costs, whether a lower bid would still have won. Asking one of these questions usually means writing a query in one tool, drawing the chart in another, and waiting for a job when the question is a what-if."
    para "Here the question is one line, the answer comes back in about a second with a chart beside it, and you can change the question and ask again straight away. A what-if is a function you call with a different number. That shortens the distance between having an idea about bidding and seeing whether the numbers support it. This is a proof of concept on made-up data, so treat that as the aim it is built to test, not as a measured result."

    part "The whole program"
    para "Here is all of it. Do not try to read it yet; the rest of the page takes it one line at a time."
    pre_ [class_ "mono text-sm bg-white rounded-lg shadow p-4 mt-2"] (toHtml (T.intercalate "\n" quickStartProgram))
    a_ [href_ (consoleLink (T.intercalate "\n" quickStartProgram)), class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"] "Open the whole program in the console ↗"
    para "Three things to notice. Each line is one instruction. A line beginning with `/` and a space is a note for people and is ignored. And most lines have the shape `name: something`, which means: work out the something and keep it under that name."

    part "Line 1: keep one day of the table"
    para "`select from auctions where date=2026.01.05` reads: from the auctions table, select the rows where the date is the 5th of January 2026. Putting `day:` in front keeps the result under the name `day`, so later lines can say `day` instead of repeating all that."
    para "Try the first link. `count` says how many rows there are; you should see 200000, a fifth of the table, because the table holds five days."
    snippet 0
    snippet 1
    para "One useful detail: a plain comparison like `date=2026.01.05` is done by the database while it reads the file, so the other four days are never loaded. Putting `explain` in front of a select shows who does what, without running it."
    snippet 2
    aside "If you know SQL" "where takes clauses separated by commas, and all of them must hold: a comma means AND. Writing select from with no column names gives every column."

    part "Line 2: make your own word"
    para "Curly brackets make a function: a recipe that takes something in and gives something back. Inside the brackets, `x` stands for whatever it is given. `rate: {(sum x)%count x}` keeps a recipe under the name `rate`."
    para "What the recipe does: `won` is a list of yes-or-no values, written 1 and 0. `sum` adds them up, which counts the yeses. `count` says how many values there are. `%` divides. So `rate` gives the share that are yes. Try it on four values, three of them yes; you should see 0.75."
    snippet 3
    para "The one rule that surprises everybody: an expression is worked out from right to left, and there is no multiplication-before-addition rule to remember. In `(sum x)%count x` the count on the right happens first. Run the next link, then click Steps under the result. It lists each piece in the order it was worked out, with its value."
    snippet 4
    aside "If you know Python" "{(sum x)%count x} is lambda x: sum(x)/len(x). There are no loops to write, because sum, count and % already work on a whole list at once."
    aside "Watch out" "A minus right after a word subtracts: exp -x works out exp minus x. To negate first, use the word neg: exp neg x. And there is no precedence: a*b,c works out a*(b,c), so put in parentheses when in doubt."

    part "Line 3: the report"
    para "A select can work out several things for each group. `by exchange` makes one group for each exchange. For each group this line works out three columns and names them: `wins` is how many auctions we won, `winrate` uses the word you just made, and `spend` adds up what we paid."
    snippet 5
    para "About `spend`: prices are for a thousand showings, so adding up `paid` and dividing by 1000 gives dollars. Auctions we lost have nothing in `paid`, and `sum` skips empty values."
    para "You now have the daily report most buying teams look at first, from three lines."
    aside "If you know SQL" "by is GROUP BY, and name: expression is expression AS name. A yes-or-no column such as won can be a where clause by itself."

    part "Line 4: a what-if, as a function you can call again"
    para "Here is a question worth money: of the auctions we won, how many would we still have won if we had bid a little less? Bidding less saves money on every win, but loses some auctions."
    para "`shade` is a function that takes two things, and this time they have names: `{[t;cut] …}` takes a table `t` and a fraction `cut`. For each auction we won, `minwin<=(1-cut)*bid` asks: is the least winning bid still no more than our reduced bid? The average of those yes-or-no answers is the share of wins we would keep."
    para "Call it with the table and a fraction in square brackets, separated by a semicolon. Try a 10% cut, then a 25% cut, and compare the two charts."
    snippet 6
    snippet 7
    para "This is the point of writing it as a function. The what-if is one short line you can read and check, and trying another number takes a second instead of another job run."

    part "Line 5: a function with more than one step"
    para "A buyer often has several candidates and a score for each, and picks among them at random so that better scores are picked more often, without the best one taking everything. `pick` does that. It needs two steps, and semicolons separate steps inside a function."
    para "Step one turns scores into running shares. For scores 1, 3 and 9 the total is 13, so the shares are 1/13, then (1+3)/13, then 13/13. Think of a line from 0 to 1 cut into three pieces, where a bigger score gets a longer piece."
    snippet 8
    para "Step two throws darts at that line. `rand[4;n]` gives n random numbers between 0 and 1. For each one, the function counts how many shares it is above, and that count says which piece it landed in. Then it counts how many darts landed in each piece. With scores 1, 3 and 9 you should see roughly 1, 3 and 9 parts in 13."
    snippet 9
    snippet 10
    para "The 4 inside `rand` is called the seed. The same seed always gives the same random numbers, so anyone can rerun this and get exactly the same answer. That matters when you are comparing two versions of a rule: any difference comes from the rule, not from luck. Change the 4 to see another run."
    aside "Skip for now" "The small function inside pick uses c, a name that belongs to pick. A function can see the names of the function that called it. That is all you need to know to read this one."

    part "What you just did"
    ul_ [class_ "text-sm text-gray-700 mt-2 ml-6 list-disc"] $ do
        li_ "Cut a million rows down to a day, and saw the database do the cutting."
        li_ "Made a word of your own and used it inside a report."
        li_ "Turned a pricing question into a function and asked it twice with different numbers."
        li_ "Simulated a random rule in a way that can be repeated exactly."

    part "How this helps the mathematical work"
    ul_ [class_ "text-sm text-gray-700 mt-2 ml-6 list-disc"] $ do
        li_ "Question, answer and chart are in one place, so checking an idea takes minutes."
        li_ "A rule is a line or two you can read aloud and review, which makes it easier to agree on what it does before it is built into the bidder."
        li_ "A simulation with a seed is evidence someone else can rerun."
        li_ "The same lines saved in a file run from a terminal with goodward run, so a check that proved useful can become a daily one."

    part "Where next"
    para "Learn teaches the same ideas one small puzzle at a time; the chapter called An ad exchange day continues from here, and the chapters on ciphers and on Pythagoras show the same few words doing quite different work. The Console page has a list of examples to run. Tables shows what is stored."
    p_ [class_ "text-sm text-gray-700 mt-2"] $ do
        "The "
        a_ [href_ "/primer", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "language and syntax primer"
        " lays out the grammar, how verbs and adverbs combine, and the corner cases worth knowing. The "
        a_ [href_ "/recursion", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "recursion guide"
        " translates loops and recursion from Scheme-shaped habits into Goodward's step-plus-adverb style. The "
        a_ [href_ "/guide", class_ "text-accent-600 hover:text-accent-700 hover:underline"] "Guide"
        " is the walkable primer, one frame at a time."
  where
    para :: Text -> Html ()
    para = p_ [class_ "text-sm text-gray-700 mt-2"] . rich
    part :: Text -> Html ()
    part = h3_ [class_ "text-lg font-light text-gray-500 mt-6"] . toHtml
    -- text with `code` between backticks
    rich :: Text -> Html ()
    rich t = sequence_ [if odd i then code_ [class_ "mono text-gray-900"] (toHtml piece) else toHtml piece | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)]

{- | One chapter of a book, as the parallel text: the book's chapter, the
file section that carries it, the lines that must be defined first, the line
itself (which opens in the console), and the value its own `=>` line
checks.
-}
data MapEntry = MapEntry
    { meChapter :: Text
    -- ^ the book's chapter, e.g. "3. The loss"
    , meFile :: Text
    -- ^ the companion file and section, e.g. "learner.txt §3"
    , meNeeds :: [Text]
    -- ^ definitions to run first, exactly as the file defines them
    , meLine :: Text
    -- ^ the line the console opens on
    , meExpected :: Text
    -- ^ the value the file's own `=>` line gives, as text
    }

{- | The chapter map: which companion file section carries each chapter of
each book, and a line from it that can be run in the console. The book's
chapter is the first field; the entry's file and section is checked against
the file's own headers and checks in WebSpec.
-}
chapterMap :: [(Text, [MapEntry])]
chapterMap =
    [ ("The Little Learner", littleLearnerMap)
    , ("Dive into Deep Learning", d2lMap)
    ]

littleLearnerMap :: [MapEntry]
littleLearnerMap =
    [ MapEntry "1. A line" "learner.txt §1" ["line: {[x] {[th] (x*th@0)+th@1}}"] "(line 7.3) 1.0 0.0" "7.3"
    , MapEntry "2. Lists of lists" "learner.txt §2" [] "shape ((1 2 3);(4 5 6))" "2 3"
    , MapEntry
        "3. The loss"
        "learner.txt §3"
        [ "line: {[x] {[th] (x*th@0)+th@1}}"
        , "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "lx: 2 1 4 3.0"
        , "ly: 1.8 1.2 4.2 3.3"
        , "obj: (l2 line)[lx;ly]"
        ]
        "obj 0 0.0"
        "33.21"
    , MapEntry
        "4. The slope"
        "learner.txt §4"
        [ "line: {[x] {[th] (x*th@0)+th@1}}"
        , "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "lx: 2 1 4 3.0"
        , "ly: 1.8 1.2 4.2 3.3"
        , "obj: (l2 line)[lx;ly]"
        ]
        "grad[obj;0 0.0]"
        "-63 -21.0"
    , MapEntry
        "5. Walking downhill"
        "learner.txt §5"
        [ "line: {[x] {[th] (x*th@0)+th@1}}"
        , "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "lx: 2 1 4 3.0"
        , "ly: 1.8 1.2 4.2 3.3"
        , "obj: (l2 line)[lx;ly]"
        , "revise: {[f;revs;th] f/[revs;th]}"
        , "descend: {[obj;th;alpha;revs] revise[{x-alpha*grad[obj;x]};revs;th]}"
        , "fit: descend[obj;0 0.0;0.01;1000]"
        ]
        "0.01>abs (fit@0)-1.05"
        "1b"
    , MapEntry
        "6. Curves"
        "learner.txt §6"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "revise: {[f;revs;th] f/[revs;th]}"
        , "descend: {[obj;th;alpha;revs] revise[{x-alpha*grad[obj;x]};revs;th]}"
        , "quad: {[x] {[th] ((th@0)*x*x)+((th@1)*x)+th@2}}"
        , "qx: -1 0 1 2 3.0"
        , "qy: 2.55 2.1 4.35 10.2 18.25"
        , "qfit: descend[(l2 quad)[qx;qy];0 0 0.0;0.001;1000]"
        ]
        "0.01>max abs qfit-1.479 0.993 2.055"
        "1b"
    , MapEntry
        "7. Planes"
        "learner.txt §7"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "revise: {[f;revs;th] f/[revs;th]}"
        , "descend: {[obj;th;alpha;revs] revise[{x-alpha*grad[obj;x]};revs;th]}"
        , "dot: {sum x*y}"
        , "plane: {[t] {[th] ({dot[x;th@0]}'t)+th@1}}"
        , "px: ((1 2.05);(1 3.0);(2 2.0);(2 3.91);(3 6.13);(4 8.09))"
        , "py: 13.99 15.99 18 22.4 30.2 37.94"
        , "pobj: (l2 plane)[px;py]"
        , "pfit: descend[pobj;(0 0.0;0.0);0.001;1000]"
        ]
        "(pobj pfit)<0.6"
        "1b"
    , MapEntry
        "8. Batches"
        "learner.txt §8"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "dot: {sum x*y}"
        , "plane: {[t] {[th] ({dot[x;th@0]}'t)+th@1}}"
        , "px: ((1 2.05);(1 3.0);(2 2.0);(2 3.91);(3 6.13);(4 8.09))"
        , "py: 13.99 15.99 18 22.4 30.2 37.94"
        , "pobj: (l2 plane)[px;py]"
        , "batchDescend: {[target;xs;ys;th;alpha;revs;size] n: count ys; one: {[st] i: floor n*rand[st@1;size]; ((st@0)-alpha*grad[(l2 target)[xs@i;ys@i];st@0];1+st@1)}; (one/[revs;(th;0)])@0}"
        , "bfit: batchDescend[plane;px;py;(0 0.0;0.0);0.001;4000;4]"
        ]
        "(pobj bfit)<0.5"
        "1b"
    , MapEntry
        "9. Momentum"
        "learner.txt §9"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "revise: {[f;revs;th] f/[revs;th]}"
        , "descend: {[obj;th;alpha;revs] revise[{x-alpha*grad[obj;x]};revs;th]}"
        , "dot: {sum x*y}"
        , "plane: {[t] {[th] ({dot[x;th@0]}'t)+th@1}}"
        , "px: ((1 2.05);(1 3.0);(2 2.0);(2 3.91);(3 6.13);(4 8.09))"
        , "py: 13.99 15.99 18 22.4 30.2 37.94"
        , "pobj: (l2 plane)[px;py]"
        , "pfit: descend[pobj;(0 0.0;0.0);0.001;1000]"
        , "velocityDescend: {[obj;th;alpha;mu;revs] one: {[st] v: (mu*st@1)-alpha*grad[obj;st@0]; ((st@0)+v;v)}; (one/[revs;(th;0.0*th)])@0}"
        , "vfit: velocityDescend[pobj;(0 0.0;0.0);0.001;0.9;300]"
        ]
        "(pobj vfit)<pobj pfit"
        "1b"
    , MapEntry
        "10. RMSProp"
        "learner.txt §10"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "dot: {sum x*y}"
        , "plane: {[t] {[th] ({dot[x;th@0]}'t)+th@1}}"
        , "px: ((1 2.05);(1 3.0);(2 2.0);(2 3.91);(3 6.13);(4 8.09))"
        , "py: 13.99 15.99 18 22.4 30.2 37.94"
        , "pobj: (l2 plane)[px;py]"
        , "rmsDescend: {[obj;th;alpha;beta;revs] one: {[st] g: grad[obj;st@0]; r: (beta*st@1)+(1-beta)*g*g; ((st@0)-(alpha*g)%1.0e-8+sqrt r;r)}; (one/[revs;(th;0.0*th)])@0}"
        , "rfit: rmsDescend[pobj;(0 0.0;0.0);0.01;0.9;1500]"
        ]
        "(pobj rfit)<0.5"
        "1b"
    , MapEntry
        "11. Adam"
        "learner.txt §11"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "dot: {sum x*y}"
        , "plane: {[t] {[th] ({dot[x;th@0]}'t)+th@1}}"
        , "px: ((1 2.05);(1 3.0);(2 2.0);(2 3.91);(3 6.13);(4 8.09))"
        , "py: 13.99 15.99 18 22.4 30.2 37.94"
        , "pobj: (l2 plane)[px;py]"
        , "adamDescend: {[obj;th;alpha;mu;beta;revs] one: {[st] g: grad[obj;st@0]; v: (mu*st@1)+(1-mu)*g; r: (beta*st@2)+(1-beta)*g*g; t: 1+st@3; vh: v%1-mu xexp t; rh: r%1-beta xexp t; ((st@0)-(alpha*vh)%1.0e-8+sqrt rh;v;r;t)}; (one/[revs;(th;0.0*th;0.0*th;0)])@0}"
        , "afit: adamDescend[pobj;(0 0.0;0.0);0.01;0.85;0.9;1500]"
        ]
        "(pobj afit)<0.5"
        "1b"
    , MapEntry
        "12. A first network"
        "learner.txt §12"
        [ "l2: {[target] {[xs;ys] {[th] sum {x*x} ys-(target xs) th}}}"
        , "revise: {[f;revs;th] f/[revs;th]}"
        , "descend: {[obj;th;alpha;revs] revise[{x-alpha*grad[obj;x]};revs;th]}"
        , "relu: {0|x}"
        , "net: {[xs] {[th] h: {relu (xs*x)+y}'[th@0;th@1]; (+/{x*y}'[th@2;h])+th@3}}"
        , "ax: -2 -1.5 -1 -0.5 0 0.5 1 1.5 2.0"
        , "ay: abs ax"
        , "nobj: (l2 net)[ax;ay]"
        , "start: (1 -1 0.5;0 0 0.1;0.5 0.5 0.1;0.0)"
        , "nfit: descend[nobj;start;0.01;500]"
        ]
        "(nobj nfit)<0.001"
        "1b"
    , MapEntry "13. Choosing among several" "learner.txt §13" ["argmax: {first idesc x}"] "argmax 0.1 0.7 0.2" "1"
    ]

{- | Dive into Deep Learning's chapters, as the companion files carry them:
one file per chapter or section, the line below that the file checks.
-}
d2lMap :: [MapEntry]
d2lMap =
    [ MapEntry "1.4 Calculus" "exact.txt §The words the books differentiate" [] "grad[{x*x};3]" "6.0"
    , MapEntry "1.5 Autograd" "exact.txt §The exact slope" [] "grad[{log x};0.001]" "1000.0"
    , MapEntry
        "2. Linear regression"
        "linear.txt §The book's own cross-check"
        [ "xs: 0.1*til 50"
        , "ys: 3+(2*xs)+(gauss 50)"
        , "line: {[x] {[th] (x*th@0)+th@1}}"
        , "loss: {[th] avg {x*x} ys-(line xs) th}"
        , "slope: {[th] g: ys-(line xs) th; (-2%count xs)*((sum g*xs), sum g)}"
        ]
        "0.0001>max abs (slope 2 1.0)-grad[loss;2 1.0]"
        "1b"
    , MapEntry
        "3.1 Softmax regression"
        "softmax.txt §The book's own cross-check"
        [ "oh: {(til 3)=x}"
        , "sm: {[z] e: exp z-max z; e%sum e}"
        , "g: gauss 360"
        , "ra: trans ((2 60) reshape ((-3+0.5*(g@til 60)),(3+0.5*(g@60+til 60))))"
        , "rb: trans ((2 60) reshape ((3+0.5*(g@120+til 60)),(-3+0.5*(g@180+til 60))))"
        , "rc: trans ((2 60) reshape ((0.5*(g@240+til 60)),(0.5*(g@300+til 60))))"
        , "rows: ra,rb,rc"
        , "t: (60#0),(60#1),(60#2)"
        , "W: (2 3) reshape gauss 6"
        , "b: 3#0.0"
        , "lossat: {[wb;xx;oo] pp: sm'{x+wb@1}'(xx mm wb@0); -1*avg log 1.0e-12+{x@y}'[pp;oo]}"
        , "ce: {[wb] lossat[wb;rows;t]}"
        , "dhand: {[wb] w: wb@0; bb: wb@1; pp: sm'{x+bb}'(rows mm w); d: pp-(oh't); (((1%count t)*(trans rows) mm d);{avg x}'(trans d))}"
        , "nab: grad[ce;(W;b)]"
        , "dparts: dhand (W;b)"
        , "flat: ,/,/(nab@0)-dparts@0"
        ]
        "0.001>max abs flat"
        "1b"
    , MapEntry
        "4. Multilayer perceptrons"
        "mlp.txt §The data"
        [ "re: {0|x}"
        , "sm: {[z] e: exp z-max z; e%sum e}"
        , "g: gauss 720"
        , "xs: (360 2) reshape g"
        , "a: {x@0}'xs"
        , "bb: {x@1}'xs"
        , "rad: (a*a)+bb*bb"
        , "t: ?[0.5>rad;2;?[0<a*bb;0;1]]"
        ]
        "count t"
        "360"
    , MapEntry "9. Optimisation" "learner.txt §9" [] "relu -2 0 3" "0 0 3"
    , MapEntry "The exact slope" "exact.txt §The words the books differentiate" [] "grad[{(1-x)*(1-x)};4]" "6.0"
    ]

{- | The program pieces the books page links into the console. Each piece
is (what must be defined before it, the line itself), and each has been
run for the value the page quotes.
-}
booksSnippets :: [([Text], Text)]
booksSnippets =
    [ ([], "{x-0.01*grad[{+/x*x};x]}/[50;1.0 1.0]")
    , ([], "((2 3) reshape 1.0+til 6) mm ((3 2) reshape 1.0+til 6)")
    , (["sm: {[z] e: exp z-max z; e%sum e}"], "sm 0.3 1.2 -0.7")
    , ([], "0|(1.5 -2.5 3.0)")
    , ([], "(til 3)=2")
    , ([], "avg gauss 10000")
    , ([], "dev gauss 10000")
    , (["w: (4 8) reshape gauss 32"], "w mm (8#1.0)")
    ]

{- | The books page: the invitation first, then the chapter map (each book
chapter beside the companion-file line that carries it, ready to open in
the console), then the path through The Little Learner and Dive into Deep
Learning, the shape of the work (nudge first, derive where the books do),
and the capstone.
-}
booksView :: Html ()
booksView = div_ [class_ "prose-column"] $ do
    h2_ [class_ "text-xl font-medium text-gray-900"] "The books"
    para "The books stay the primary text. This page is the companion beside them: find your chapter, run the line the companion file checks beside the book, and change a number to see what happens. Everything you run here is real."
    para "Two books are worked through in this language, chapter by chapter, and every claim each chapter makes is written as a checked line in a file: *The Little Learner* (Riccardo and Felleisen), which teaches machine learning through tensors and their derivatives in the style of *The Little Schemer*, and *Dive into Deep Learning* (Zhang, Lipton, Li and Smola), the practical one - regression, softmax classification, and small multilayer networks, with the mathematics derived in the text."

    part "The chapter map"
    forM_ chapterMap $ \(book, entries) -> do
        h4_ [class_ "text-base font-medium text-gray-700 mt-4"] (toHtml book)
        forM_ entries $ \entry -> mapRow entry

    part "Read a companion section"
    para "Every companion file is also a reader: each prose block and checked line is its own page, with the definitions above it run in order and every cell checked against the value the file's own `=>` line states."
    div_ [class_ "flex flex-wrap gap-2 mt-2"] $
        forM_ companionDocs $ \cf ->
            a_
                [ href_ (companionFileHref (cfSlug cf))
                , hx "get" (companionFileHref (cfSlug cf))
                , hx "target" "#view"
                , hx "push-url" "true"
                , class_ "rounded border border-gray-200 bg-white px-2 py-1 text-xs text-gray-700 hover:text-accent-700"
                ]
                (toHtml (cfSlug cf <> " (" <> T.pack (show (length (cfSections cf))) <> " sections)"))

    part "How the path works"
    para "Each companion file lives in `examples/` and runs under `goodward check`, the same culture the language's own definition keeps: a line of the form `expression => expected` either holds or the check fails, and anything trained states what should come out and how closely. The files are `examples/learner.txt` (the first book, one step a chapter), `examples/linear.txt` (d2l chapter 2), `examples/softmax.txt` (d2l chapter 3 at toy scale), `examples/softmax-wide.txt` (the same chapter at 784 features, the width of Fashion-MNIST) and `examples/iris.txt` (the first book's capstone, chapter 13)."
    para "The whole path runs from one command: `just verify` checks every file, along with the test suite, the language's conformance file, and the fifteen Project Euler solutions."

    part "The shape of the work: nudge first, derive where the books do"
    para "A slope here is first *measured*, not derived: `grad[f;point]` nudges each number of the point up and down and sees how much the answer moves. The books derive instead, and the files follow both: wherever a chapter works a gradient out by hand, the file writes that hand gradient and checks it against the nudged one - to a part in a thousand for the network, to nine figures for the softmax cross-entropy. The rule of thumb the numbers have taught: nudging is fine below a few hundred parameters; past that, derive by hand, as the books do from d2l's fourth chapter on."
    para "Try the measuring itself. The line walks downhill on the loss `x*x` from the point (1.0 1.0); every step multiplies the point by 0.98, and after 50 steps it stands at 0.36 0.36:"
    snippetB 0

    part "The words the books assume"
    para "The array vocabulary does what the books' mathematics says in one line. A matrix product, `mm`, covers the dot product, a matrix times a vector and a matrix times a matrix - `x mm w` is what d2l writes as X·W - and a bare vector is a row on the left and a column on the right:"
    snippetB 1
    para "A softmax is two lines, subtract the greatest score before the exponential so large scores cannot overflow, then divide by the sum:"
    snippetB 2
    para "A relu - the non-line of the little book's networks, greatest of zero and the value - and a one-hot label, which is what `(til 3)=x` writes:"
    snippetB 3
    snippetB 4
    para "And the standard normal numbers both books draw their random weights and data from, `gauss n`, from the same visible seed as every random draw here:"
    snippetB 5
    para "Ten thousand of them average near 0 with spread near 1:"
    snippetB 6
    para "For the fourth chapter's regularization, `dropout` is one word: `dropout[x;p;seed]` zeroes each item with probability p and scales what survives by 1/(1-p), so the average stays - whole rows go together when x is a batch."

    part "The first book: The Little Learner"
    para "`examples/learner.txt` is the companion, one checked step a chapter: a line, lists of lists, the loss, the slope of the loss, walking downhill, curves and planes, learning from a few points at a time, momentum and two further ways of stepping, and a first small network that learns the shape of the absolute value. The book builds an exact derivative method on duals; here slopes are measured by nudging, which for the small problems of a first course agrees with the book to about eight figures."
    aside "The capstone" "The book's thirteenth chapter trains a small network on the 150 iris flowers. It is built and checked - see below - and it is where the measuring stops and the deriving begins."

    part "Dive into Deep Learning, chapters two and three"
    para "`examples/linear.txt` works the second chapter's linear regression at toy scale: synthetic data from a seeded line, the hand gradient of the squared loss checked against the nudged one (the book's own move in 2.3), minibatch gradient descent over a seeded shuffle, and agreement with `lsq`, the word that fits a line in one go. Weight decay shrinks the weights, as the chapter says it should."
    para "`examples/softmax.txt` works the third chapter's softmax regression at toy scale: three seeded clusters, the cross-entropy, the gradient the book derives in 3.1 written by hand and checked against the nudged one to 1e-9, and accuracy of 1.0 on the clusters, checked. A scores layer is one product - here four pictures of eight measures through eight weights, a row of scores each:"
    snippetB 7
    para "`examples/softmax-wide.txt` works the same chapter at 784 features, the width the chapter's real data has: 360 points in three seeded classes, forty features a class carrying the class and the rest noise, the gradient checked against the nudge at a tame width (27 parameters) and then used as written at the full width - 2352 parameters, too many to nudge. Derive once, apply at any width: that is the chapter's own method, and 250 steps of minibatch descent name all 360 points right with the loss down from 15.2 to 0.00002."
    para "Fashion-MNIST, the chapter's real data, is in the store now - `just fetch-fashion` fetches and imports it, one column a pixel, and `trans` puts a picture matrix in the language. What the real pixels still wait on is the exact gradient, for the same reason the wide file derives by hand."

    part "The capstone: the iris flowers"
    para "`examples/iris.txt` is chapter 13 made real: the 150 flowers and their four measures, a 4-8-3 stack of relu blocks (67 parameters), the l2 loss, and the gradient through the stack derived by hand the way d2l's 4.3 works it - each layer's weights take the transpose of what feeds them against the share, its bias takes the column sums, and relu passes a share on where it is above zero. The hand gradient is checked against the nudged one on a batch, then 2000 revisions of minibatch descent - a revision a pass over the data - reach 15 of the 15 flowers held back from training, in a few seconds, at the book's own learning rate."
    aside "Three readings make the book's numbers bite" "The l2 loss is written unscaled - the sum of the squared errors - so the book's small alpha 0.0002 is a real step; a revision is a pass over the data, not one batch; and the hidden biases begin above zero, because a relu unit born below zero passes nothing on and never learns to. Each was found by watching the loss and is noted in the file."
    para "A bias reaches a batch's rows through a lambda - `{x+b}'(x mm w)`: a column meets rows of exactly its width when the counts differ, but when the counts are equal the pairs go item by item, a row against a scalar, and an eight-row batch of eight-wide rows plus an eight-wide bias is exactly that trap. The lambda is the fast form, too: `each` runs its body once over the whole batch. And the derived gradient is three matrix products, which is the point of deriving: the same 67 parameters nudged would cost two forward passes each, every step."
    para "Everything the capstone needs is already in the language, and the first of the speed is in: `each` over a column now runs its body once over the whole column when the body works on columns, and the Fashion-MNIST importer is in. What is next is the rest of the speed - exact reverse-mode differentiation, the hump that ends the nudge caveats - and the real-width chapters."
    para "The Console page keeps a group of examples called The books: the words above, one line each, ready to run - a slope measured, a walk downhill, a matrix product, a softmax that will not overflow, a transpose, a bias meeting a batch, a dropout."
  where
    para :: Text -> Html ()
    para = p_ [class_ "text-sm text-gray-700 mt-2"] . rich
    part :: Text -> Html ()
    part = h3_ [class_ "text-lg font-light text-gray-500 mt-6"] . toHtml
    -- one chapter-map row: the chapter, the line, what it gives, and a link
    mapRow :: MapEntry -> Html ()
    mapRow entry =
        div_ [class_ "snippet mt-2 mb-2"] $ do
            div_ [class_ "flex items-baseline gap-2 flex-wrap"] $ do
                span_ [class_ "text-sm font-medium text-gray-900"] (toHtml (meChapter entry))
                span_ [class_ "text-xs text-gray-500"] (toHtml (meFile entry))
            pre_ [class_ "mono text-sm"] (toHtml (meLine entry))
            div_ [class_ "flex items-baseline gap-3 flex-wrap"] $ do
                span_ [class_ "text-xs text-gray-500"] (toHtml ("gives " <> meExpected entry))
                case companionSectionFor (meFile entry) of
                    Just cs ->
                        a_
                            [ href_ (companionHref (csFile cs) (csNo cs))
                            , class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"
                            ]
                            "Read this section ↗"
                    Nothing -> mempty
                a_ [href_ (consoleLink (T.intercalate "\n" (meNeeds entry <> [meLine entry]))), class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"] "Open in the console ↗"
    -- a piece of the books page, with a link that opens it in the console
    snippetB :: Int -> Html ()
    snippetB i =
        let (needs, line) = booksSnippets !! i
         in div_ [class_ "snippet mt-2 mb-2"] $ do
                pre_ [class_ "mono text-sm"] (toHtml line)
                a_ [href_ (consoleLink (T.intercalate "\n" (needs <> [line]))), class_ "text-xs text-accent-600 hover:text-accent-700 hover:underline"] "Open in the console ↗"
    -- text with `code` between backticks
    rich :: Text -> Html ()
    rich t = sequence_ [if odd i then code_ [class_ "mono text-gray-900"] (toHtml piece) else toHtml piece | (i, piece) <- zip [0 :: Int ..] (T.splitOn "`" t)]
