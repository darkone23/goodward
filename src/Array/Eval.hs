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
import Control.Monad (foldM, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT, throwE)
import Control.Monad.Trans.State.Strict (StateT, get, modify', put, runStateT)
import Data.IORef (IORef, modifyIORef', newIORef, readIORef)
import Data.Int (Int64)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust, isNothing)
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
    , ctxTrace :: Maybe (IORef [(Expr, Value)])
    {- ^ when set, each application made by the expression itself is noted
    here with its value, newest first: the steps of the evaluation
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
    , ("neg", "{-x}")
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
        fv <- eval ctx f
        apply1 ctx fv xv >>= step ctx e
    e@(EDyad x f y) -> do
        yv <- eval ctx y
        xv <- eval ctx x
        fv <- eval ctx f
        apply2 ctx fv xv yv >>= step ctx e
    -- everything around them
    ELit v -> pure v
    EVar name -> resolve ctx name
    EVecLit es -> mkList . reverse <$> mapM (eval ctx) (reverse es)
    EAdverb a f ->
        eval ctx f >>= \case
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
        fv <- eval ctx f
        r <- case (fv, vs) of
            (VFun fn, _) -> tick ctx >> applyFun ctx fn vs
            (_, [i]) -> liftR (indexValue fv i)
            _ -> liftR (bad RankErr "[]" ("a " <> typeName fv <> " takes one index"))
        step ctx e r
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
step :: Ctx -> Expr -> Value -> Eval Value
step ctx e v = do
    mapM_ (\ref -> liftIO (modifyIORef' ref ((e, v) :))) (ctxTrace ctx)
    pure v

adverbName :: Adverb -> Text
adverbName = \case Over -> "/"; Scan -> "\\"; Each -> "'"

-- | A name is a session binding, a primitive, or a stored table, in that order.
resolve :: Ctx -> Text -> Eval Value
resolve ctx name = do
    env <- get
    case M.lookup name env of
        Just v -> pure v
        Nothing
            | M.member name prims || name == "load" -> pure (VFun (FPrim name))
            | name == "tables" -> VVec . CText . V.fromList <$> liftStore (storeTables (ctxStore ctx))
            | otherwise ->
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
    (FPrim "?", [c, a, b]) -> liftR (chooseValue c a b)
    (FPrim name, [x]) -> case M.lookup name prims >>= monad of
        Just f -> liftR (f x)
        Nothing -> liftR (bad NyiErr name "no meaning with one argument")
    (FPrim name, [x, y]) -> case M.lookup name prims >>= dyad of
        Just f -> liftR (f x y)
        Nothing -> liftR (bad NyiErr name "no meaning with two arguments")
    (FPrim name, _) -> liftR (bad RankErr name "takes one or two arguments")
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
        Nothing -> case items x of
            [] -> pure (emptyFold f)
            (i : is) -> foldM (\acc j -> applyFun ctx f [acc, j]) i is
    (FAdverb Over f, [x, y]) -> foldM (\acc j -> applyFun ctx f [acc, j]) x (items y)
    (FAdverb Scan f, [x]) -> case fastScan f x of
        Just v -> pure v
        Nothing -> case items x of
            [] -> pure x
            (i : is) -> mkList . reverse <$> foldM (\acc j -> (: acc) <$> applyFun ctx f [headOr i acc, j]) [i] is
    (FAdverb Scan f, [x, y]) -> mkList . drop 1 . reverse <$> foldM (\acc j -> (: acc) <$> applyFun ctx f [headOr x acc, j]) [x] (items y)
    (FAdverb a _, _) -> liftR (bad RankErr (adverbName a) "takes one or two arguments")
  where
    headOr d = \case (h : _) -> h; [] -> d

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

-- | Item i of a value, without building every item of a vector to reach it.
nthValue :: Value -> Int -> Value
nthValue v i = case v of
    VVec c -> colIndex c i
    _ -> items v !! i

{- | The verbs that do to a whole column exactly what they do to each of its
items: the arithmetic and the comparisons, which lift item by item.
-}
pointwise1, pointwise2 :: S.Set Text
pointwise1 = S.fromList ["-", "%", "_", "~", "neg", "abs", "floor", "exp", "log", "sqrt", "sin", "cos", "not"]
pointwise2 =
    S.fromList ["+", "-", "*", "%", "min", "max", "&", "|", "=", "<", ">", "~", "div", "mod", "in", "like", "xexp", "xlog"]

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
    slow = mkList <$> mapM (applyFun ctx f . itemArgs) [0 .. n - 1]

{- | The slope of a function at a point: how much its answer changes for a
small change in each number of the point, one at a time. The point may be a
number, a list of numbers, or lists of those; the answer has the same shape.
Each slope is measured by nudging that number up and down a little, so it is
an estimate, good to about eight figures for smooth functions.
-}
gradient :: Ctx -> Fun -> Value -> Eval Value
gradient ctx f point = do
    leaves <- maybe (liftR (bad TypeErr "grad" ("cannot take a slope at a " <> typeName point))) pure (leavesOf point)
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
  where
    leavesOf = \case
        VFloat d -> Just [d]
        VInt n -> Just [fromIntegral n]
        VVec (CFloat v) -> Just (U.toList v)
        VVec (CInt v) -> Just (map fromIntegral (U.toList v))
        VList xs -> concat <$> mapM leavesOf (V.toList xs)
        _ -> Nothing
    -- the same shape as the point, filled from a list of numbers; gives back what is left over
    rebuild v xs = case v of
        VVec c -> let (mine, rest) = splitAt (colLen c) xs in (VVec (CFloat (U.fromList mine)), rest)
        VList items' ->
            let place (done, left) item = let (b, left') = rebuild item left in (b : done, left')
                (built, rest) = foldl place ([], xs) (V.toList items')
             in (VList (V.fromList (reverse built)), rest)
        _ -> case xs of
            (x : rest) -> (VFloat x, rest)
            [] -> (v, [])

-- | Does this function take exactly one argument?
takesOne :: Fun -> Bool
takesOne = \case
    FLambda ps _ _ -> length ps == 1
    FPrim name -> case M.lookup name prims of
        Just p -> isJust (monad p) && isNothing (dyad p)
        Nothing -> False
    FAdverb _ _ -> False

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
