{
  description = "Goodward: a small array language over DuckDB, with a web console";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" "x86_64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAll (pkgs: {
        # the program, also reachable by the short name `gw`
        default = (pkgs.haskellPackages.callCabal2nix "goodward" ./. { }).overrideAttrs (old: {
          postInstall = (old.postInstall or "") + ''
            ln -s goodward $out/bin/gw
          '';
        });
      });
    };
}
