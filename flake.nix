{
  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
      ];
      forAllSystems =
        f: nixpkgs.lib.genAttrs supportedSystems (system: f system nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (
        system: pkgs: rec {
          hcpu_shogi = pkgs.callPackage ./package.nix { };
          default = hcpu_shogi;
        }
      );

      checks = forAllSystems (system: pkgs: self.packages.${system}.hcpu_shogi.passthru.tests);

      formatter = forAllSystems (system: pkgs: pkgs.nixfmt-tree);

      devShells = forAllSystems (
        system: pkgs: {
          default = pkgs.mkShell {
            inputsFrom = [ self.packages.${system}.hcpu_shogi ];
            buildInputs = with pkgs; [
              bashInteractive
              nixd
              nixfmt
              nixfmt-tree
            ];
          };
        }
      );
    };
}
