{
  description = "reviewer-nvim — Neovim plugin for GitHub/GitLab code reviews";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    rust-overlay,
    flake-utils,
  }:
    flake-utils.lib.eachDefaultSystem (system: let
      overlays = [(import rust-overlay)];
      pkgs = import nixpkgs {inherit system overlays;};
      rustVersion = "1.90.0";

      rustToolchain = pkgs.rust-bin.stable.${rustVersion}.default.override {
        extensions = ["rust-src" "clippy" "rustfmt"];
      };

      rustPlatform = pkgs.makeRustPlatform {
        cargo = rustToolchain;
        rustc = rustToolchain;
      };

      reviewer-native = rustPlatform.buildRustPackage {
        pname = "reviewer-native";
        version = "0.1.0";
        src = ./.;
        cargoLock.lockFile = ./Cargo.lock;

        nativeBuildInputs = [pkgs.pkg-config];
        buildInputs = [pkgs.luajit];

        meta = {
          description = "Native Rust backend for reviewer.nvim";
          license = pkgs.lib.licenses.mit;
          maintainers = [];
        };
      };
    in {
      packages = {
        default = reviewer-native;
        inherit reviewer-native;
      };

      apps.default = {
        type = "app";
        program = "${pkgs.runCommand "testrun" {} ''
          mkdir -p $out/bin
          cp ${./test.sh} $out/bin/testrun
          chmod +x $out/bin/testrun
        ''}/bin/testrun";
      };

      devShells.default = pkgs.mkShell {
        nativeBuildInputs = [pkgs.pkg-config];

        buildInputs = [
          rustToolchain

          pkgs.luajit

          pkgs.gh
          pkgs.glab
        ];

        shellHook = ''
          echo ""
          echo "  reviewer.nvim dev shell"
          echo "  ───────────────────────────────────────────"
          echo "  rustc  $(rustc --version)"
          echo "  gh     $(gh --version | head -1)"
          echo "  glab   $(glab --version)"
          echo ""
          echo ""
        '';
      };
    });
}
