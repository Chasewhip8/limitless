{
  pkgs,
  self,
  agentsPackage,
}:
let
  inherit (pkgs) lib;
  packages = self.packages.${pkgs.stdenv.hostPlatform.system};
  fileOption = lib.mkOption {
    type = lib.types.attrsOf lib.types.attrs;
    default = { };
    apply = lib.mapAttrs (
      name: file:
      file
      // lib.optionalAttrs (file ? text && !(file ? source)) {
        source = pkgs.writeText (builtins.baseNameOf name) file.text;
      }
    );
  };
  homeStubs = { config, ... }: {
    options = {
      assertions = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = [ ];
      };
      warnings = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
      home = {
        file = fileOption;
        packages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
        };
        shellAliases = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
        };
        homeDirectory = lib.mkOption {
          type = lib.types.str;
          default = "/home/test";
        };
        profileDirectory = lib.mkOption {
          type = lib.types.str;
          default = "/home/test/.nix-profile";
        };
      };
      xdg =
        lib.genAttrs [ "configHome" "dataHome" "stateHome" "cacheHome" ] (
          name:
          lib.mkOption {
            type = lib.types.str;
            default = "/home/test/${name}";
          }
        )
        // {
          configFile = fileOption;
        };
      systemd.user = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = pkgs.stdenv.hostPlatform.isLinux;
        };
        startServices = lib.mkOption {
          type = lib.types.bool;
          default = true;
        };
        services = lib.mkOption {
          type = lib.types.attrsOf lib.types.attrs;
          default = { };
        };
      };
      programs.git = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        ignores = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
      };
    };
    config.home.file = lib.mapAttrs' (
      name: file: lib.nameValuePair "${config.xdg.configHome}/${name}" file
    ) config.xdg.configFile;
  };
  evaluateWith =
    settings: extraModules:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        (import ../modules/home.nix { inherit self; })
        homeStubs
        { programs.limitless = lib.recursiveUpdate { enable = true; } settings; }
      ]
      ++ extraModules;
    };
  evaluate = settings: evaluateWith settings [ ];
  opencodeJson = home: home.config.xdg.configFile."opencode/opencode.json".text;
  rendered = home: builtins.fromJSON (builtins.unsafeDiscardStringContext (opencodeJson home));
  valid = home: lib.all (entry: entry.assertion) home.config.assertions;

  # Mirrors OpenCode's ordered permission evaluation: the last matching rule wins.
  matches =
    pattern: value:
    builtins.match (builtins.replaceStrings [ "\\*" "\\?" ] [ ".*" "." ] (
      lib.escapeRegex pattern
    )) value != null;
  effectFor =
    rules: action: resource:
    lib.foldl' (
      effect: rule:
      if matches rule.action action && matches rule.resource resource then rule.effect else effect
    ) "ask" rules;
  agentEffect =
    configuration: agent: action:
    effectFor (
      configuration.permissions ++ (configuration.agents.${agent}.permissions or [ ])
    ) action "*";

  defaults = evaluate { };
  desktopSettings = {
    opencode.desktop.enable = true;
    t3.desktop.enable = true;
  };
  desktopsOnly = evaluate (desktopSettings // { enable = false; });
  desktopMismatch = pkgs.runCommand "desktop-mismatch-0" { version = "0"; } ''
    mkdir -p "$out"
  '';
  disabled = evaluate { enable = false; };
  connected = evaluate {
    opencode.settings.plugins = [
      "*"
      "opencode.browser"
    ];
    mcp.servers = {
      atlassian.preset = "atlassian";
      notion-work.preset = "notion";
      notion-personal = {
        preset = "notion";
        readTools = [ "notion-search" ];
      };
      sentry.preset = "sentry";
      linear.preset = "linear";
      slack-work = {
        preset = "slack";
        settings.oauth.client_id = "test-slack-client";
        settings.oauth.client_secret = "{file:/run/agenix/test-slack-client-secret}";
      };
      drive-work = {
        preset = "google-drive";
        settings.oauth.client_id = "test-google-client";
      };
      docs-work = {
        preset = "google-docs";
        settings.oauth.client_id = "test-google-client";
      };
      gh = {
        preset = "github";
        settings = {
          oauth = false;
          headers.Authorization = "Bearer {env:TEST_GITHUB_TOKEN}";
        };
      };
    };
    opencode.settings.mcp.servers.custom = {
      type = "local";
      command = [ "test-mcp" ];
    };
  };
  connectedConfig = rendered connected;
  readWriteAgents = [
    "limitless"
    "review"
    "oracle"
    "worker"
  ];
  connectedEffect = agentEffect connectedConfig;
  withServers = servers: evaluate { mcp.servers = servers; };

  browseStub = pkgs.writeShellScriptBin "browse" "";
  browseHome = evaluate {
    mcp.browse = {
      enable = true;
      package = browseStub;
    };
  };
  browseConfig = rendered browseHome;
  browseEffect = agentEffect browseConfig;

  supervised = evaluate {
    opencode.service = {
      enable = true;
      port = 4096;
    };
  };
  serviceUnit = supervised.config.systemd.user.services.opencode;
  supervisedWithoutSkills = evaluate {
    opencode.service.enable = true;
    skills.enable = false;
  };
  installedSkills = home: home.config.xdg.configFile."opencode/skills".source;
  # A literal path exercises the copy into the store that consumer paths need.
  withExtraSkills = evaluate {
    skills = {
      package = pkgs.emptyDirectory;
      extraDirectories = [
        ../../opencode/skills
        (pkgs.writeTextDir "extra-skill/SKILL.md" "extra")
      ];
    };
  };
  withDuplicateSkills = evaluate {
    skills.extraDirectories = [ (pkgs.writeTextDir "commit-and-pr/SKILL.md" "duplicate") ];
  };
  customXdg = evaluateWith { opencode.service.enable = pkgs.stdenv.hostPlatform.isLinux; } [
    { xdg.configHome = "/home/test/preferences"; }
  ];
  t3RuntimeHome = evaluate { plugins.anthropicAuth.enable = false; };
  t3Supervised = evaluate {
    t3.enable = true;
    opencode.service.enable = true;
  };
  t3Unit = t3Supervised.config.systemd.user.services.t3code;
  t3Standalone = evaluate { t3.enable = true; };
  t3Custom = evaluate {
    t3 = {
      enable = true;
      port = 3883;
      baseDir = "/home/test/T3 data";
      opencode.enable = false;
    };
    opencode.service.enable = true;
  };

  cliProbePackage = pkgs.writeShellScriptBin "opencode" ''
    exec ${lib.getExe pkgs.jq} --null-input \
      --argjson settings "''${OPENCODE_CLI_CONFIG_CONTENT:-null}" \
      --arg disableClaudeCode "''${OPENCODE_DISABLE_CLAUDE_CODE:-}" \
      --arg claudeCodeVersion "''${ANTHROPIC_CLAUDE_CODE_VERSION:-}" \
      --args '{settings: $settings, disableClaudeCode: $disableClaudeCode, claudeCodeVersion: $claudeCodeVersion, arguments: $ARGS.positional}' -- "$@"
  '';
  cliDefaults = evaluate { opencode.package = cliProbePackage; };
  cliCustom = evaluate {
    plugins.anthropicAuth.claudeCodeVersion = "2.1.281";
    opencode = {
      package = cliProbePackage;
      disableClaudeCode = true;
      cliSettings = {
        attention.sounds.permission = "/tmp/opencode/permission's sound.wav";
        theme.name = "tokyonight";
      };
    };
  };
  launcherOf = home: "${home.config.programs.limitless._generated.opencodePackage}/bin/opencode";
  t3Launcher = lib.findFirst (
    package: package.name == "opencode-t3"
  ) (throw "Missing opencode-t3 launcher") t3RuntimeHome.config.home.packages;
in
{
  browse-client =
    assert lib.assertMsg (
      valid browseHome
      &&
        browseConfig.mcp.servers.browse == {
          type = "local";
          command = [
            "${browseStub}/bin/browse"
            "mcp"
          ];
        }
      && lib.elem browseStub browseHome.config.home.packages
      && !((rendered defaults).mcp.servers ? browse)
    ) "browse must launch the configured CLI's MCP server and put that CLI on PATH only when enabled";
    assert lib.assertMsg (
      lib.all (agent: browseEffect agent "browse_navigate" == "allow") readWriteAgents
      && browseEffect "research" "browse_navigate" == "deny"
    ) "browse must stay available to read/write agents and denied to Research";
    assert lib.assertMsg (
      !(valid (evaluate {
        mcp.browse.enable = true;
        opencode.settings.mcp.servers.browse = {
          type = "local";
          command = [ "browse" ];
        };
      }))
    ) "A native browse server must not silently replace the managed connection";
    pkgs.runCommand "browse-client-check" { } ''touch "$out"'';
  home-module =
    assert lib.assertMsg (valid defaults && valid connected) "valid configuration failed assertions";
    assert lib.assertMsg (lib.all
      (
        name:
        !(valid (evaluate {
          opencode.settings.agents.${name}.model = "openai/gpt-6-astra#xhigh";
        }))
      )
      [
        "oracle-design"
        "oracle-solve"
      ]
    ) "retired Oracle overrides must fail with migration guidance";
    assert lib.assertMsg (
      disabled.config.home.file == { }
      && disabled.config.home.packages == [ ]
      && disabled.config.home.shellAliases == { }
      && disabled.config.systemd.user.services == { }
    ) "a disabled module changed the home configuration";
    assert lib.assertMsg (lib.all
      (action: lib.all (name: connectedEffect name action == "allow") (readWriteAgents ++ [ "research" ]))
      [
        "notion-work_notion-fetch"
        "notion-personal_notion-search"
        "atlassian_getJiraIssue"
        "drive-work_search_files"
        "docs-work_read_doc"
        "sentry_search_issues"
        "gh_pull_request_read"
        "github_clone"
      ]
    ) "audited MCP reads and local investigation tools must stay available to support agents";
    assert lib.assertMsg
      (lib.all
        (
          action:
          lib.all (name: connectedEffect name action == "allow") readWriteAgents
          && connectedEffect "research" action == "deny"
        )
        [
          "notion-work_notion-create-pages"
          "notion-work_new-tool"
          "notion-personal_notion-fetch"
          "atlassian_editJiraIssue"
          "slack-work_unaudited"
          "drive-work_create_file"
          "drive-work_share_file"
          "docs-work_update_doc"
          "sentry_execute_sentry_tool"
          "gh_create_pull_request"
          "linear_unknown-tool"
          "custom_write"
        ]
      )
      "MCP tools outside each connection's read list must be available to read/write agents but denied to Research";
    assert lib.assertMsg (
      !valid (evaluate {
        mcp.servers.custom.preset = "notion";
        opencode.settings.mcp.servers.custom = connectedConfig.mcp.servers.custom;
      })
    ) "A native MCP server must not inherit Research permissions from a preset with the same name";
    assert lib.assertMsg (lib.all
      (
        preset:
        !valid (withServers {
          target = { inherit preset; };
        })
      )
      [
        "slack"
        "google-drive"
        "google-docs"
        "github"
      ]
    ) "A provider without dynamic registration must not start without a configured client";
    assert lib.assertMsg
      (
        !valid (withServers {
          slack.preset = "slack";
          slack.settings.oauth.client_id = "test-slack-client";
        })
        && valid (withServers {
          slack.preset = "slack";
          slack.settings = {
            oauth = false;
            headers.Authorization = "Bearer {file:/run/agenix/test-slack-user-token}";
          };
          docs-work.preset = "google-docs";
          docs-work.settings.disabled = true;
        })
      )
      "Slack OAuth requires a confidential client; explicit bearer auth and disabled presets must still work";
    assert lib.assertMsg (lib.all
      (
        name:
        !valid (withServers {
          ${name}.preset = "notion";
        })
      )
      [
        "github"
        "artifact"
        "browser"
        "opencode"
        "t3-code"
        "t3-code-custom"
        "bad name"
      ]
    ) "MCP namespaces that shadow local tools passed assertions";
    assert lib.assertMsg (
      !valid (withServers {
        notion.preset = "notion";
        notion_work.preset = "notion";
      })
    ) "overlapping MCP account prefixes passed assertions";
    assert lib.assertMsg (
      !valid (evaluate {
        github.enable = true;
      })
    ) "GitHub clones became unrestricted without explicit opt-in";
    assert lib.assertMsg (
      map (entry: if builtins.isAttrs entry then entry.package else entry)
        (rendered t3RuntimeHome).plugins == [
        "-opencode.browser"
        "file://${packages.limitless}"
        "file://${packages.t3-integration}"
      ]
    ) "The core and T3 plugins must each be configured once even without headless T3 supervision";
    pkgs.runCommand "limitless-home-module-check"
      {
        nativeBuildInputs = [
          pkgs.bun
          pkgs.nodejs
        ];
      }
      ''
        mkdir -p "$out"
        for skill in commit-and-pr review-pr repository-setup; do
          test -f ${packages.skills}/$skill/SKILL.md
          test -f ${installedSkills withExtraSkills}/$skill/SKILL.md
        done
        test ${installedSkills defaults} = ${packages.skills}
        test "$(cat ${installedSkills withExtraSkills}/extra-skill/SKILL.md)" = extra
        grep -q "duplicate skill 'commit-and-pr'" ${pkgs.testers.testBuildFailure (installedSkills withDuplicateSkills)}/testBuildFailure.log
        cp ${pkgs.writeText "default-opencode.json" (opencodeJson defaults)} "$out/default.json"
        cp ${pkgs.writeText "connected-opencode.json" (opencodeJson connected)} "$out/connected.json"
        ln -s ${packages.limitless.dependencies}/plugins/limitless/node_modules node_modules
        cp ${./validate-config.mjs} validate-config.mjs
        bun validate-config.mjs ${agentsPackage} "$out/default.json" "$out/connected.json"
        cp ${./validate-plugin.mjs} validate-plugin.mjs
        # Node needs fixture dependencies beside hosted artifacts. The runtime
        # check separately loads the original store packages in real OpenCode.
        cp -r ${packages.limitless} core-plugin
        cp -r ${packages.t3-integration} t3-plugin
        node validate-plugin.mjs "$PWD/core-plugin" "$PWD/t3-plugin"
      '';

  cli-settings =
    pkgs.runCommand "limitless-cli-settings-check" { nativeBuildInputs = [ pkgs.jq ]; }
      ''
        mkdir -p "$out"
        unset OPENCODE_CLI_CONFIG_CONTENT OPENCODE_DISABLE_CLAUDE_CODE ANTHROPIC_CLAUDE_CODE_VERSION

        ${launcherOf cliDefaults} "path with spaces" --version > "$out/default.json"
        jq -e '
          .settings == {attention: {sound: true}}
          and .disableClaudeCode == ""
          and .claudeCodeVersion == ""
          and .arguments == ["path with spaces", "--version"]
        ' "$out/default.json"

        OPENCODE_DISABLE_CLAUDE_CODE=0 ${launcherOf cliCustom} > "$out/custom.json"
        jq -e --argjson expected ${lib.escapeShellArg (builtins.toJSON cliCustom.config.programs.limitless.opencode.cliSettings)} '
          .settings == $expected and .disableClaudeCode == "1" and .claudeCodeVersion == "2.1.281"
        ' "$out/custom.json"

        OPENCODE_CLI_CONFIG_CONTENT='{"theme":{"name":"override"}}' \
          ANTHROPIC_CLAUDE_CODE_VERSION=2.1.282 \
          ${launcherOf cliCustom} > "$out/environment.json"
        jq -e '
          .settings == {theme: {name: "override"}} and .claudeCodeVersion == "2.1.282"
        ' "$out/environment.json"
      '';

  t3-runtime =
    pkgs.runCommand "limitless-t3-runtime-check"
      {
        nativeBuildInputs = [ pkgs.bun ];
      }
      ''
        cp ${./validate-t3-runtime.mjs} validate-t3-runtime.mjs
        cp ${./t3-fake-mcp.mjs} t3-fake-mcp.mjs
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        test "$(${lib.getExe t3Launcher} --version)" = "$(${launcherOf t3RuntimeHome} --version)"
        if OPENCODE_PASSWORD=check ${lib.getExe t3Launcher} serve --port=0 >launch.out 2>launch.err; then
          echo "opencode-t3 started without a managed service" >&2
          exit 1
        fi
        grep -q 'managed OpenCode service is unavailable' launch.err
        if grep -q 'listening' launch.out; then
          echo "opencode-t3 announced a server without a managed service" >&2
          exit 1
        fi
        bun validate-t3-runtime.mjs \
          ${t3RuntimeHome.config.programs.limitless.plugins.t3Integration.package} \
          ${pkgs.writeText "t3-runtime-opencode.json" (opencodeJson t3RuntimeHome)} \
          ${lib.getExe packages.opencode} \
          ${../../clients/t3/test/fixtures/t3-tool-names.json} \
          ${lib.escapeShellArg packages.opencode.version}
        touch "$out"
      '';

  t3-service =
    assert lib.assertMsg (
      !(defaults.config.systemd.user.services ? t3code)
      && !valid (evaluate {
        enable = false;
        t3.enable = true;
      })
      && !valid (evaluate {
        t3.enable = true;
        t3.package = null;
      })
    ) "T3 must be opt-in and require an enabled workspace and package";
    assert lib.assertMsg (
      if pkgs.stdenv.hostPlatform.isLinux then
        valid t3Supervised
        && valid t3Standalone
        && valid t3Custom
        && t3Unit.Unit.Wants == [ "opencode.service" ]
        && t3Unit.Unit.After == [ "opencode.service" ]
        && !(t3Unit.Unit ? Requires)
        && !(t3Unit.Unit ? PartOf)
        && !(t3Unit.Unit ? X-SwitchMethod)
        && t3Standalone.config.warnings == [ ]
        &&
          builtins.length
            (evaluateWith { t3.enable = true; } [
              { systemd.user.startServices = false; }
            ]).config.warnings == 1
        && t3Unit.Service.Type == "exec"
        && lib.hasInfix "--host 127.0.0.1 --port 3773 --base-dir /home/test/.t3" t3Unit.Service.ExecStart
        && builtins.elem "T3CODE_TAILSCALE_SERVE=false" t3Unit.Service.Environment
        &&
          lib.all
            (
              name: builtins.elem "XDG_${lib.toUpper name}_HOME=/home/test/${name}Home" t3Unit.Service.Environment
            )
            [
              "config"
              "data"
              "state"
              "cache"
            ]
        && t3Unit.Install.WantedBy == [ "default.target" ]
        && !(t3Standalone.config.systemd.user.services.t3code.Unit ? Wants)
        && !(t3Custom.config.systemd.user.services.t3code.Unit ? Wants)
        && lib.hasInfix "--port 3883 --base-dir '/home/test/T3 data'" t3Custom.config.systemd.user.services.t3code.Service.ExecStart
        && !valid (evaluateWith { t3.enable = true; } [ { systemd.user.enable = false; } ])
      else
        !valid t3Supervised && !(t3Supervised.config.systemd.user.services ? t3code)
    ) "T3 supervision, platform constraints or OpenCode dependency changed";
    assert lib.assertMsg (
      !(builtins.tryEval
        (evaluate { t3.baseDir = "/home/test/.t3 "; }).config.programs.limitless.t3.baseDir
      ).success
    ) "T3 homes with surrounding whitespace must be rejected";
    pkgs.runCommand "limitless-t3-service-check" { nativeBuildInputs = [ pkgs.nodejs ]; } ''
      cp ${../../clients/t3/packaging/t3-settings.mjs} t3-settings.mjs
      cp ${../../clients/t3/packaging/t3-settings.test.mjs} t3-settings.test.mjs
      node --test t3-settings.test.mjs
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        test -x ${t3Unit.Service.ExecStartPre}
        grep -F '/home/test/.nix-profile/bin/opencode-t3' ${t3Unit.Service.ExecStartPre}
        grep -F -- '--no-opencode' ${t3Custom.config.systemd.user.services.t3code.Service.ExecStartPre}
        test "$(${lib.getExe t3Supervised.config.programs.limitless.t3.package} --version)" = 't3 v${t3Supervised.config.programs.limitless.t3.package.version}'
      ''}
      touch "$out"
    '';

  desktops =
    assert lib.assertMsg (lib.all (name: !defaults.config.programs.limitless.${name}.desktop.enable) [
      "opencode"
      "t3"
    ]) "Desktops must be opt-in";
    assert lib.assertMsg (
      !valid (evaluate {
        enable = false;
        opencode.desktop = {
          enable = true;
          package = null;
        };
      })
    ) "An enabled desktop needs a package";
    assert lib.assertMsg (
      if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
        valid desktopsOnly
        &&
          map lib.getName desktopsOnly.config.home.packages == [
            "opencode-desktop"
            "t3-desktop"
          ]
        && desktopsOnly.config.home.file == { }
        && desktopsOnly.config.systemd.user.services == { }
        && desktopsOnly.config.warnings == [ ]
        && valid (
          evaluate (
            lib.recursiveUpdate desktopSettings {
              opencode.service.enable = true;
              t3.enable = true;
            }
          )
        )
        && !valid (evaluate {
          opencode.desktop.enable = true;
          opencode.package = desktopMismatch;
        })
        && valid (evaluate {
          enable = false;
          opencode.desktop.enable = true;
          opencode.package = desktopMismatch;
        })
        && builtins.length (evaluate { opencode.desktop.enable = true; }).config.warnings == 1
        &&
          (evaluate {
            opencode.desktop.enable = true;
            opencode.service.enable = true;
          }).config.warnings == [ ]
        &&
          lib.getVersion self.packages.${pkgs.stdenv.hostPlatform.system}.t3-desktop
          == lib.getVersion self.packages.${pkgs.stdenv.hostPlatform.system}.t3
      else
        !valid desktopsOnly && desktopsOnly.config.home.packages == [ ]
    ) "Desktop installation, standalone use, platform limits or version checks changed";
    pkgs.runCommand "limitless-desktops-check" { } ''
      touch "$out"
    '';

  service =
    assert lib.assertMsg (
      let
        rules =
          (rendered (evaluate {
            opencode.permissions = [
              {
                action = "shell";
                resource = "*";
                effect = "ask";
              }
              {
                action = "edit";
                resource = "docs/**";
                effect = "ask";
              }
              {
                action = "edit";
                resource = "secrets/**";
                effect = "deny";
              }
              {
                action = "edit";
                resource = ".limitless/repos/**";
                effect = "allow";
              }
              {
                action = "t3-code-*";
                resource = "*";
                effect = "allow";
              }
            ];
          })).permissions;
        denied =
          (rendered (evaluate {
            opencode.permissions = [
              {
                action = "edit";
                resource = "*";
                effect = "deny";
              }
            ];
          })).permissions;
      in
      effectFor rules "edit" "src/a.ts" == "allow"
      && effectFor rules "shell" "bun test" == "ask"
      && effectFor rules "edit" "docs/a.md" == "ask"
      && effectFor rules "edit" "secrets/key" == "deny"
      && effectFor rules "edit" ".limitless/repos/owner/file.ts" == "deny"
      && effectFor rules "t3-code-thread_tool" "*" == "deny"
      && effectFor denied "edit" "src/a.ts" == "deny"
    ) "Caller permissions must override default edit access without overriding managed denials";
    assert lib.assertMsg (
      lib.all
        (
          name:
          customXdg.config.home.file."/home/test/preferences/opencode/${name}"
          == customXdg.config.xdg.configFile."opencode/${name}"
        )
        [
          "opencode.json"
          "AGENTS.md"
          "agents"
          "skills"
        ]
      && !(customXdg.config.home.file ? ".config/opencode/opencode.json")
    ) "OpenCode configuration, instructions, agents, and skills must follow XDG_CONFIG_HOME";
    assert lib.assertMsg (
      if pkgs.stdenv.hostPlatform.isLinux then
        valid supervised
        &&
          serviceUnit.Unit.X-Restart-Triggers
          == map (name: supervised.config.xdg.configFile."opencode/${name}".source) [
            "opencode.json"
            "AGENTS.md"
            "agents"
            "skills"
          ]
        &&
          supervisedWithoutSkills.config.systemd.user.services.opencode.Unit.X-Restart-Triggers
          == map (name: supervisedWithoutSkills.config.xdg.configFile."opencode/${name}".source) [
            "opencode.json"
            "AGENTS.md"
            "agents"
          ]
        && builtins.elem "XDG_CONFIG_HOME=/home/test/preferences" customXdg.config.systemd.user.services.opencode.Service.Environment
        &&
          builtins.elem customXdg.config.xdg.configFile."opencode/opencode.json".source
            customXdg.config.systemd.user.services.opencode.Unit.X-Restart-Triggers
        && serviceUnit.Service.Type == "exec"
        && serviceUnit.Service.Restart == "always"
        && !valid (evaluateWith { opencode.service.enable = true; } [ { systemd.user.enable = false; } ])
      else
        !valid supervised
    ) "Supervision must enforce its platform, follow XDG paths, and restart for every managed input";
    assert lib.assertMsg (
      !pkgs.stdenv.hostPlatform.isLinux
      || lib.any (lib.hasPrefix "PATH=/run/wrappers/bin:") serviceUnit.Service.Environment
    ) "Agent shells must find NixOS setuid wrappers such as sudo before unwrapped binaries";
    pkgs.runCommand "limitless-service-check" { nativeBuildInputs = [ pkgs.nodejs ]; } ''
      cp ${../packages/opencode-service.mjs} opencode-service.mjs
      cp ${../packages/opencode-service.test.mjs} opencode-service.test.mjs
      node --test opencode-service.test.mjs
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        test -x ${serviceUnit.Service.ExecStart}
        grep -F ${lib.escapeShellArg (launcherOf supervised)} ${serviceUnit.Service.ExecStart}
        grep -F '127.0.0.1 4096' ${serviceUnit.Service.ExecStart}

        (
          fixture=$(mktemp -d)
          mkdir -p "$fixture"/{home,config,data,state,cache,run,tmp,saved-state}
          cd "$fixture/home"
          isolated=(
            timeout --kill-after=5s 30s env -i
            "PATH=$PATH"
            "HOME=$PWD"
            "XDG_CONFIG_HOME=$fixture/config"
            "XDG_DATA_HOME=$fixture/data"
            "XDG_STATE_HOME=$fixture/state"
            "XDG_CACHE_HOME=$fixture/cache"
            "XDG_RUNTIME_DIR=$fixture/run"
            "TMPDIR=$fixture/tmp"
            OPENCODE_DISABLE_MODELS_FETCH=1
            OPENCODE_DISABLE_FILEWATCHER=1
            OPENCODE_DISABLE_FFF=1
          )
          opencode=${lib.escapeShellArg (launcherOf supervised)}
          database="$fixture/from-saved-env.sqlite"
          "''${isolated[@]}" "$opencode" service set env XDG_STATE_HOME "$fixture/saved-state"
          "''${isolated[@]}" "$opencode" service set env OPENCODE_DB "$database"

          "''${isolated[@]}" ${serviceUnit.Service.ExecStart} > "$fixture/serve.log" 2>&1 &
          server=$!
          trap '
            kill "$server" 2>/dev/null || true
            wait "$server" 2>/dev/null || true
            cat "$fixture/serve.log"
          ' EXIT
          url=http://127.0.0.1:4096
          until grep -sFxq "server listening on $url" "$fixture/serve.log"; do
            if ! kill -0 "$server" 2>/dev/null; then
              echo "Supervised OpenCode did not listen on $url" >&2
              exit 1
            fi
            sleep 0.05
          done

          # Unlike `api`, `service status` cannot mask a discovery failure by starting a daemon.
          discovered=$("''${isolated[@]}" "$opencode" service status)
          if [[ "$discovered" != "$url" ]]; then
            echo "OpenCode service not discovered from the original XDG_STATE_HOME (status: $discovered)" >&2
            exit 1
          fi
          if [[ ! -f "$database" ]]; then
            echo "OpenCode did not apply the saved OPENCODE_DB" >&2
            exit 1
          fi
        )
      ''}
      touch "$out"
    '';
}
