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

        env.RUSTFLAGS =
          pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isDarwin
          "-C link-arg=-undefined -C link-arg=dynamic_lookup";

        installPhase = let
          target = pkgs.stdenv.hostPlatform.rust.rustcTarget;
          ext = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;
        in ''
          runHook preInstall
          mkdir -p $out/lib
          cp target/${target}/release/libreviewer_native${ext} $out/lib/libreviewer_native.so
          runHook postInstall
        '';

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

      apps.test = {
        type = "app";
        program = "${
          pkgs.writeShellScript "reviewer-busted" ''
            export PATH="${pkgs.lib.makeBinPath [
              pkgs.luajitPackages.busted
              pkgs.luajitPackages.nlua
            ]}:$PATH"
            export LUA_CPATH="${reviewer-native}/lib/?.so;;"
            exec busted "$@"
          ''
        }";
      };

      checks.default =
        pkgs.runCommand "reviewer-nvim-tests" {
          nativeBuildInputs = [
            pkgs.neovim
            pkgs.luajitPackages.busted
            pkgs.luajitPackages.nlua
          ];
        } ''
          export HOME=$(mktemp -d)
          export LUA_CPATH="${reviewer-native}/lib/?.so;;"
          cp -r ${self} src
          chmod -R u+w src
          cd src
          busted
          touch $out
        '';

      apps.default = {
        type = "app";
        program = "${
          pkgs.writeShellScript "reviewer-test" ''
            nvim --headless \
              --cmd "lua vim.opt.runtimepath:prepend('${self}')" \
              --cmd "lua package.cpath = '${reviewer-native}/lib/?.so;'..package.cpath" \
              -c "lua require('reviewer-nvim').cli_test_func()" \
              -c "q"
          ''
        }";
      };

      devShells.default = pkgs.mkShell {
        nativeBuildInputs = [pkgs.pkg-config];

        buildInputs = [
          rustToolchain

          pkgs.neovim

          pkgs.luajit
          pkgs.luajitPackages.busted
          pkgs.luajitPackages.nlua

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
          echo "  nvim   $(nvim --version)"
          echo ""
          echo ""
        '';
      };
    });
}
