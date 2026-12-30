{ pkgs, ... }:
let
  # Every Haskell dependency comes from nixpkgs, so cabal downloads nothing
  # and the shell builds with the same versions as `just package`.
  ghc = pkgs.haskellPackages.ghcWithPackages (p: with p; [
    duckdb-simple duckdb-ffi
    servant-server warp wai lucid2 http-api-data http-types http-media
    megaparsec vector vector-algorithms text bytestring containers
    unordered-containers hashable time splitmix aeson file-embed async
    directory filepath
    hspec hspec-wai wai-extra hedgehog hspec-hedgehog temporary
  ]);
  playwrightBrowsers = pkgs.playwright-driver.browsers-chromium;
  playwrightChromium =
    let
      entries = playwrightBrowsers.passthru.entries;
      key = builtins.head (builtins.filter (n: builtins.match "chromium-[0-9]+" n != null) (builtins.attrNames entries));
    in
    "${entries.${key}}/chrome-linux64/chrome";
in
{
  packages = [
    ghc
    pkgs.cabal-install
    pkgs.haskell-language-server
    pkgs.haskellPackages.fourmolu
    pkgs.hlint
    pkgs.just
    pkgs.duckdb
    pkgs.curl
    pkgs.nodejs
    playwrightBrowsers
  ];
  env.PLAYWRIGHT_BROWSERS_PATH = "${playwrightBrowsers}";
  # Impeccable's screenshot tool finds a browser on its own, but the
  # unpatched download in ~/.cache lacks NixOS libraries; point it at the
  # same Nix-built Chromium the browser suite uses.
  env.IMPECCABLE_BROWSER = playwrightChromium;
  env.CHROME_PATH = playwrightChromium;
  env.PUPPETEER_EXECUTABLE_PATH = playwrightChromium;
}
