{
  description = "Limitless - a batteries-included OpenCode workspace";

  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    let
      systems = nixpkgs.lib.intersectLists flake-utils.lib.defaultSystems nixpkgs.lib.systems.flakeExposed;
    in
    flake-utils.lib.eachSystem systems (
      system:
      let
        pkgs = import nixpkgs { inherit system; };
        dependencies = import ./nix/packages/workspace-dependencies.nix { inherit pkgs; };
        mkOpenCodePlugin = import ./nix/lib/mk-opencode-plugin.nix { inherit pkgs dependencies; };
        skillsPackage = pkgs.runCommand "limitless-skills" { } ''
          mkdir -p $out
          cp -r ${./opencode/skills}/. $out/
        '';
        agentsPackage = pkgs.runCommand "limitless-opencode-agents" { } ''
          mkdir -p $out
          cp -r ${./opencode/agents}/. $out/
        '';
      in
      {
        formatter = pkgs.nixfmt;
        packages = {
          skills = skillsPackage;
          opencode-agents = agentsPackage;
          anthropic-auth = import ./plugins/anthropic-auth/package.nix { inherit pkgs; };
          browse = pkgs.callPackage ./nix/packages/browse.nix { };
          limitless = import ./plugins/limitless/package.nix { inherit pkgs mkOpenCodePlugin; };
          t3-integration = import ./clients/t3/packaging/integration.nix { inherit mkOpenCodePlugin; };
          opencode = import ./nix/packages/opencode.nix { inherit pkgs; };
        }
        // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          t3 = pkgs.callPackage ./clients/t3/packaging/package.nix { };
        }
        // pkgs.lib.optionalAttrs (system == "x86_64-linux") {
          opencode-desktop = pkgs.callPackage ./clients/opencode-desktop/package.nix {
            opencode = self.packages.${system}.opencode;
          };
          t3-desktop = pkgs.callPackage ./clients/t3/packaging/desktop.nix {
            t3 = self.packages.${system}.t3;
          };
        };
        checks =
          (import ./nix/tests/home.nix { inherit pkgs self agentsPackage; })
          // {
            darwin-desktops = import ./nix/tests/darwin-desktops.nix { inherit pkgs; };
            limitless-dependencies = import ./nix/tests/limitless-dependencies.nix {
              inherit pkgs dependencies;
            };
          }
          // pkgs.lib.optionalAttrs (system == "x86_64-linux") {
            opencode-desktop = self.packages.${system}.opencode-desktop;
            desktop-launchers = import ./nix/tests/desktop-launchers.nix {
              inherit pkgs;
              desktops = [
                {
                  package = self.packages.${system}.opencode-desktop;
                  commands = [
                    "code"
                    "cursor"
                    "xdg-open"
                    "zed"
                  ];
                }
                {
                  package = self.packages.${system}.t3-desktop;
                  commands = [ "xdg-open" ];
                }
              ];
            };
            t3-desktop = import ./clients/t3/packaging/tests/desktop.nix {
              inherit pkgs;
              package = self.packages.${system}.t3-desktop;
            };
          }
          // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            openai-catalog = import ./nix/tests/openai-catalog.nix {
              inherit pkgs;
              opencode = self.packages.${system}.opencode;
              limitless = self.packages.${system}.limitless;
            };
            t3-browser = import ./clients/t3/packaging/tests/browser.nix {
              inherit pkgs;
              package = self.packages.${system}.t3;
            };
          };
        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            actionlint
            bun
            deadnix
            markdownlint-cli2
            nodejs_22
            node-gyp
            nixfmt
            python3
            pkg-config
            ripgrep
            statix
          ];
        };
      }
    )
    // {
      homeModules.default = import ./nix/modules/home.nix { inherit self; };
      darwinModules.default = ./nix/modules/darwin.nix;
      overlays.default = final: _prev: {
        abilities-skills = self.packages.${final.stdenv.hostPlatform.system}.skills;
        abilities-opencode-agents = self.packages.${final.stdenv.hostPlatform.system}.opencode-agents;
        opencode-anthropic-auth = self.packages.${final.stdenv.hostPlatform.system}.anthropic-auth;
        opencode-limitless = self.packages.${final.stdenv.hostPlatform.system}.limitless;
      };
    };
}
