module ExactSpec (spec) where

import Array.Error
import Array.Eval (prelude)
import Array.Lang
import Array.Prim (prims, severCounts)
import Array.Store.Memory
import Array.Value
import Control.Monad (forM_)
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.IORef (newIORef)
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Set qualified as S
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Test.Hspec

{- | What the exact chain does with a verb: carry the slope (a share), drop
the slope deliberately (detached), break the chain so @grad@ falls back
to nudging (severed, counted by @severR@), or data-only (a count or a
seeded number that is not a function of the point).
-}
data Verdict = Exact | Detached | Severed | Plain
    deriving (Eq, Show)

data Audit = Audit
    { auVerb :: Text
    , auVerdict :: Verdict
    , auChecks :: [Text]
    , auSevered :: [Text]
    }

{- | One audited expression for every verb in the audit table: the checks
are boolean expressions that say the exact slope agrees with a known
value (or, for a severed verb, with the nudged fallback), and the
expected severing verbs are observed from the live counter.
-}
audits :: [Audit]
audits =
    [ Audit "abs" Exact ["1.0e-9>abs (grad[{abs x};3.0])-1.0"] []
    , Audit "avg" Exact ["1.0e-9>max abs (grad[{avg x};3.0 4.0])-0.5"] []
    , Audit "count" Detached ["1.0e-9>max abs (grad[{sum log x%count x};1.0e-7 1.0e-7])-10000000.0"] []
    , Audit "distinct" Severed ["1.0e-9>max abs (grad[{sum distinct x};1.0 2.0 3.0])-1.0"] ["?"]
    , Audit "dropout" Exact ["(grad[{[x] sum dropout[x;0.5;7]};1.0 2.0 3.0])~((0.5<=rand[7;3])%0.5)"] []
    , Audit "exp" Exact ["1.0e-9>abs (grad[{exp x};1.0])-exp 1.0"] []
    , Audit "first" Exact ["(grad[{first x};4.0 2.0])~1.0 0.0"] []
    , Audit "floor" Detached ["(grad[{(floor x)+x};2.5])~1.0"] []
    , Audit "gauss" Plain ["1.0e-9>abs (grad[{sum x*gauss 3};1.0])-sum gauss 3"] []
    , Audit "grad" Exact ["(grad[{x};2.0])~1.0"] []
    , Audit "idesc" Severed ["(grad[{sum x*first idesc x};1.0 2.0])~1.0 1.0"] [">"]
    , Audit "in" Detached ["(grad[{sum x*(x in 1.0 2.0)};1.0 2.0])~1.0 1.0"] []
    , Audit "log" Exact ["1.0e-9>abs (grad[{log x};1.0])-1.0"] []
    , Audit "lsq" Severed ["1.0e-6>max abs (grad[{[p] sum p*first (1.0 1.0 1.0) lsq p};1.0 2.0 3.0])-(96%196;24%196;-48%196)"] ["lsq"]
    , Audit "max" Exact ["(grad[{max x};3.0 1.0 2.0])~1.0 0.0 0.0"] []
    , Audit "min" Exact ["(grad[{min x};3.0 1.0 2.0])~0.0 1.0 0.0"] []
    , Audit
        "mm"
        Exact
        [ "(grad[{[p] 2.0 3.0 mm p};(4.0;5.0)])~2.0 3.0"
        , "(grad[{[p] sum (p mm 1.0 2.0)};((1.0;2.0);(3.0;4.0))])~(1.0 2.0;1.0 2.0)"
        , "(grad[{[p] sum {+/x}' (p mm p)};((1.0;2.0);(3.0;4.0))])~(7.0 11.0;9.0 13.0)"
        , "(grad[{[p] sum (1.0 2.0 mm p)};((1.0 2.0 3.0);(4.0 5.0 6.0))])~(1.0 1.0 1.0;2.0 2.0 2.0)"
        , "(grad[{[v] sum (v mm ((1.0 2.0 3.0);(4.0 5.0 6.0)))};1.0 2.0])~6.0 15.0"
        ]
        []
    , Audit "rand" Plain ["1.0e-9>abs (grad[{sum x*rand 3};1.0])-sum rand 3"] []
    , Audit "rank" Severed ["(grad[{sum x*rank x};1.0 2.0])~1.0 1.0"] ["shape"]
    , Audit "reshape" Severed ["(grad[{[p] +/ ,/ 2 2 reshape p};1.0 2.0 3.0 4.0])~1.0 1.0 1.0 1.0"] ["reshape"]
    , Audit "shape" Severed ["(grad[{sum x*first shape x};1.0 2.0])~2.0 2.0"] ["shape"]
    , Audit "sqrt" Exact ["1.0e-9>abs (grad[{sqrt x};4.0])-0.25"] []
    , Audit "sum" Exact ["(grad[{sum x};3.0 4.0])~1.0 1.0"] []
    , Audit "til" Plain ["(grad[{sum x*sum til 3};1.0])~3.0"] []
    , Audit "trans" Exact ["(grad[{[p] ((p@0)@0)+((p@1)@1)};((1.0;2.0);(3.0;4.0))])~(1.0 0.0;0.0 1.0)"] []
    , Audit "xexp" Exact ["1.0e-9>abs (grad[{2.0 xexp x};3.0])-(8.0*log 2.0)", "1.0e-9>abs (grad[{x xexp 3.0};2.0])-12.0"] []
    , Audit "#" Detached ["1.0e-9>max abs (grad[{sum log x%#x};1.0e-7 1.0e-7])-10000000.0"] []
    , Audit "#" Exact ["(grad[{sum 2#x};1.0 2.0 3.0])~1.0 1.0 0.0"] []
    , Audit "%" Exact ["(grad[{(3.0%x)+(%x)};2.0])~-1.0"] []
    , Audit "&" Detached ["(grad[{sum (x@where x>1.0)};1.0 2.0 3.0])~0.0 1.0 1.0"] []
    , Audit "&" Exact ["(grad[{x&1.0};0.5])~1.0"] []
    , Audit "*" Exact ["(grad[{3.0*x};4.0])~3.0"] []
    , Audit "+" Exact ["(grad[{x+2.0*x};3.0])~3.0"] []
    , Audit "," Severed ["(grad[{first (,x)};2.0])~1.0"] [","]
    , Audit "," Severed ["(grad[{sum (x,2.0)};1.0])~1.0"] [","]
    , Audit "-" Exact ["(grad[{(3.0-x)+(-x)};5.0])~-2.0"] []
    , Audit "<" Severed ["(grad[{[p] sum p*first (<p)};1.0 2.0])~0.0 0.0"] ["<"]
    , Audit "<" Detached ["(grad[{sum x*(x<1.5)};1.0 2.0])~1.0 0.0"] []
    , Audit "<=" Detached ["(grad[{sum x*(x<=1.0)};1.0 2.0])~1.0 0.0"] []
    , Audit "=" Severed ["(grad[{[p] count value (=p)};1.0 1.0 2.0])~0.0 0.0 0.0"] ["="]
    , Audit "=" Detached ["(grad[{sum x*(x=1.0)};1.0 2.0])~1.0 0.0"] []
    , Audit ">" Severed ["(grad[{sum x*first idesc x};1.0 2.0])~1.0 1.0"] [">"]
    , Audit ">" Detached ["(grad[{sum x*(x>1.5)};1.0 2.0])~0.0 1.0"] []
    , Audit "?" Severed ["(grad[{sum (?x)};1.0 2.0 3.0])~1.0 1.0 1.0"] ["?"]
    , Audit "?" Severed ["(grad[{sum x?1.0};1.0 2.0 3.0])~0.0 0.0 0.0"] ["?"]
    , Audit "@" Exact ["(grad[{x@1};1.0 2.0 3.0])~0.0 1.0 0.0"] []
    , Audit "|" Severed ["(grad[{sum (|x)};1.0 2.0 3.0])~1.0 1.0 1.0"] ["|"]
    , Audit "|" Exact ["(grad[{x|1.0};2.0])~1.0"] []
    , -- The trig words and the rest of the slope vocabulary.
      Audit "sin" Exact ["1.0e-9>abs (grad[{sin x};0.5])-cos 0.5"] []
    , Audit "cos" Exact ["1.0e-9>abs (grad[{cos x};0.5])+sin 0.5"] []
    , Audit "tan" Exact ["1.0e-9>abs (grad[{tan x};0.5])-(1.0+tan[0.5]*tan[0.5])"] []
    , Audit "tanh" Exact ["1.0e-9>abs (grad[{tanh x};0.5])-(1.0-tanh[0.5]*tanh[0.5])"] []
    , Audit "asin" Exact ["1.0e-9>abs (grad[{asin x};0.5])-(1.0%(sqrt 0.75))"] []
    , Audit "acos" Exact ["1.0e-9>abs (grad[{acos x};0.5])+(1.0%(sqrt 0.75))"] []
    , Audit "atan" Exact ["1.0e-9>abs (grad[{atan x};1.0])-0.5"] []
    , Audit "sinh" Exact ["1.0e-9>abs (grad[{sinh x};1.0])-cosh 1.0"] []
    , Audit "cosh" Exact ["1.0e-9>abs (grad[{cosh x};1.0])-sinh 1.0"] []
    , Audit "xlog" Exact ["1.0e-9>abs (grad[{2.0 xlog x};8.0])-(1.0%(8.0*log 2.0))", "1.0e-9>abs (grad[{[p] p xlog 8.0};2.0])+3.0%(2.0*log 2.0)"] []
    , Audit "neg" Exact ["(grad[{neg x};4.0])~-1.0"] []
    ]

{- | The verbs the differentiating companion files use, read from their code
lines the way a learner reads them: comments and text literals left out.
-}
verbTokens :: IO (S.Set Text)
verbTokens = do
    files <- mapM (TIO.readFile . ("examples/" <>) . T.unpack) differentiatingFiles
    let code = T.unlines (concatMap codeLines files)
        known = S.fromList (M.keys prims <> map fst prelude)
        words' = T.words (T.map (\c -> if isIdent c then c else ' ') code)
        foundWords = S.filter (`S.member` known) (S.fromList words')
        glyphs = S.filter (\v -> not (T.null v) && T.all (not . isIdent) v && v `T.isInfixOf` code) (S.fromList (M.keys prims))
    pure (foundWords <> glyphs)
  where
    isIdent c = isAsciiLower c || isAsciiUpper c || isDigit c || c == '_'
    codeLines src =
        [ stripStrings line
        | raw <- T.lines src
        , let line = T.strip raw
        , not (T.null line)
        , not ("/" `T.isPrefixOf` line)
        , not ("#" `T.isPrefixOf` line)
        ]
    stripStrings t = case T.breakOn "\"" t of
        (pre, rest)
            | T.null rest -> pre
            | otherwise -> pre <> stripAfter (T.drop 1 rest)
    stripAfter t = case T.breakOn "\"" t of
        (_, rest)
            | T.null rest -> ""
            | otherwise -> stripStrings (T.drop 1 rest)

differentiatingFiles :: [Text]
differentiatingFiles = ["exact.txt", "learner.txt", "linear.txt", "softmax.txt", "softmax-wide.txt", "mlp.txt", "iris.txt"]

-- | The code spans of the audit section in docs/design.md.
auditDocSpans :: IO (S.Set Text)
auditDocSpans = do
    doc <- TIO.readFile "docs/design.md"
    let section = T.unlines (takeWhile (not . ("## " `T.isPrefixOf`)) (drop 1 (dropWhile (not . ("## The exact-chain audit" `T.isPrefixOf`)) (T.lines doc))))
        pieces = T.splitOn "`" section
        spans = [T.replace "\\|" "|" p | (i, p) <- zip [0 :: Int ..] pieces, odd i]
    pure (S.fromList spans)

severedBetween :: (M.Map Text Int, M.Map Text Int) -> [Text]
severedBetween (seenBefore, seenAfter) =
    sort
        [ v
        | (v, n) <- M.toList seenAfter
        , n > M.findWithDefault 0 v seenBefore
        ]

spec :: Spec
spec = describe "the exact-chain audit" $ do
    it "every audited verb does what the table says, and each severance is counted and coached" $ do
        ref <- newIORef M.empty
        let store = memoryStore ref
        forM_ audits $ \a ->
            forM_ (auChecks a) $ \check -> do
                sevBefore <- severCounts
                r <- runTextTraced store farDeadline baseEnv check
                sevAfter <- severCounts
                case r of
                    Left e -> expectationFailure (T.unpack (auVerb a <> " check failed: " <> renderError e <> " :: " <> check))
                    Right (v, _, _, notes) -> do
                        v `shouldBe` VBool True
                        let actual = severedBetween (sevBefore, sevAfter)
                        actual `shouldBe` sort (auSevered a)
                        case auVerdict a of
                            Severed -> do
                                length notes `shouldBe` 1
                                let said = T.concat notes
                                if all (`T.isInfixOf` said) (auSevered a) && "nudging" `T.isInfixOf` said
                                    then pure ()
                                    else expectationFailure (T.unpack (auVerb a <> " note did not coach the severance: " <> said))
                            _ ->
                                if null notes
                                    then pure ()
                                    else expectationFailure (T.unpack (auVerb a <> " left unexpected notes: " <> T.intercalate " | " notes))

    it "the audit table names every verb used in the differentiating files" $ do
        tokens <- verbTokens
        spans <- auditDocSpans
        forM_ (S.toList tokens) $ \v ->
            T.unpack ("the table names `" <> v <> "`") `shouldSatisfy` const (v `S.member` spans)

    it "the audit table names every audited verb" $ do
        spans <- auditDocSpans
        forM_ audits $ \a ->
            T.unpack ("the table names `" <> auVerb a <> "`") `shouldSatisfy` const (auVerb a `S.member` spans)
