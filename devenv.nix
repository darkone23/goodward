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
    pkgs.playwright-driver.browsers-chromium
  ];
  env.PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers-chromium}";
}
