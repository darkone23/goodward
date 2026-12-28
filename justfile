# Run these inside `devenv shell`.

default:
    @just --list

# Compile everything
build:
    cabal build all

# Run the tests; warnings fail the build
test *args:
    cabal test --test-show-details=direct --ghc-options=-Werror {{args}}

# Serve the console on the loopback address (HOST picks the interface)
run:
    cabal run goodward -- serve

# Serve the console on the tailnet (HOST=ts finds the Tailscale address)
serve-ts:
    HOST=ts cabal run goodward -- serve

# Check the language against its definition
check:
    cabal run -v0 goodward -- check spec/conformance.txt

# Solve the first fifteen Project Euler problems, with the time each takes
euler:
    cabal run -v0 goodward -- check --times examples/euler.txt

# Check the real-pixel Fashion-MNIST files (needs just fetch-fashion)
check-fashion:
    cabal run -v0 goodward -- check --data examples/softmax-fashion.txt
    cabal run -v0 goodward -- check --data examples/mlp-fashion.txt

# Check the console's examples against values known from outside
examples:
    cabal run -v0 goodward -- check spec/examples.txt

# Everything that says the project is healthy, in one command
verify:
    fourmolu --mode check src app test
    hlint src app test
    just build
    just test
    just check
    just examples
    just euler

# A prompt at the terminal, on the same data file as the web console
repl:
    cabal run -v0 goodward -- repl

# Set up Node/Playwright browser tests (once per checkout; devenv provides
# PLAYWRIGHT_BROWSERS_PATH, so this only downloads a browser outside devenv)
browser-install:
    npm ci
    @if [ -z "${PLAYWRIGHT_BROWSERS_PATH:-}" ]; then npx playwright install chromium; fi

# Run the headless browser interaction tests against a dedicated temporary server
browser-test:
    cabal build all
    @export CHROMIUM_PATH=${CHROMIUM_PATH:-$(command -v chromium || true)}; npm run browser:test

# Build the packaged binary at result/bin/goodward
package:
    nix build path:.

fmt:
    fourmolu -i src app test

lint:
    hlint src app test

# Regenerate the sample tables (trades, syms, auctions, sequences) from the fixed seed
reset-data:
    cabal run -v0 goodward -- reset-data

# Download IMDb's public title files (personal, non-commercial use) and import them as `titles`
fetch-movies:
    mkdir -p data/downloads
    [ -f data/downloads/title.basics.tsv.gz ] || curl -fL --retry 3 -o data/downloads/title.basics.tsv.gz https://datasets.imdbws.com/title.basics.tsv.gz
    [ -f data/downloads/title.ratings.tsv.gz ] || curl -fL --retry 3 -o data/downloads/title.ratings.tsv.gz https://datasets.imdbws.com/title.ratings.tsv.gz
    cabal run -v0 goodward -- import-movies data/downloads

# Download Fashion-MNIST (MIT licence) and import it as `fashion` and
# `fashion_test`. Two homes for the files, tried in order: the project's
# own bucket, then the GitHub mirror, because the bucket has been seen
# to answer 404 for a while and come back.
fetch-fashion:
    mkdir -p data/downloads/fashion
    for f in train-images-idx3-ubyte train-labels-idx1-ubyte t10k-images-idx3-ubyte t10k-labels-idx1-ubyte; do \
      if [ ! -f data/downloads/fashion/$f ]; then \
        curl -fsL --retry 3 -o data/downloads/fashion/$f.gz http://fashion-mnist.s3-website.eu-central-1.amazonaws.com/$f.gz \
        || curl -fsL --retry 3 -o data/downloads/fashion/$f.gz https://raw.githubusercontent.com/zalandoresearch/fashion-mnist/master/data/fashion/$f.gz; \
        gunzip data/downloads/fashion/$f.gz; \
      fi; \
    done
    cabal run -v0 goodward -- import-images data/downloads/fashion

# Time the queries and workloads the speed target is stated for. Every
# command runs against GOODWARD_DATA (default data/goodward.duckdb); the
# sample tables are created on demand, and optional `titles` is not used.
bench:
    # Flagship grouped queries over the sample tables (pushed into DuckDB
    # by the planner): low-cardinality group-by aggregates, a filtered
    # group-by, and a dictionary-valued aggregate keyed by exchange.
    cabal run -v0 goodward -- time 'select avg price by sym from trades'
    cabal run -v0 goodward -- time 'select sum size by sym from trades where date=2026.01.05'
    cabal run -v0 goodward -- time 'select rate: avg won by exchange from auctions'
    # High-cardinality grouping: count each distinct price, the shape of a
    # market profile over the trade tape.
    cabal run -v0 goodward -- time 'select n: count price by price from trades'
    # Little Learner / d2l training step: a large non-square matrix product
    # (784 features by 128 hidden, then 128 by 10 classes), and a square
    # 128 by 128 product that fits in cache for comparison.
    cabal run -v0 goodward -- time 'a: (784 128) reshape 0.0+til 100352; b: (128 10) reshape 0.0+til 1280; a mm b'
    cabal run -v0 goodward -- time 'a: (128 128) reshape 0.0+til 16384; a mm a'
    # Kayser/Fourier harmonic analysis: 128 frequency bins, each a trig
    # sum over 4096 samples.
    cabal run -v0 goodward -- time "v: 0.01*til 4096; k: 0.02*til 128; sum {+/ v*cos x*v}'k"
    # Gann-style trading backtest from examples/gann.txt: a seeded price
    # walk, a ten-day moving-average trend rule, and its total return over
    # a hundred seeds.
    cabal run -v0 goodward -- time "sg: {[seed;n] m: (n+1) div 2; r: rand[seed;2*m]; b: 0=(til 2*m) mod 2; u: r@&b; v: r@&~b; n#(((sqrt -2*log u)*cos 6.283185307179586*v),((sqrt -2*log u)*sin 6.283185307179586*v))}; walk: {[seed;n] 100+sums 0.5+sg[seed;n]}; ruleRet: {[seed] w: walk[seed;250]; ret: w%prev w; pos: w>10 mavg w; sum ret*pos}; sum ruleRet'1+til 100"
