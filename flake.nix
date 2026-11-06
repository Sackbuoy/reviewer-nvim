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
        # cargo tests create throwaway git repos
        nativeCheckInputs = [pkgs.git];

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
      luacov_share = "${pkgs.luajitPackages.luacov}/share/lua/5.1";
      luacov_lib   = "${pkgs.luajitPackages.luacov}/lib/lua/5.1";

      # Busted --helper file, generated at nix-eval time so the path is a
      # stable absolute nix-store path regardless of working directory.
      #
      # Why --helper and not --coverage:
      #   busted --coverage injects luacov into the *outer* busted process
      #   (its own LuaJIT).  With `lua = "nlua"` in .busted, test code runs
      #   in a separate nlua (Neovim) subprocess; the outer process never
      #   executes test code, so nothing is tracked and stats are never written.
      #   --helper runs this file INSIDE the nlua process before any spec.
      #
      # Why VimLeavePre:
      #   Neovim's managed C-level shutdown may not invoke luacov's normal
      #   Lua atexit handler.  VimLeavePre is the reliable flush point.
      luacov_helper = pkgs.writeText "luacov-helper.lua" ''
        local ok, runner = pcall(require, "luacov.runner")
        if not ok then
          io.stderr:write("[coverage] luacov.runner not found: " .. tostring(runner) .. "\n")
          return
        end
        runner.init()
        vim.api.nvim_create_autocmd("VimLeavePre", {
          once     = true,
          callback = function() pcall(runner.shutdown) end,
        })
      '';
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

      apps.coverage = {
        type = "app";
        program = "${
          pkgs.writeShellScript "reviewer-coverage" ''
            export PATH="${pkgs.lib.makeBinPath [
              pkgs.luajitPackages.busted
              pkgs.luajitPackages.luacov
              pkgs.luajitPackages.nlua
            ]}:$PATH"
            export LUA_CPATH="${reviewer-native}/lib/?.so;;"
            export LUA_PATH="${luacov_share}/?.lua;${luacov_share}/?/init.lua;${luacov_lib}/?.lua;${luacov_lib}/?/init.lua;;"
            rm -f luacov.stats.out luacov.report.out
            busted --helper="${luacov_helper}" "$@"
            luacov
            echo ""
            cat luacov.report.out
          ''
        }";
      };

      checks.default =
        pkgs.runCommand "reviewer-nvim-tests" {
          nativeBuildInputs = [
            pkgs.neovim
            pkgs.luajitPackages.busted
            pkgs.luajitPackages.luacov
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
          pkgs.git

          pkgs.luajit
          pkgs.luajitPackages.busted
          pkgs.luajitPackages.luacov
          pkgs.luajitPackages.nlua

          pkgs.gh
          pkgs.glab
        ];

        shellHook = ''
          # ── Lua / Neovim test paths ─────────────────────────────────────────
          #
          # LUA_CPATH: local cargo build output first so iterating on the Rust
          # code works without a full `nix build`; nix-store version as fallback
          # so tests work even before the first `cargo build`.
          export LUA_CPATH="$(pwd)/target/debug/?.so;${reviewer-native}/lib/?.so;''${LUA_CPATH:+$LUA_CPATH;};;"

          # LUA_PATH: prepend luacov so nlua can find it for coverage runs.
          # Both share/ and lib/ are included; nixpkgs uses one or the other
          # depending on the package and nixpkgs vintage.
          export LUA_PATH="${luacov_share}/?.lua;${luacov_share}/?/init.lua;${luacov_lib}/?.lua;${luacov_lib}/?/init.lua;''${LUA_PATH:+$LUA_PATH;};;"

          # Convenience: stable nix-store path to the luacov helper file
          # used by busted --helper for in-process coverage tracking.
          export LUACOV_HELPER="${luacov_helper}"

          echo ""
          echo "  reviewer.nvim dev shell"
          echo "  ───────────────────────────────────────────"
          echo "  rustc  $(rustc --version)"
          echo "  gh     $(gh --version | head -1)"
          echo "  glab   $(glab --version)"
          echo "  nvim   $(nvim --version | head -1)"
          echo ""
          echo "  Tests"
          echo "    busted                                   run test suite"
          echo "    busted --helper=\$LUACOV_HELPER           run with coverage"
          echo "    luacov && cat luacov.report.out          generate report"
          echo ""
        '';
      };
    });
}
