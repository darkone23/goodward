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

# Time the queries the speed target is stated for
bench:
    cabal run -v0 goodward -- time 'select avg price by sym from trades'
    cabal run -v0 goodward -- time 'select sum size by sym from trades where date=2026.01.05'
    cabal run -v0 goodward -- time 'select rate: avg won by exchange from auctions'
