{- | The evaluator.

Its core is ksimple's two cases ('EMonad' and 'EDyad' in 'eval'): evaluate
the right side first, then apply the verb with one argument or two.
Adverbs, lambdas, names and storage sit around that core.
-}
module Array.Eval (
    Ctx (..),
    Deadline (..),
    Env,
    Eval,
    eval,
    evalWith,
    runEvalFrom,
    applyFun,
    baseEnv,
    prelude,
    liftR,
    liftStore,
    cellLimit,
    scanWeight,
    farDeadline,
) where

import Array.Error
import Array.Parse (parseExpr)
import Array.Prim
import Array.Store.Api
import Array.Syntax (exprNames)
import Array.Value
import Control.Exception (try)
import Control.Monad (foldM, forM, forM_, unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT, throwE)
import Control.Monad.Trans.State.Strict (StateT, get, modify', put, runStateT)
import Data.IORef (IORef, modifyIORef', newIORef, readIORef)
import Data.Int (Int64)
import Data.List (sortBy)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isJust, isNothing)
import Data.Ord (Down (..), comparing)
import Data.Set qualified as S
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time.Calendar (fromGregorian)
import Data.Time.Clock (UTCTime (..), getCurrentTime)
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as U

type Env = M.Map Text Value

-- | The moment an evaluation must stop by.
newtype Deadline = Deadline UTCTime

farDeadline :: Deadline
farDeadline = Deadline (UTCTime (fromGregorian 9999 1 1) 0)

type Eval = StateT Env (ExceptT EvalError IO)

data Ctx = Ctx
    { ctxStore :: StoreApi
    , ctxDeadline :: Deadline
    , ctxQuery :: Ctx -> Bool -> Query -> Eval Value
    -- ^ runs a @select@ or @update@; the flag asks for the plan instead
    , ctxFrame :: Maybe (IORef [Text])
    {- ^ inside a function: the names that belong to it (its arguments, what
    it remembers, and what it has defined so far)
    -}
    , ctxTrace :: Maybe (IORef [(Expr, Maybe Value, [Value], Value)])
    {- ^ when set, each application made by the expression itself is noted
    here with its function value, argument values and result, newest first:
    the steps of the evaluation
    -}
    , ctxNotes :: Maybe (IORef [Text])
    {- ^ when set, quiet teaching notes — a @grad@ that fell back to
    nudging, say — are noted here, newest first
    -}
    }

-- | A scan may bring at most this much into memory: rows × 'scanWeight'.
cellLimit :: Int
cellLimit = 64000000

{- | What reading some columns of a table costs against 'cellLimit', per row.
A text cell counts as eight, since it takes far more room than a number.
-}
scanWeight :: [(Text, ColType)] -> [Text] -> Int
scanWeight schema wanted = sum [if ty == TText then 8 else 1 | (c, ty) <- schema, c `elem` wanted]

liftR :: R a -> Eval a
liftR = either (lift . throwE) pure

-- | Run a storage action; a database failure becomes a @store@ error.
liftStore :: IO a -> Eval a
liftStore act =
    liftIO (try act) >>= \case
        Right a -> pure a
        Left (SqlError msg) -> lift (throwE (err StoreErr msg))

tick :: Ctx -> Eval ()
tick ctx = do
    let Deadline end = ctxDeadline ctx
    now <- liftIO getCurrentTime
    when (now > end) (lift (throwE (err LimitErr "took longer than 10 seconds")))

-- | Words that are names for kernel expressions, written in the language.
prelude :: [(Text, Text)]
prelude =
    [ ("til", "{!x}")
    , ("key", "{!x}")
    , ("count", "{#x}")
    , ("first", "{@x}")
    , ("where", "{&x}")
    , ("reverse", "{|x}")
    , ("group", "{=x}")
    , ("iasc", "{<x}")
    , ("idesc", "{>x}")
    , ("not", "{~x}")
    , ("distinct", "{?x}")
    , ("asc", "{^x}")
    , ("desc", "{|^x}")
    , ("enlist", "{,x}")
    , ("floor", "{_x}")
    , ("ceiling", "{-_ -x}")
    , ("neg", "{-x}")
    , -- basic combinators as ordinary Goodward functions
      ("identity", "{x}")
    , ("left", "{[x;y] x}")
    , ("right", "{[x;y] y}")
    , ("twice", "{[f;x] f[f x]}")
    , ("twiceF", "{[f] {f[f x]}}")
    , -- standard normals, from the same seed: pairs of rand run through Box-Muller
      ("gauss", "{m: (x+1) div 2; r: rand 2*m; b: 0=(til 2*m) mod 2; u: r@&b; v: r@&~b; w: ((sqrt -2*log u)*cos 6.283185307179586*v),((sqrt -2*log u)*sin 6.283185307179586*v); x#w}")
    , ("rank", "{#shape x}")
    , -- dropout: zero each item with probability p, dividing what survives
      -- by 1-p, so the average stays. d2l's 4.6, a line of the language;
      -- the seed is a value, as rand's is
      ("dropout", "{[x;p;s] (p<=rand[s;count x])*x%(1.0-p)}")
    , -- ways of looking: the value, with a note for the page on how to draw it
      ("grid", "{(\"view\";\"data\")!(\"grid\";x)}")
    , ("circle", "{(\"view\";\"data\")!(\"circle\";x)}")
    , ("waves", "{(\"view\";\"data\")!(\"waves\";x)}")
    , ("ruler", "{(\"view\";\"data\")!(\"ruler\";x)}")
    , -- Logo's turtle: the turns it makes, in degrees, and the path it
      -- walks from the origin, drawn in the order it was walked
      ("turtle", "{h: 0.017453292519943295*sums x; (\"view\";\"data\")!(\"turtle\";((0,sums cos h);(0,sums sin h)))}")
    ]

-- | The session a user starts with: the prelude and nothing else.
baseEnv :: Env
baseEnv = M.fromList [(name, define name src) | (name, src) <- prelude]
  where
    define name src = case parseExpr src of
        Right (ELambda ps body) -> VFun (FLambda ps body M.empty)
        _ -> error ("the prelude definition of " <> T.unpack name <> " does not parse")

{- | Evaluate an expression against a session, giving the value and the
session after it. A failure gives no session: the caller keeps the old one.
-}
evalWith :: Ctx -> Env -> Expr -> IO (Either EvalError (Value, Env))
evalWith ctx env e = runExceptT (runStateT (eval ctx e) env)

-- | Run an evaluation from a given session inside the error layer.
runEvalFrom :: Env -> Eval a -> ExceptT EvalError IO (a, Env)
runEvalFrom env act = runStateT act env

eval :: Ctx -> Expr -> Eval Value
eval ctx = \case
    -- the two cases of ksimple's evaluator
    e@(EMonad f x) -> do
        xv <- eval ctx x
        fv <- evalVerb ctx f
        apply1 ctx fv xv >>= step ctx e (Just fv) [xv]
    e@(EDyad x f y) -> do
        yv <- eval ctx y
        xv <- eval ctx x
        fv <- evalVerb ctx f
        apply2 ctx fv xv yv >>= step ctx e (Just fv) [xv, yv]
    -- everything around them
    ELit v -> pure v
    EVar name -> resolve ctx name
    EVecLit es -> mkList . reverse <$> mapM (eval ctx) (reverse es)
    EAdverb a f ->
        evalVerb ctx f >>= \case
            VFun fn -> pure (VFun (FAdverb a fn))
            v -> liftR (bad TypeErr (adverbName a) ("needs a function, not a " <> typeName v))
    -- A function made inside another remembers that function's names as
    -- they stand now, so it can be handed back and used later.
    ELambda ps body -> case ctxFrame ctx of
        Nothing -> pure (VFun (FLambda ps body M.empty))
        Just frame -> do
            names <- liftIO (readIORef frame)
            env <- get
            pure (VFun (FLambda ps body (M.restrictKeys env (S.fromList names))))
    e@(ECall f args) -> do
        vs <- reverse <$> mapM (eval ctx) (reverse args)
        fv <- evalVerb ctx f
        r <- case (fv, vs) of
            (VFun fn, _) -> tick ctx >> applyFun ctx fn vs
            (_, [i]) -> liftR (indexValue fv i)
            _ -> liftR (bad RankErr "[]" ("a " <> typeName fv <> " takes one index"))
        step ctx e (Just fv) vs r
    ESeq es -> case es of
        [] -> pure (VList V.empty)
        _ -> last <$> mapM (eval ctx) es
    EAssign name e -> do
        when (M.member name prims || name `elem` map fst prelude || name `elem` ["tables", "load"]) $
            lift (throwE (err NameErr (name <> " is a word of the language and cannot be given a new meaning")))
        v <- eval ctx e
        modify' (M.insert name v)
        mapM_ (\frame -> liftIO (modifyIORef' frame (name :))) (ctxFrame ctx)
        pure v
    EQuery q -> ctxQuery ctx ctx False q
    EExplain q -> ctxQuery ctx ctx True q
    ESave name -> do
        env <- get
        case M.lookup name env of
            Just (VTable t) -> do
                liftStore (storeSave (ctxStore ctx) name t) >>= liftR
                pure (VText ("saved " <> name <> ": " <> T.pack (show (tableRows t)) <> " rows"))
            Just v -> liftR (bad TypeErr "save" (name <> " is a " <> typeName v <> ", not a table"))
            Nothing -> liftR (bad NameErr "save" (name <> " is not defined in this session"))
    EDrop name -> do
        liftStore (storeDrop (ctxStore ctx) name) >>= liftR
        pure (VText ("dropped " <> name))

-- | Note one step of the evaluation, when steps are being kept.
step :: Ctx -> Expr -> Maybe Value -> [Value] -> Value -> Eval Value
step ctx e mfun args v = do
    mapM_ (\ref -> liftIO (modifyIORef' ref ((e, mfun, args, v) :))) (ctxTrace ctx)
    pure v

adverbName :: Adverb -> Text
adverbName = \case Over -> "/"; Scan -> "\\"; Each -> "'"

{- | The function position of an application: a language word wins over a
table column of the same name, so a table with a column called @sum@ cannot
turn @select sum size from t@ into an index. A noun in operand position
still sees the column through 'resolve'.
-}
evalVerb :: Ctx -> Expr -> Eval Value
evalVerb ctx f = case f of
    EVar name -> resolveWord ctx name >>= maybe (resolve ctx name) pure
    _ -> eval ctx f

{- | A primitive, @load@, @tables@ or prelude word, without looking at the
session/column environment. 'Nothing' means an ordinary name.
-}
resolveWord :: Ctx -> Text -> Eval (Maybe Value)
resolveWord ctx name
    | M.member name prims || name == "load" = pure (Just (VFun (FPrim name)))
    | name == "tables" = Just . VVec . CText . V.fromList <$> liftStore (storeTables (ctxStore ctx))
    | otherwise = pure (M.lookup name baseEnv)

-- | A name is a session binding, a primitive, or a stored table, in that order.
resolve :: Ctx -> Text -> Eval Value
resolve ctx name = do
    env <- get
    case M.lookup name env of
        Just v -> pure v
        Nothing ->
            resolveWord ctx name >>= \case
                Just v -> pure v
                Nothing ->
                    liftStore (storeSchema (ctxStore ctx) name) >>= \case
                        Nothing -> lift (throwE (err NameErr (name <> " is not defined")))
                        Just schema -> do
                            rows <- liftStore (storeCount (ctxStore ctx) name [])
                            when (rows * scanWeight schema (map fst schema) > cellLimit) $
                                lift . throwE . err LimitErr $
                                    name <> " has " <> T.pack (show rows) <> " rows; use select with a where to read part of it"
                            VTable <$> liftStore (storeScan (ctxStore ctx) name (map fst schema) [])

apply1 :: Ctx -> Value -> Value -> Eval Value
apply1 ctx f x = do
    tick ctx
    case f of
        VFun fn -> applyFun ctx fn [x]
        _ -> liftR (indexValue f x) -- a noun before a noun indexes it

apply2 :: Ctx -> Value -> Value -> Value -> Eval Value
apply2 ctx f x y = do
    tick ctx
    case f of
        VFun fn -> applyFun ctx fn [x, y]
        _ -> liftR (bad TypeErr "apply" ("a " <> typeName f <> " is not a verb"))

applyFun :: Ctx -> Fun -> [Value] -> Eval Value
applyFun ctx fn args = case (fn, args) of
    (FPrim "load", [VText path]) -> liftStore (storeLoadFile (ctxStore ctx) (T.unpack path)) >>= fmap VTable . liftR
    (FPrim "load", _) -> liftR (bad TypeErr "load" "needs one file path in double quotes")
    (FPrim "@", [VFun f, x]) -> applyFun ctx f [x]
    (FPrim "grad", [VFun f, at]) -> gradient ctx f at
    (FPrim "grad", _) -> liftR (bad TypeErr "grad" "needs a function and the point to take its slope at")
    (FPrim "assert", [VText msg, x])
        | hasDual x -> liftIO (severIO "assert") >> liftR (assertValue msg (stripDuals x))
    (FPrim "assert", [VText msg, x]) -> liftR (assertValue msg x)
    (FPrim "assert", [_, _]) -> liftR (bad TypeErr "assert" "the message must be text on the left and the condition on the right")
    (FPrim "catch", [f, x, fallback]) -> case f of
        VFun callee -> catchApply ctx callee x fallback
        _ -> liftR (bad TypeErr "catch" ("the first argument must be a function, not a " <> typeName f))
    (FPrim "catch", _) -> liftR (bad RankErr "catch" "needs a function, its argument, and a fallback")
    (FPrim "outer", [f, x, y]) -> case f of
        VFun callee -> outerApply ctx callee x y
        _ -> liftR (bad TypeErr "outer" ("the first argument must be a function, not a " <> typeName f))
    (FPrim "outer", _) -> liftR (bad RankErr "outer" "needs a function and two lists")
    (FPrim "atop", [a, b]) -> buildBinary "atop" FAtop a b
    (FPrim "over", [a, b]) -> buildBinary "over" FOver a b
    (FPrim "before", [a, b]) -> buildBinary "before" FBefore a b
    (FPrim "after", [a, b]) -> buildBinary "after" FAfter a b
    (FPrim "valences", [a, b]) -> buildBinary "valences" FValences a b
    (FPrim "constant", [a]) -> buildConstant a
    (FPrim "swap", [a]) -> buildUnary "swap" FSwap a
    (FPrim "choose", [f, options]) -> buildChoose f options
    (FPrim name, _)
        | name `elem` combinatorWords ->
            liftR (bad RankErr name (combinatorShape name))
    (FPrim "undo", [f, x]) -> undoApply ctx f x
    (FPrim "undo", _) -> liftR (bad RankErr "undo" "needs a function and a value: undo[f;x]")
    (FPrim "cells", [f]) -> buildCells f
    (FPrim "cells", _) -> liftR (bad RankErr "cells" "needs one operand in brackets: cells[f]")
    (FPrim "atdepth", [n, f, x]) -> atDepthApply ctx n f x
    (FPrim "atdepth", _) -> liftR (bad RankErr "atdepth" "needs a depth, a function and a value: atdepth[n;f;x]")
    (FPrim "under", [f, g, x]) -> underApply ctx f g [x]
    (FPrim "under", [f, g, w, x]) -> underApply ctx f g [w, x]
    (FPrim "under", _) -> liftR (bad RankErr "under" "needs two functions and one or two values: under[f;g;x] or under[f;g;w;x]")
    (FPrim "?", [c, a, b]) -> liftR (chooseValue c a b)
    (FPrim name, [x])
        | hasDual x
        , not (S.member name slopeWords1) ->
            liftIO (severIO name) >> run1 name (stripDuals x)
    (FPrim name, [x, y])
        | hasDual x || hasDual y
        , not (S.member name slopeWords2) ->
            liftIO (severIO name) >> run2 name (stripDuals x) (stripDuals y)
    (FPrim name, [x]) -> run1 name x
    (FPrim name, [x, y]) -> run2 name x y
    (FPrim name, _) -> liftR (bad RankErr name "takes one or two arguments")
    (FAtop f g, av) -> do
        av' <- combinatorArgs "atop" av
        case av' of
            [x] -> applyFun ctx g [x] >>= applyFun ctx f . (: [])
            [x, y] -> applyFun ctx g [x, y] >>= applyFun ctx f . (: [])
            _ -> liftR (bad RankErr "atop" "takes one or two arguments")
    (FOver f g, av) -> do
        av' <- combinatorArgs "over" av
        case av' of
            [x] -> applyFun ctx g [x] >>= applyFun ctx f . (: [])
            [x, y] -> do
                gy <- applyFun ctx g [y]
                gx <- applyFun ctx g [x]
                applyFun ctx f [gx, gy]
            _ -> liftR (bad RankErr "over" "takes one or two arguments")
    (FBefore f g, av) -> do
        av' <- combinatorArgs "before" av
        case av' of
            [x] -> do
                fx <- applyFun ctx f [x]
                applyFun ctx g [fx, x]
            [x, y] -> do
                fx <- applyFun ctx f [x]
                applyFun ctx g [fx, y]
            _ -> liftR (bad RankErr "before" "takes one or two arguments")
    (FAfter f g, av) -> do
        av' <- combinatorArgs "after" av
        case av' of
            [x] -> do
                gx <- applyFun ctx g [x]
                applyFun ctx f [x, gx]
            [x, y] -> do
                gy <- applyFun ctx g [y]
                applyFun ctx f [x, gy]
            _ -> liftR (bad RankErr "after" "takes one or two arguments")
    (FSwap f, av) -> do
        av' <- combinatorArgs "swap" av
        case av' of
            [x] -> applyFun ctx f [x, x]
            [x, y] -> applyFun ctx f [y, x]
            _ -> liftR (bad RankErr "swap" "takes one or two arguments")
    (FValences f g, av) -> do
        av' <- combinatorArgs "valences" av
        case av' of
            [x] -> applyFun ctx f [x]
            [x, y] -> applyFun ctx g [x, y]
            _ -> liftR (bad RankErr "valences" "takes one or two arguments")
    (FConstant v, av) -> do
        av' <- combinatorArgs "constant" av
        case av' of
            [_] -> pure v
            [_, _] -> pure v
            _ -> liftR (bad RankErr "constant" "takes one or two arguments")
    (FChoose f options, av) -> do
        av' <- combinatorArgs "choose" av
        case av' of
            [_] -> applyChoice av'
            [_, _] -> applyChoice av'
            _ -> liftR (bad RankErr "choose" "takes one or two arguments")
      where
        applyChoice as = do
            choice <- applyFun ctx f as
            k <- liftR (optionIndex choice (length options))
            applyFun ctx (options !! k) as
    (FCells f, av) -> do
        av' <- combinatorArgs "cells" av
        case av' of
            [x] -> cellsApply ctx f x
            _ -> liftR (bad RankErr "cells" "takes one argument")
    (FLambda ps body kept, _)
        | length ps /= length args ->
            liftR (bad RankErr "{}" ("takes " <> T.pack (show (length ps)) <> " arguments, given " <> T.pack (show (length args))))
        | otherwise -> do
            saved <- get
            -- its own arguments first, then what it remembers, then the caller's names
            put (M.union (M.fromList (zip ps args)) (M.union kept saved))
            frame <- liftIO (newIORef (ps <> M.keys kept))
            -- what happens inside a function is not one of the caller's steps
            r <- eval ctx{ctxTrace = Nothing, ctxFrame = Just frame} body
            put saved
            pure r
    (FAdverb Each f, [x]) -> case x of
        VDict k v -> VDict k <$> applyFun ctx (FAdverb Each f) [v]
        _ -> fastEach ctx f [x] (\i -> [nthValue x i]) (countValue x)
    (FAdverb Each f, [x, y])
        | isAtom x -> fastEach ctx f [x, y] (\i -> [x, nthValue y i]) (countValue y)
        | isAtom y -> fastEach ctx f [x, y] (\i -> [nthValue x i, y]) (countValue x)
        | countValue x == countValue y ->
            fastEach ctx f [x, y] (\i -> [nthValue x i, nthValue y i]) (countValue x)
        | otherwise -> liftR (bad LengthErr "'" (T.pack (show (countValue x)) <> " against " <> T.pack (show (countValue y))))
    -- A function of one argument under / or \\ is repeated, as in k and q:
    -- a number of times, while a test holds, or until its answer settles.
    -- With \\ every value along the way is kept, the start included.
    (FAdverb Over f, [x]) | takesOne f -> snd <$> repeated ctx f Nothing x False
    (FAdverb Scan f, [x]) | takesOne f -> mkList . fst <$> repeated ctx f Nothing x True
    (FAdverb Over f, [how, x]) | takesOne f -> snd <$> repeated ctx f (Just how) x False
    (FAdverb Scan f, [how, x]) | takesOne f -> mkList . fst <$> repeated ctx f (Just how) x True
    (FAdverb Over f, [x]) -> case fastFold f x of
        Just v -> pure v
        Nothing -> case probeItems x of
            [] -> pure (emptyFold f)
            (i : is) -> foldM (\acc j -> applyFun ctx f [acc, j]) i is
    (FAdverb Over f, [x, y]) -> foldM (\acc j -> applyFun ctx f [acc, j]) x (probeItems y)
    (FAdverb Scan f, [x]) -> case fastScan f x of
        Just v -> pure v
        Nothing -> case probeItems x of
            [] -> pure x
            (i : is) -> mkList . reverse <$> foldM (\acc j -> (: acc) <$> applyFun ctx f [headOr i acc, j]) [i] is
    (FAdverb Scan f, [x, y]) -> mkList . drop 1 . reverse <$> foldM (\acc j -> (: acc) <$> applyFun ctx f [headOr x acc, j]) [x] (probeItems y)
    (FAdverb a _, _) -> liftR (bad RankErr (adverbName a) "takes one or two arguments")
  where
    headOr d = \case (h : _) -> h; [] -> d
    run1 name x = case M.lookup name prims >>= monad of
        Just f -> liftR (f x)
        Nothing -> liftR (bad NyiErr name "no meaning with one argument")
    run2 name x y = case M.lookup name prims >>= dyad of
        Just f -> liftR (f x y)
        Nothing -> liftR (bad NyiErr name "no meaning with two arguments")

-- Combinator duals include closures that captured a dual in their kept
-- names, since a function value can carry a dual even though hasDual only
-- sees data containers.
funHasDual :: Fun -> Bool
funHasDual = \case
    FPrim _ -> False
    FAdverb _ f -> funHasDual f
    FLambda _ _ kept -> any valueHasDual (M.elems kept)
    FAtop f g -> funHasDual f || funHasDual g
    FOver f g -> funHasDual f || funHasDual g
    FBefore f g -> funHasDual f || funHasDual g
    FAfter f g -> funHasDual f || funHasDual g
    FSwap f -> funHasDual f
    FValences f g -> funHasDual f || funHasDual g
    FConstant v -> valueHasDual v
    FChoose f gs -> funHasDual f || any funHasDual gs
    FCells f -> funHasDual f

funStripDuals :: Fun -> Fun
funStripDuals = \case
    FPrim n -> FPrim n
    FAdverb a f -> FAdverb a (funStripDuals f)
    FLambda ps body kept -> FLambda ps body (M.map valueStripDuals kept)
    FAtop f g -> FAtop (funStripDuals f) (funStripDuals g)
    FOver f g -> FOver (funStripDuals f) (funStripDuals g)
    FBefore f g -> FBefore (funStripDuals f) (funStripDuals g)
    FAfter f g -> FAfter (funStripDuals f) (funStripDuals g)
    FSwap f -> FSwap (funStripDuals f)
    FValences f g -> FValences (funStripDuals f) (funStripDuals g)
    FConstant v -> FConstant (valueStripDuals v)
    FChoose f gs -> FChoose (funStripDuals f) (map funStripDuals gs)
    FCells f -> FCells (funStripDuals f)

valueHasDual :: Value -> Bool
valueHasDual = \case
    VDual _ -> True
    VList xs -> V.any valueHasDual xs
    VDict k v -> valueHasDual k || valueHasDual v
    VFun f -> funHasDual f
    _ -> False

valueStripDuals :: Value -> Value
valueStripDuals = \case
    VDual d -> valueStripDuals (dPrimal d)
    VList xs -> VList (V.map valueStripDuals xs)
    VDict k v -> VDict (valueStripDuals k) (valueStripDuals v)
    VFun f -> VFun (funStripDuals f)
    v -> v

{- | Parse a combinator's operands: a function stays a function, and any
other value becomes a constant function, as BQN does. A dual in an operand
severs the combinator's exact chain.
-}
buildBinary :: Text -> (Fun -> Fun -> Fun) -> Value -> Value -> Eval Value
buildBinary name ctor a b = do
    when (valueHasDual a || valueHasDual b) (liftIO (severIO name))
    pure (VFun (ctor (asFun (valueStripDuals a)) (asFun (valueStripDuals b))))

buildUnary :: Text -> (Fun -> Fun) -> Value -> Eval Value
buildUnary name ctor a = do
    when (valueHasDual a) (liftIO (severIO name))
    pure (VFun (ctor (asFun (valueStripDuals a))))

buildConstant :: Value -> Eval Value
buildConstant a = do
    when (valueHasDual a) (liftIO (severIO "constant"))
    pure (VFun (FConstant (valueStripDuals a)))

buildChoose :: Value -> Value -> Eval Value
buildChoose f options = do
    when (valueHasDual f || valueHasDual options) (liftIO (severIO "choose"))
    let plain = valueStripDuals options
    opts <- case plain of
        VList xs -> pure (map asFun (V.toList xs))
        VVec _ -> pure (map asFun (items plain))
        _ -> liftR (bad TypeErr "choose" ("options must be a list or vector of functions or constants, not a " <> typeName plain))
    pure (VFun (FChoose (asFun (valueStripDuals f)) opts))

combinatorWords :: [Text]
combinatorWords = ["atop", "over", "before", "after", "constant", "swap", "valences", "choose"]

combinatorShape :: Text -> Text
combinatorShape name
    | name == "choose" = "needs a selector and options in brackets: choose[f;options]"
    | name `elem` ["constant", "swap"] = "needs one operand in brackets: " <> name <> "[f]"
    | otherwise = "needs two operands in brackets: " <> name <> "[f;g]"

{- | A combinator applied to dual arguments severs its chain once, then runs
on the duals' plain values.
-}
combinatorArgs :: Text -> [Value] -> Eval [Value]
combinatorArgs name args
    | any valueHasDual args = liftIO (severIO name) >> pure (map valueStripDuals args)
    | otherwise = pure args

{- | The index choose selects: a whole number or a Boolean, within range of
the options; anything else is a type or length error.
-}
optionIndex :: Value -> Int -> R Int
optionIndex choice n = case choice of
    VBool b -> pick (if b then 1 else 0)
    VInt i -> pick (toInteger i)
    _ -> bad TypeErr "choose" ("the selector must give an index, not a " <> typeName choice)
  where
    pick i
        | i < 0 = bad LengthErr "choose" "the index must not be negative"
        | i >= toInteger n = bad LengthErr "choose" (T.pack (show i) <> " against " <> T.pack (show n) <> " choices")
        | otherwise = Right (fromInteger i)

callable :: Text -> Value -> Eval Fun
callable verb v = case v of
    VFun f -> pure f
    _ -> liftR (bad TypeErr verb ("needs a function, not a " <> typeName v))

{- | @undo[f;x]@: apply the explicit inverse of a unary function. Only the
verbs and shapes in 'applyInverse' are promised; anything else fails nyi,
and a dual severs under @undo@ like a combinator.
-}
undoApply :: Ctx -> Value -> Value -> Eval Value
undoApply ctx f x
    | valueHasDual f || valueHasDual x =
        liftIO (severIO "undo") >> undoApply ctx (valueStripDuals f) (valueStripDuals x)
    | otherwise = do
        fn <- callable "undo" f
        applyInverse "undo" ctx fn x

{- | @under[f;g;x]@ (or dyadic @under[f;g;w;x]@): either structural Under
when @g@ is one of the selectors in 'Selector', or computational Under,
@g inverse applied to f applied to g x@. A dual severs under @under@.
-}
underApply :: Ctx -> Value -> Value -> [Value] -> Eval Value
underApply ctx f g xs
    | valueHasDual f || valueHasDual g || any valueHasDual xs =
        liftIO (severIO "under")
            >> underApply ctx (valueStripDuals f) (valueStripDuals g) (map valueStripDuals xs)
    | otherwise = do
        ff <- callable "under" f
        gf <- callable "under" g
        case (selectorOf gf, xs) of
            (Just sel, [x]) -> structuralUnder ctx ff sel x
            _ -> case xs of
                [x] -> do
                    gx <- applyFun ctx gf [x]
                    y <- applyFun ctx ff [gx]
                    applyInverse "under" ctx gf y
                [w, x] -> do
                    gx <- applyFun ctx gf [x]
                    gw <- applyFun ctx gf [w]
                    y <- applyFun ctx ff [gw, gx]
                    applyInverse "under" ctx gf y
                _ -> liftR (bad RankErr "under" "needs one or two values")

-- | The structural selectors recognised by under, and their placement.
data Selector
    = SelectFirst
    | SelectLast
    | SelectIndex Value
    | SelectTake Value
    | SelectDrop Value
    deriving (Eq, Show)

data Placement
    = PlaceScalar Int
    | PlaceBatch [Int]
    | PlaceColumn Text
    deriving (Eq, Show)

{- | Recognise the selectors structural Under places back: first/@, last,
after[@;index], before[n;#] and before[n;_]. A fixed index or mask is
written @after[@;i]@ or @after[@; &mask]@.
-}
selectorOf :: Fun -> Maybe Selector
selectorOf = \case
    FPrim "@" -> Just SelectFirst
    FPrim "last" -> Just SelectLast
    FLambda ["x"] (EMonad (EVar "@") (EVar "x")) _ -> Just SelectFirst
    FAfter (FPrim "@") (FConstant idx) -> Just (SelectIndex idx)
    FBefore (FConstant n) (FPrim "#") -> Just (SelectTake n)
    FBefore (FConstant n) (FPrim "_") -> Just (SelectDrop n)
    _ -> Nothing

structuralUnder :: Ctx -> Fun -> Selector -> Value -> Eval Value
structuralUnder ctx ff sel x = do
    (selected, place) <- liftR (selectPart sel x)
    y <- applyFun ctx ff [selected]
    liftR (replacePart place y x)

{- | Split a value into the part a selector names and the placement rule.
Only vectors, lists and tables are selected; an atom or dictionary is a
type error, and a placement that cannot be unambiguous (out of range,
repeated, or cycling take) is an error rather than a guess.
-}
selectPart :: Selector -> Value -> R (Value, Placement)
selectPart sel x = case sel of
    SelectFirst -> scalarAt 0
    SelectLast -> scalarAt (len - 1)
    SelectIndex idx -> case (x, idx) of
        (VTable (Table cs), VText name)
            | any ((== name) . fst) cs -> do
                col <- indexValue x (VText name)
                pure (col, PlaceColumn name)
            | otherwise -> bad NameErr "@" ("no column " <> name)
        (_, VInt n) -> do
            requireItems
            let i = toInteger n
            when (i < 0 || i >= toInteger len) $
                bad LengthErr "under" ("index " <> T.pack (show n) <> " is outside " <> T.pack (show len) <> " items")
            scalarAt (fromInteger i)
        (_, VVec (CInt ns)) -> do
            requireItems
            let ps = map (fromInteger . toInteger) (U.toList ns)
            unless (all (\p -> p >= 0 && p < len) ps) $
                bad LengthErr "under" "a selection index is outside the value"
            when (S.size (S.fromList ps) /= length ps) $
                bad LengthErr "under" "a selection index repeats; Under needs a unique selection"
            pure (gatherValue x (U.fromList ps), PlaceBatch ps)
        (_, VVec _) -> bad TypeErr "under" "a selection index must be a whole number, a whole-number vector or a table column name"
        (_, VList _) -> bad TypeErr "under" "a selection index must be a whole number, a whole-number vector or a table column name"
        _ -> bad TypeErr "under" "a selection index must be a whole number, a whole-number vector or a table column name"
    SelectTake n -> case n of
        VInt k -> do
            requireItems
            let mI = abs (toInteger k)
            when (mI > toInteger len) $
                bad LengthErr "under" ("take " <> T.pack (show k) <> " goes past " <> T.pack (show len) <> " items; structural Under does not repeat items")
            let m = fromInteger mI :: Int
                ps = if k >= 0 then [0 .. m - 1] else [len - m .. len - 1]
            pure (gatherValue x (U.fromList ps), PlaceBatch ps)
        _ -> bad TypeErr "#" "the left side is how many to take"
    SelectDrop n -> case n of
        VInt k -> do
            requireItems
            let m = fromInteger (min (toInteger len) (abs (toInteger k))) :: Int
                ps = if k >= 0 then [m .. len - 1] else [0 .. len - m - 1]
            pure (gatherValue x (U.fromList ps), PlaceBatch ps)
        _ -> bad TypeErr "_" "the left side is how many to drop"
  where
    len = countValue x
    requireItems = case x of
        VVec _ -> Right ()
        VList _ -> Right ()
        VTable _ -> Right ()
        v -> bad TypeErr "under" ("structural Under selects items of a vector, list or table, not a " <> typeName v)
    scalarAt p = do
        requireItems
        when (len == 0) (bad LengthErr "under" "cannot select an item from an empty value")
        when (p < 0 || p >= len) (bad LengthErr "under" "the selected item is outside the value")
        selected <- indexValue x (VInt (fromIntegral p))
        pure (selected, PlaceScalar p)

replacePart :: Placement -> Value -> Value -> R Value
replacePart place y x = case place of
    PlaceScalar p -> case x of
        VVec c -> VVec <$> replaceCell "under" c p y
        VList xs -> Right (VList (xs V.// [(p, y)]))
        VTable (Table cs) -> case y of
            VDict k v -> do
                let keys = VVec (CText (V.fromList (map fst cs)))
                    vals = items (VDict k v)
                unless (matchValue k keys) $
                    bad TypeErr "under" "a table row replacement must be a dictionary with the table's columns"
                unless (length vals == length cs) $
                    bad TypeErr "under" "a table row replacement must have one value per column"
                cols <- forM (zip cs vals) $ \((name, col), val) -> do
                    col' <- replaceCell "under" col p val
                    pure (name, col')
                Right (VTable (Table cols))
            _ -> bad TypeErr "under" ("a table row replacement must be a dictionary row, not a " <> typeName y)
        v -> bad TypeErr "under" ("cannot place a scalar in a " <> typeName v)
    PlaceBatch ps -> case x of
        VVec c -> case y of
            VVec c' -> do
                unless (colLen c' == length ps) $
                    bad LengthErr "under" ("a vector replacement has " <> T.pack (show (colLen c')) <> " items against " <> T.pack (show (length ps)))
                unless (tyFit (colType c) (colType c')) $
                    bad TypeErr "under" ("a " <> typeName y <> " does not fit the selected vector")
                c'' <- updateColumn c (zip ps (colItems c'))
                Right (VVec c'')
            _ -> bad TypeErr "under" ("a vector selection must be replaced by a vector, not a " <> typeName y)
        VList xs ->
            if isListLike y
                then do
                    let vals = items y
                    unless (length vals == length ps) $
                        bad LengthErr "under" ("a list replacement has " <> T.pack (show (length vals)) <> " items against " <> T.pack (show (length ps)))
                    Right (VList (xs V.// zip ps vals))
                else bad TypeErr "under" ("a list selection must be replaced by a list or vector, not a " <> typeName y)
        VTable (Table cs) -> case y of
            VTable (Table cs')
                | map fst cs' /= map fst cs ->
                    bad TypeErr "under" "a table row replacement must keep the table's columns in order"
                | tableRows (Table cs') /= length ps ->
                    bad LengthErr "under" ("a table replacement has " <> T.pack (show (tableRows (Table cs'))) <> " rows against " <> T.pack (show (length ps)))
                | otherwise -> do
                    cols <- forM (zip cs cs') $ \((name, col), (_, col')) -> do
                        unless (tyFit (colType col) (colType col')) $
                            bad TypeErr "under" ("a " <> typeName y <> " does not fit the selected table")
                        col'' <- updateColumn col (zip ps (colItems col'))
                        pure (name, col'')
                    Right (VTable (Table cols))
            _ -> bad TypeErr "under" ("a table row selection must be replaced by a table, not a " <> typeName y)
        v -> bad TypeErr "under" ("cannot place selected items in a " <> typeName v)
    PlaceColumn name -> case (x, y) of
        (VTable (Table cs), VVec c') ->
            case lookup name cs of
                Nothing -> bad NameErr "@" ("no column " <> name)
                Just col
                    | colLen c' /= colLen col ->
                        bad LengthErr "under" ("a column replacement has " <> T.pack (show (colLen c')) <> " items against " <> T.pack (show (colLen col)))
                    | otherwise -> do
                        col'' <- fitColumn col c'
                        Right (VTable (Table (map (\(n, c) -> if n == name then (n, col'') else (n, c)) cs)))
        (VTable _, _) -> bad TypeErr "under" ("a table column must be replaced by a vector, not a " <> typeName y)
        (v, _) -> bad TypeErr "under" ("cannot place a column in a " <> typeName v)

isListLike :: Value -> Bool
isListLike = \case
    VVec _ -> True
    VList _ -> True
    _ -> False

tyFit :: ColType -> ColType -> Bool
tyFit a b = a == b || (numericType a && numericType b)
  where
    numericType = \case TInt -> True; TFloat -> True; _ -> False

atomColType :: Value -> Maybe ColType
atomColType = \case
    VInt _ -> Just TInt
    VFloat _ -> Just TFloat
    VBool _ -> Just TBool
    VText _ -> Just TText
    VDate _ -> Just TDate
    VTime _ -> Just TTime
    _ -> Nothing

replaceCell :: Text -> Column -> Int -> Value -> R Column
replaceCell verb col p val = do
    case atomColType val of
        Just ty | tyFit (colType col) ty -> pure ()
        _ -> bad TypeErr verb ("a replacement of type " <> typeName val <> " does not fit the column")
    let items' = V.fromList (colItems col) V.// [(p, val)]
    case mkList (V.toList items') of
        VVec c' -> Right c'
        _ -> bad TypeErr verb "the replacement does not fit the column type"

updateColumn :: Column -> [(Int, Value)] -> R Column
updateColumn col updates
    | null updates = Right col
    | otherwise = do
        forM_ updates $ \(_, val) -> case atomColType val of
            Just ty | tyFit (colType col) ty -> pure ()
            _ -> bad TypeErr "under" ("a replacement of type " <> typeName val <> " does not fit the column")
        let items' = V.fromList (colItems col) V.// updates
        case mkList (V.toList items') of
            VVec c' -> Right c'
            _ -> bad TypeErr "under" "the replacement does not fit the column type"

fitColumn :: Column -> Column -> R Column
fitColumn old new
    | not (tyFit (colType old) (colType new)) =
        bad TypeErr "under" "the replacement column's type does not fit the selected column"
    | colType new == TFloat = Right new
    | colType old == TFloat = maybe (bad TypeErr "under" "the replacement column does not fit") Right (colConcat new (colEmpty TFloat))
    | otherwise = Right new

{- | The explicit inverse table: obvious unary functions and unambiguous
combinator scalings, every pair checked against known values in
conformance and EvalSpec. A function with no listed inverse fails nyi
honestly instead of guessing.
-}
applyInverse :: Text -> Ctx -> Fun -> Value -> Eval Value
applyInverse verb ctx fn x = case fn of
    FPrim "-" -> applyFun ctx (FPrim "-") [x]
    FPrim "%" -> applyFun ctx (FPrim "%") [x]
    FPrim "exp" -> applyFun ctx (FPrim "log") [x]
    FPrim "log" -> applyFun ctx (FPrim "exp") [x]
    FPrim "sqrt" -> applyFun ctx (FPrim "*") [x, x]
    FPrim "|" -> applyFun ctx (FPrim "|") [x]
    FPrim "trans" -> applyFun ctx (FPrim "trans") [x]
    FBefore (FConstant c) (FPrim "+")
        | isJust (finiteNum c) ->
            applyFun ctx (FPrim "-") [x, c]
    FAfter (FPrim "+") (FConstant c)
        | isJust (finiteNum c) ->
            applyFun ctx (FPrim "-") [x, c]
    FBefore (FConstant c) (FPrim "*") -> scaleBy c
    FAfter (FPrim "*") (FConstant c) -> scaleBy c
    FBefore (FConstant b) (FPrim "xexp") -> fixedBase b "xlog"
    FBefore (FConstant b) (FPrim "xlog") -> fixedBase b "xexp"
    FBefore (FConstant (VInt k)) (FPrim "rotate")
        | k /= nullInt -> applyFun ctx (FPrim "rotate") [VInt (negate k), x]
    FLambda ["x"] body _ -> inverseBody body
    _ -> noInverse
  where
    noInverse = liftR (bad NyiErr verb ("no inverse for " <> renderValue (VFun fn)))
    finiteNum = \case
        VInt n | n /= nullInt -> Just (fromIntegral n :: Double)
        VFloat d | not (isNaN d) && not (isInfinite d) -> Just d
        _ -> Nothing
    scaleBy c = case finiteNum c of
        Just d
            | d == 0 ->
                liftR (bad NyiErr verb ("no inverse for " <> renderValue (VFun fn) <> ": multiplying by zero loses the input"))
            | otherwise -> applyFun ctx (FPrim "%") [x, c]
        Nothing -> noInverse
    fixedBase b inverseName = case finiteNum b of
        Just d
            | d > 0 && d /= 1 -> applyFun ctx (FPrim inverseName) [b, x]
        _ -> liftR (bad NyiErr verb ("no inverse for " <> renderValue (VFun fn) <> ": the base must be positive and not one"))
    inverseBody = \case
        EVar "x" -> pure x
        EMonad (EVar "-") (EVar "x") -> applyFun ctx (FPrim "-") [x]
        EMonad (EVar "|") (EVar "x") -> applyFun ctx (FPrim "|") [x]
        EDyad (EVar "x") (EVar "*") (EVar "x") -> applyFun ctx (FPrim "sqrt") [x]
        _ -> noInverse

buildCells :: Value -> Eval Value
buildCells f = do
    when (valueHasDual f) (liftIO (severIO "cells"))
    pure (VFun (FCells (asFun (valueStripDuals f))))

{- | @cells[f]@ applies f to each major cell: each atom of a vector, each
top-level item of a list (ragged lists included), or each row dictionary of
a table. An atom has no major cell and is a type error.
-}
cellsApply :: Ctx -> Fun -> Value -> Eval Value
cellsApply ctx f x = do
    cells <- liftR (majorCells x)
    mkList
        <$> forM
            (zip [0 :: Int ..] cells)
            ( \(i, cell) -> do
                when (i `mod` 1024 == 0) (tick ctx)
                applyFun ctx f [cell]
            )

majorCells :: Value -> R [Value]
majorCells = \case
    VVec c -> Right (colItems c)
    VList xs -> Right (V.toList xs)
    VTable t@(Table cs) ->
        let keys = VVec (CText (V.fromList (map fst cs)))
            row i = VDict keys (mkList [colIndex c i | (_, c) <- cs])
         in Right [row i | i <- [0 .. tableRows t - 1]]
    v -> bad TypeErr "cells" ("needs a vector, list or table, not a " <> typeName v)

{- | @atdepth[n;f;x]@ applies @f@ below @n@ levels of the current nested
vectors, lists and dictionaries: depth 0 is the whole value, depth 1 its
direct items, and so on. Branches that end before depth n (atoms or empty
collections) stay as they are. Tables are not traversed; use cells for
table rows. A non-function operand is a constant function, and a dual
severs the exact chain under atdepth.
-}
atDepthApply :: Ctx -> Value -> Value -> Value -> Eval Value
atDepthApply ctx n f x
    | valueHasDual n || valueHasDual f || valueHasDual x =
        liftIO (severIO "atdepth")
            >> atDepthApply ctx (valueStripDuals n) (valueStripDuals f) (valueStripDuals x)
    | otherwise =
        case n of
            VInt k
                | k < 0 -> liftR (bad LengthErr "atdepth" "the depth must not be negative")
                | otherwise -> walkAt ctx (fromIntegral k :: Int) (asFun f) x
            _ -> liftR (bad TypeErr "atdepth" "the depth must be a whole number")
  where
    walkAt _ 0 fn v = applyFun ctx fn [v]
    walkAt c d fn v = case v of
        VVec col -> mkList <$> mapAtDepth c d fn (colItems col)
        VList xs -> mkList <$> mapAtDepth c d fn (V.toList xs)
        VDict keys vals -> VDict keys . mkList <$> mapAtDepth c d fn (items vals)
        VTable _ -> liftR (bad TypeErr "atdepth" "traverses vectors, lists and dictionaries; use cells for tables")
        _ -> pure v
    mapAtDepth c d fn xs =
        forM (zip [0 :: Int ..] xs) $ \(i, item) -> do
            when (i `mod` 1024 == 0) (tick c)
            walkAt c (d - 1) fn item

{- | @catch[f;x;fallback]@: apply f to x; when it fails restore the session
as it was and return fallback, or call fallback with the error text when it
is a function. A syntax error never reaches here, and a store write already
done is outside the session's rollback — the same limits as a failed script.
-}
catchApply :: Ctx -> Fun -> Value -> Value -> Eval Value
catchApply ctx f x fallback
    | hasDual x = liftIO (severIO "catch") >> catchApply ctx f (stripDuals x) fallback
    | otherwise = do
        saved <- get
        r <- liftIO (runExceptT (runStateT (applyFun ctx f [x]) saved))
        case r of
            Right (v, env') -> put env' >> pure v
            Left e -> do
                put saved
                tick ctx
                case fallback of
                    VFun g -> applyFun ctx g [VText (renderError e)]
                    v -> pure v

{- | @outer[f;x;y]@: f applied between every item of x and every item of y,
the APL outer product and BQN Table as an explicit word call. Atoms keep
their rank: a scalar on one side gives a single row or column, not a
one-row matrix. The item budget keeps a careless outer table bounded.
-}
outerApply :: Ctx -> Fun -> Value -> Value -> Eval Value
outerApply ctx f x y
    | hasDual x || hasDual y = liftIO (severIO "outer") >> outerApply ctx f (stripDuals x) (stripDuals y)
    | otherwise = do
        tick ctx
        xs <- liftR (outerItems x)
        ys <- liftR (outerItems y)
        when (toInteger (length xs) * toInteger (length ys) > toInteger vectorLimit) $
            liftR (bad LimitErr "outer" "more than 50,000,000 items")
        let applyAt i j xi yj = do
                when (i `mod` 1024 == 0 && j == 0) (tick ctx)
                when (j `mod` 1024 == 0) (tick ctx)
                applyFun ctx f [xi, yj]
        case (isAtom x, isAtom y) of
            (True, True) -> applyFun ctx f [x, y]
            (True, False) ->
                mkList <$> mapM (\(j, yj) -> applyAt (0 :: Int) j x yj) (zip [0 :: Int ..] ys)
            (False, True) ->
                mkList <$> mapM (\(i, xi) -> applyAt i (0 :: Int) xi y) (zip [0 :: Int ..] xs)
            (False, False) -> do
                rows <- forM (zip [0 :: Int ..] xs) $ \(i, xi) ->
                    mkList <$> mapM (\(j, yj) -> applyAt i j xi yj) (zip [0 :: Int ..] ys)
                pure (mkList rows)
  where
    outerItems = \case
        VTable _ -> bad TypeErr "outer" "works on lists, vectors or atoms, not a table"
        VDict _ _ -> bad TypeErr "outer" "works on lists, vectors or atoms, not a dictionary"
        v -> Right (items v)

-- The columnar fast path for each: bind the whole column, run the body once,
-- and keep the answer when the body works on a column exactly as on each of
-- its items - every use of a parameter sitting inside a pointwise verb. A
-- body that indexes, counts, takes or sorts its parameter falls back to the
-- item at a time, which is always right.

-- | One application, or nothing: a trial that leaves the session as it was.
attempt :: Eval Value -> Eval (Maybe Value)
attempt act = do
    env <- get
    r <- liftIO (runExceptT (runStateT act env))
    case r of
        Right (v, env') -> put env' >> pure (Just v)
        Left _ -> put env >> pure Nothing

{- | Item i of a value, without building every item of a vector to reach
it. Item i of a dual is a dual of its own, with an edge that scatters
its gradient back into the whole at that position.
-}
nthValue :: Value -> Int -> Value
nthValue v i = case v of
    VDual d -> let w = dPrimal d in mkDualV (nthValue w i) [Back (Just d) [SRow i w]]
    VVec c -> colIndex c i
    _ -> items v !! i

{- | The items of a value as the folds and each see them: the items of a
dual are duals of their own, one edge each back to the whole.
-}
probeItems :: Value -> [Value]
probeItems v = case v of
    VDual d
        | countValue (dPrimal d) > 1 ->
            let w = dPrimal d
             in [mkDualV (nthValue w i) [Back (Just d) [SRow i w]] | (i, _) <- zip [0 ..] (items w)]
    _ -> items v

{- | The verbs that do to a whole column exactly what they do to each of its
items: the arithmetic and the comparisons, which lift item by item.
-}
pointwise1, pointwise2 :: S.Set Text
pointwise1 = S.fromList ["-", "%", "_", "~", "neg", "abs", "floor", "exp", "log", "sqrt", "sin", "cos", "tan", "tanh", "asin", "acos", "atan", "sinh", "cosh", "not"]
pointwise2 =
    S.fromList ["+", "-", "*", "%", "min", "max", "&", "|", "=", "<", ">", "~", "div", "mod", "in", "like", "xexp", "xlog"]

-- The words a dual may reach and keep its chain: the pointwise kernels
-- (which wrap it), the aggregates and mm (which have dual branches), and
-- the quiet words (whose answer carries no slope, so the dual detaches).
-- Anything else severs the chain, and grad falls back to the nudge.
slopeWords1, slopeWords2 :: S.Set Text
slopeWords1 = S.union pointwise1 (S.fromList ["@", "#", "null", "ord", "chr", "upper", "lower", "sum", "avg", "min", "max", "trans"])
slopeWords2 = S.union pointwise2 (S.fromList ["@", "#", "<>", "<=", ">=", "mm"])

{- | Whether a lambda body works on the whole column exactly as on each of
its items. Every use of a parameter must sit inside a pointwise verb;
anything not built of those verbs may mention neither a parameter nor a
name made from one (a constant reads the same under both readings, and
that is all it may do).
-}
fastSafe :: [Text] -> Expr -> Bool
fastSafe ps = go S.empty
  where
    pset = S.fromList ps
    go _ (ELit _) = True
    go known (EVar v) = S.member v known || notElem v ps
    go known (EVecLit es) = all (constish known) es
    go known (EMonad (EVar v) x) | S.member v pointwise1 = go known x
    go known (EMonad f x) = constish known f && constish known x
    go known (EDyad a (EVar v) b) | S.member v pointwise2 = go known a && go known b
    go known (EDyad a f b) = constish known a && constish known f && constish known b
    go known (ECall f as) = constish known f && all (constish known) as
    go _ (EAdverb _ _) = False
    go _ (ELambda _ _) = False
    go _ (EQuery _) = False
    go _ (EExplain _) = False
    go _ (ESave _) = False
    go _ (EDrop _) = False
    go known (EAssign n e) = go known e && go (S.insert n known) (EVar n)
    go known (ESeq es) = goSeq known es
    goSeq _ [] = False
    goSeq known [e] = go known e
    goSeq known (e : rest) = case e of
        EAssign n e' | go known e' -> goSeq (S.insert n known) rest
        _ -> go known e && goSeq known rest
    constish known e = all (\n -> not (S.member n pset) && not (S.member n known)) (exprNames e)

{- | Whether f applied to whole columns reads the same as applied to each
item: a pointwise primitive, or a lambda the static rule allows.
-}
fastForm :: Fun -> [Value] -> Bool
fastForm f args = case (f, args) of
    (FPrim v, [_]) -> S.member v pointwise1
    (FPrim v, [_, _]) -> S.member v pointwise2
    (FLambda ps body _, _) -> fastSafe ps body
    _ -> False

fastEach :: Ctx -> Fun -> [Value] -> (Int -> [Value]) -> Int -> Eval Value
fastEach ctx f wholeArgs itemArgs n
    | n < 4 = slow
    | not (fastForm f wholeArgs) = slow
    | otherwise =
        attempt (applyFun ctx f wholeArgs) >>= \case
            Just cand | countValue cand == n -> pure cand
            _ -> slow
  where
    slow = mkList <$> mapM go [0 .. n - 1]
      where
        go i = do
            when (i `mod` 1024 == 0) (tick ctx)
            applyFun ctx f (itemArgs i)

{- | The slope of a function at a point: how much its answer changes for a
small change in each number of the point, one at a time. The point may be a
number, a list of numbers, or lists of those; the answer has the same shape.
Each slope is measured by nudging that number up and down a little, so it is
an estimate, good to about eight figures for smooth functions.
-}
gradient :: Ctx -> Fun -> Value -> Eval Value
gradient ctx f point = do
    leaves <- maybe (liftR (bad TypeErr "grad" ("cannot take a slope at a " <> typeName point))) pure (leavesOf point)
    exactSlopes ctx f point >>= \case
        (Just slopes, _) -> pure slopes
        (Nothing, severed) -> do
            slopes <- nudgeSlopes ctx f point leaves
            note ctx (gradFallbackNote severed)
            pure slopes

{- | The exact slope: each part of the point is wrapped in a dual, the
function runs forward once, and the graph it made is walked backward —
one pass, whatever the number of parameters. Nothing when the chain was
severed on the way, with the names of the verbs that severed it: then the
slope is measured by nudging, as before.
-}
exactSlopes :: Ctx -> Fun -> Value -> Eval (Maybe Value, [Text])
exactSlopes ctx f point = do
    before <- liftIO severCounts
    let nargs = case f of
            FLambda ps _ _ -> length ps
            _ -> 1
        manyParts = countValue point > 1 && nargs > 1 && nargs == countValue point
        (args, parts) =
            if manyParts
                then let built = map dualize (items point) in (map fst built, concatMap snd built)
                else let (w, pp) = dualize point in ([w], pp)
    out <- applyFun ctx{ctxTrace = Nothing} f args
    after <- liftIO severCounts
    let severed =
            [ verb
            | (verb, n) <- M.toList after
            , n > M.findWithDefault 0 verb before
            ]
    case out of
        VDual dOut
            | null severed
            , 1 <- countValue (dPrimal dOut) ->
                (,severed) . Just <$> walkSlopes ctx dOut point parts
        _ -> pure (Nothing, severed)

{- | The quiet line a learner meets when @grad@ had to measure by nudging:
which verb broke the exact chain (when one did), and what the number above
is. One honest sentence, not a warning banner.
-}
gradFallbackNote :: [Text] -> Text
gradFallbackNote severed =
    "`grad` "
        <> why
        <> " — so it measured each number by nudging instead; the gradient above is that finite-difference estimate, good to about eight figures for smooth functions."
  where
    why = case severed of
        [] -> "could not carry a slope through the function's answer (a shape-only word detached it, or the answer does not depend on the point)"
        [one] -> "could not carry the chain through `" <> one <> "`"
        many -> "could not carry the chain through " <> T.intercalate ", " (map quoted many)
    quoted v = "`" <> v <> "`"

-- | Note a quiet teaching line under the result, when a surface keeps them.
note :: Ctx -> Text -> Eval ()
note ctx msg = forM_ (ctxNotes ctx) $ \ref -> liftIO (modifyIORef' ref (msg :))

{- | The point with each part wrapped in a dual, and each part's serial
and primal, in the order of the parts. A list of vectors is a matrix,
one part; a list of other things is parts a piece each.
-}
dualize :: Value -> (Value, [(Int, Value)])
dualize v = case v of
    VList xs
        | not (all vec xs) ->
            let built = map dualize (V.toList xs)
                ws = map fst built
                ps = concatMap snd built
             in (VList (V.fromList ws), ps)
    _ ->
        let d = mkDualV v []
            s = case d of
                VDual (Dual n _ _) -> n
                _ -> -1
         in (d, [(s, v)])
  where
    vec = \case
        VVec _ -> True
        _ -> False

{- | The backward walk: every dual the output can reach, processed so
that a node's gradient is complete before it passes its shares on —
depth-first from the output over the actual edges, a node emitted
after everything it fed. Serials only say who was made first; the
edges say who must wait for whom (a routing node is made before the
result that consumes it, but after the rows it routes to). A gradient
arriving at a wider place than its dual is spread across it, a wider
one summed down: how a bias's gradient becomes the sum over a batch.
-}
walkSlopes :: Ctx -> Dual -> Value -> [(Int, Value)] -> Eval Value
walkSlopes ctx out point parts = do
    let quiet = ctx{ctxTrace = Nothing}
        collect d m = case M.lookup (dSerial d) m of
            Just _ -> m
            Nothing -> foldl' (\mm b -> maybe mm (`collect` mm) (backTo b)) (M.insert (dSerial d) d m) (dBacks d)
        nodes = collect out M.empty
        -- a node's gradient is complete once everything it feeds has
        -- contributed; serials give that order (creation order, and a
        -- node is created only after everything it was made from has
        -- been demanded - the routing node's serial is forced at birth
        -- for exactly this reason)
        ordered = sortBy (comparing (Down . dSerial)) (M.elems nodes)
    final <-
        foldM
            ( \acc d -> do
                tick ctx
                let z = M.findWithDefault (zerosOf (dPrimal d)) (dSerial d) acc
                foldM
                    ( \a b -> case backTo b of
                        Just pD -> do
                            z1 <- applyOps quiet z (backOps b)
                            z2 <- shapeGrad quiet (dPrimal pD) z1
                            let old = M.findWithDefault (zerosOf (dPrimal pD)) (dSerial pD) a
                            new <- liftR (either (\e -> Left (err (errKind e) (errMessage e <> " [dual " <> T.pack (show (dSerial pD)) <> ", primal " <> typeName (dPrimal pD) <> "]"))) Right (addVPure old z2))
                            pure (M.insert (dSerial pD) new a)
                        Nothing -> pure a
                    )
                    acc
                    (dBacks d)
            )
            (M.singleton (dSerial out) (VFloat 1.0))
            ordered
    let grads = concatMap (\(s, p) -> toDoublesOf (M.findWithDefault (zerosOf p) s final)) parts
    pure (fst (rebuild point grads))

{- | A gradient shaped to the slot it joins: a scalar spreads across a
wider slot, every element taking it — which is how a bias's gradient
becomes the sum over a batch — and a wide one sums into a scalar slot.
-}
shapeGrad :: Ctx -> Value -> Value -> Eval Value
shapeGrad ctx slot z = case (countValue slot, countValue z) of
    (w, 1) | w > 1 -> pure (spread z slot)
    (1, w) | w > 1 -> applyFun ctx (FPrim "sum") [z]
    _ -> pure z

-- | z spread across a slot's shape, every element taking it.
spread :: Value -> Value -> Value
spread z slot = case slot of
    VList xs -> VList (V.fromList (map (spread z) (V.toList xs)))
    VVec c -> VVec (CFloat (U.replicate (colLen c) (scalarD z)))
    _ -> VFloat (scalarD z)

-- | The number of a scalar value, whatever kind it is.
scalarD :: Value -> Double
scalarD = \case
    VFloat d -> d
    VInt n -> fromIntegral n
    VBool b -> if b then 1 else 0
    _ -> 0

{- | A gradient added to what a slot holds. The shapes agree by the time
they get here ('shapeGrad' has seen to that); if they do not, the
length error is loud, never a silent drop.
-}
addVPure :: Value -> Value -> R Value
addVPure = lift2 "+" addCols

-- | Zero of a part's shape, all the way down.
zerosOf :: Value -> Value
zerosOf v = case v of
    VList xs -> VList (V.fromList (map zerosOf (V.toList xs)))
    _ -> case countValue v of
        1 -> VFloat 0.0
        n -> VVec (CFloat (U.replicate n 0.0))

-- | The steps of a share, applied with the language's own kernels.
applyOps :: Ctx -> Value -> [ShareOp] -> Eval Value
applyOps ctx = foldM applyShare
  where
    applyShare z = \case
        SMul v -> applyFun ctx (FPrim "*") [z, v]
        SDiv v -> applyFun ctx (FPrim "%") [z, v]
        SNeg -> applyFun ctx (FPrim "-") [z]
        SOuter v left -> do
            let m = fromIntegral (countValue z) :: Int64
                n = fromIntegral (countValue v) :: Int64
            if left
                then do
                    zc <- applyFun ctx (FPrim "reshape") [VVec (CInt (U.fromList [m, 1])), z]
                    vr <- applyFun ctx (FPrim "reshape") [VVec (CInt (U.fromList [1, n])), v]
                    applyFun ctx (FPrim "mm") [zc, vr]
                else do
                    zr <- applyFun ctx (FPrim "reshape") [VVec (CInt (U.fromList [1, m])), z]
                    vc <- applyFun ctx (FPrim "reshape") [VVec (CInt (U.fromList [n, 1])), v]
                    applyFun ctx (FPrim "mm") [vc, zr]
        SMm v left ->
            if left
                then applyFun ctx (FPrim "mm") [v, z]
                else applyFun ctx (FPrim "mm") [z, v]
        STrans -> liftR (transValue z)
        -- one position of the gradient, on its way to the row it belongs to
        STake i v -> pure (grab z i v)
        -- a gradient scattered back into the whole at one position: the
        -- slot keeps its own shape, a scalar spreads across it, the other
        -- positions are zeros
        SRow i v -> case v of
            VList rows
                | i < V.length rows ->
                    let fill = case countValue z of
                            1 -> spread z (rows V.! i)
                            _ -> z
                     in pure (VList (V.fromList [if j == i then fill else zerosOf r | (j, r) <- zip [0 ..] (V.toList rows)]))
            VVec c
                | colLen c > 1 ->
                    pure (VVec (CFloat (U.generate (colLen c) (\j -> if j == i then scalarD z else 0.0))))
            _ -> pure z
        -- a gradient that reached a dual through broadcasting is summed
        -- down to the dual's own shape
        SSumDown v -> case (countValue z, countValue v) of
            (w, 1) | w /= 1 -> applyFun ctx (FPrim "sum") [z]
            _ -> pure z
    -- item i of a plain gradient, shaped like v; zeros where there is none
    grab w i v = case w of
        VList ws -> fromMaybe (zerosOf (itemAt v i)) (ws V.!? i)
        VVec c -> colIndex c i
        _ -> w
    itemAt v n = case v of
        VList xs -> fromMaybe (VList V.empty) (xs V.!? n)
        VVec c -> colIndex c n
        atom -> atom

{- | The slope, measured: each number of the point is nudged up and down
and the answer's move is read. This is the path the exact walk falls
back to when a function reaches somewhere the chain cannot follow.
-}
nudgeSlopes :: Ctx -> Fun -> Value -> [Double] -> Eval Value
nudgeSlopes ctx f point leaves = do
    when (length leaves > 10000) (liftR (bad LimitErr "grad" "more than 10,000 numbers to vary"))
    let valueAt xs =
            applyFun ctx f [fst (rebuild point xs)] >>= \case
                VFloat d -> pure d
                VInt n -> pure (fromIntegral n)
                v -> liftR (bad TypeErr "grad" ("the function must give one number, not a " <> typeName v))
        nudged i x = [if j == i then x else y | (j, y) <- zip [0 :: Int ..] leaves]
    slopes <-
        mapM
            ( \(i, x) -> do
                let h = 1.0e-4 * max 1 (abs x)
                up <- valueAt (nudged i (x + h))
                down <- valueAt (nudged i (x - h))
                tick ctx
                pure ((up - down) / (2 * h))
            )
            (zip [0 ..] leaves)
    pure (fst (rebuild point slopes))

-- | The numbers a point is made of, all the way down.
leavesOf :: Value -> Maybe [Double]
leavesOf = \case
    VFloat d -> Just [d]
    VInt n -> Just [fromIntegral n]
    VVec (CFloat v) -> Just (U.toList v)
    VVec (CInt v) -> Just (map fromIntegral (U.toList v))
    VList xs -> concat <$> mapM leavesOf (V.toList xs)
    _ -> Nothing

{- | The same shape as the point, filled from a list of numbers; gives
back what is left over.
-}
rebuild :: Value -> [Double] -> (Value, [Double])
rebuild v xs = case v of
    VVec c -> let (mine, rest) = splitAt (colLen c) xs in (VVec (CFloat (U.fromList mine)), rest)
    VList items' ->
        let place (done, left) item = let (b, left') = rebuild item left in (b : done, left')
            (built, rest) = foldl place ([], xs) (V.toList items')
         in (VList (V.fromList (reverse built)), rest)
    _ -> case xs of
        (x : rest) -> (VFloat x, rest)
        [] -> (v, [])

{- | The numbers of a gradient value, whatever kind came back from the
walk: the arithmetic mixes ints, floats and masks.
-}
toDoublesOf :: Value -> [Double]
toDoublesOf = \case
    VFloat d -> [d]
    VInt n -> [fromIntegral n]
    VList xs -> concatMap toDoublesOf (V.toList xs)
    VVec c -> case c of
        CFloat w -> U.toList w
        CInt w -> map fromIntegral (U.toList w)
        CBool w -> [if b then 1 else 0 | b <- U.toList w]
        _ -> replicate (colLen c) 0
    _ -> []

-- | Does this function take exactly one argument?
takesOne :: Fun -> Bool
takesOne = \case
    FLambda ps _ _ -> length ps == 1
    FPrim name -> case M.lookup name prims of
        Just p -> isJust (monad p) && isNothing (dyad p)
        Nothing -> False
    FAdverb _ _ -> False
    -- combinators all accept one and two arguments
    FAtop{} -> False
    FOver{} -> False
    FBefore{} -> False
    FAfter{} -> False
    FSwap{} -> False
    FValences{} -> False
    FConstant{} -> False
    FChoose{} -> False
    FCells{} -> True

-- | The most rounds a repetition may take before it is called off.
roundLimit :: Int
roundLimit = 100000

{- | Apply a function to its own result, over and over. @how@ says when to
stop: a count, a test that must stay true, or nothing, meaning until the
answer stops changing. Gives the values along the way (when asked to keep
them) and the last one.
-}
repeated :: Ctx -> Fun -> Maybe Value -> Value -> Bool -> Eval ([Value], Value)
repeated ctx f how start keep = go (0 :: Int) start [start | keep]
  where
    go n cur seen = do
        tick ctx
        continue <- case how of
            Just (VInt k)
                | k < 0 -> liftR (bad TypeErr "/" "the number of times cannot be negative")
                | otherwise -> pure (fromIntegral n < k)
            Just (VFun test) ->
                applyFun ctx test [cur] >>= \case
                    VBool b -> pure b
                    VInt i -> pure (i /= 0)
                    v -> liftR (bad TypeErr "/" ("the test must give a boolean, not a " <> typeName v))
            Just v -> liftR (bad TypeErr "/" ("say how many times, or give a test; not a " <> typeName v))
            Nothing -> pure True
        if not continue
            then pure (reverse seen, cur)
            else do
                when (n >= roundLimit) (liftR (bad LimitErr "/" "did not settle after 100,000 rounds"))
                next <- applyFun ctx f [cur]
                case how of
                    Nothing | matchValue next cur -> pure (reverse seen, cur)
                    _ -> go (n + 1) next (if keep then next : seen else seen)

emptyFold :: Fun -> Value
emptyFold = \case
    FPrim "+" -> VInt 0
    FPrim "*" -> VInt 1
    _ -> VInt nullInt

{- | @+ * & |@ over a numeric vector run as one pass, with the same answer
the item-by-item fold would give (a null makes the result null).
-}
fastFold :: Fun -> Value -> Maybe Value
fastFold (FPrim p) (VVec c) = case (p, c) of
    ("+", CInt v) -> Just (ints 0 U.sum v)
    ("*", CInt v) -> Just (ints 1 U.product v)
    ("&", CInt v) -> Just (ints nullInt U.minimum v)
    ("|", CInt v) -> Just (ints nullInt U.maximum v)
    ("+", CFloat v) -> Just (VFloat (U.sum v))
    ("*", CFloat v) -> Just (VFloat (U.product v))
    ("&", CFloat v) -> Just (floats U.minimum v)
    ("|", CFloat v) -> Just (floats U.maximum v)
    _ -> Nothing
  where
    ints :: Int64 -> (U.Vector Int64 -> Int64) -> U.Vector Int64 -> Value
    ints empty f v
        | U.null v = VInt empty
        | U.elem nullInt v = VInt nullInt
        | otherwise = VInt (f v)
    floats f v
        | U.null v || U.any isNaN v = VFloat nullFloat
        | otherwise = VFloat (f v)
fastFold _ _ = Nothing

fastScan :: Fun -> Value -> Maybe Value
fastScan (FPrim p) (VVec c) = case (p, c) of
    ("+", CInt v) -> Just (VVec (CInt (U.scanl1' (nullInts (+)) v)))
    ("*", CInt v) -> Just (VVec (CInt (U.scanl1' (nullInts (*)) v)))
    ("&", CInt v) -> Just (VVec (CInt (U.scanl1' (nullInts min) v)))
    ("|", CInt v) -> Just (VVec (CInt (U.scanl1' (nullInts max) v)))
    ("+", CFloat v) -> Just (VVec (CFloat (U.scanl1' (+) v)))
    ("*", CFloat v) -> Just (VVec (CFloat (U.scanl1' (*) v)))
    ("&", CFloat v) -> Just (VVec (CFloat (U.scanl1' (nullFloats min) v)))
    ("|", CFloat v) -> Just (VVec (CFloat (U.scanl1' (nullFloats max) v)))
    _ -> Nothing
  where
    nullInts f a b = if a == nullInt || b == nullInt then nullInt else f a b
    nullFloats f a b = if isNaN a || isNaN b then nullFloat else f a b
fastScan _ _ = Nothing
