{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.limitless;
  jsonFormat = pkgs.formats.json { };
  presets = import ../mcp-presets.nix;
  connections = cfg.mcp.servers;
  browse = cfg.mcp.browse;
  browseServers = lib.optionalAttrs browse.enable {
    browse = {
      type = "local";
      command = [
        (lib.getExe' browse.package "browse")
        "mcp"
      ];
    };
  };
  presetServers = lib.mapAttrs (
    _: connection: lib.recursiveUpdate presets.${connection.preset}.settings connection.settings
  ) connections;
  nativeServers = cfg.opencode.settings.mcp.servers or { };
  servers = presetServers // nativeServers // browseServers;
  names = builtins.attrNames servers;
  reservedActions = [
    "artifact_create"
    "artifact_list"
    "github_clone"
  ];
  rule = action: effect: {
    inherit action effect;
    resource = "*";
  };
  readOnlyPermissions = lib.concatMap (
    name:
    [ (rule "${name}_*" "deny") ]
    ++ map (tool: rule "${name}_${tool}" "allow") (connections.${name}.readTools or [ ])
  ) names;
  generatedOption =
    type:
    lib.mkOption {
      inherit type;
      internal = true;
      readOnly = true;
    };
  registeredClientPresets = [
    "github"
    "slack"
    "google-drive"
    "google-docs"
  ];
  authConfigured =
    preset: server:
    let
      oauth = server.oauth or { };
      nonEmpty = value: builtins.isString value && value != "";
    in
    if server.disabled or false then
      true
    else if oauth == false then
      nonEmpty (server.headers.Authorization or "")
    else
      builtins.isAttrs oauth
      && nonEmpty (oauth.client_id or "")
      && (preset != "slack" || nonEmpty (oauth.client_secret or ""));
in
{
  options.programs.limitless = {
    mcp = {
      browse = {
        enable = lib.mkEnableOption "the browse MCP connection to a Chromium-family browser on this computer, for every agent except Research";
        package = lib.mkOption {
          type = lib.types.package;
          default = self.packages.${pkgs.stdenv.hostPlatform.system}.browse;
          description = "browse CLI, installed on PATH. OpenCode runs its `mcp` command, which starts the relay on demand. Install the browse extension in the browser and pair it once with `browse pair`.";
        };
      };
      servers = lib.mkOption {
        default = { };
        description = "Named first-party MCP connections. Each name has separate OpenCode OAuth state.";
        type = lib.types.attrsOf (
          lib.types.submodule (
            { config, ... }: {
              options = {
                preset = lib.mkOption {
                  type = lib.types.enum (builtins.attrNames presets);
                  description = "First-party service whose endpoint and read-tool defaults to use.";
                };
                settings = lib.mkOption {
                  type = lib.types.attrsOf jsonFormat.type;
                  default = { };
                  description = "Native MCP server settings merged over the preset. Use runtime {file:...} or {env:...} substitutions for credentials.";
                };
                readTools = lib.mkOption {
                  type = lib.types.listOf (lib.types.strMatching "[A-Za-z0-9_-]+");
                  default = presets.${config.preset}.readTools;
                  description = "Exact read-only tools available to Research for this connection. Replaces the preset list.";
                };
              };
            }
          )
        );
      };
    };
    _generated = {
      mcpServers = generatedOption (lib.types.attrsOf jsonFormat.type);
      readOnlyMcpPermissions = generatedOption (lib.types.listOf jsonFormat.type);
    };
  };

  config = {
    home.packages = lib.mkIf (cfg.enable && browse.enable) [ browse.package ];
    programs.limitless._generated = {
      mcpServers = servers;
      readOnlyMcpPermissions = readOnlyPermissions;
    };
    assertions = lib.mkIf cfg.enable (
      [
        {
          assertion = !browse.enable || !(presetServers ? browse || nativeServers ? browse);
          message = "The managed browse connection must not also appear in mcp.servers or opencode.settings.mcp.servers.";
        }
        {
          assertion =
            lib.intersectLists (builtins.attrNames presetServers) (builtins.attrNames nativeServers) == [ ];
          message = "Configure each MCP server name in either programs.limitless.mcp.servers or opencode.settings.mcp.servers, not both.";
        }
        {
          assertion = lib.all (name: builtins.match "[A-Za-z0-9_-]+" name != null) names;
          message = "Limitless MCP names must use letters, numbers, underscores, and hyphens so permission actions stay unambiguous.";
        }
        {
          assertion = lib.all (
            name: lib.all (other: name == other || !lib.hasPrefix "${name}_" other) names
          ) names;
          message = "MCP names must have distinct permission prefixes; use hyphens to distinguish accounts (for example notion-work).";
        }
        {
          assertion = lib.all (
            name:
            !lib.any (namespace: name == namespace || lib.hasPrefix "${namespace}_" name) [
              "browser"
              "opencode"
            ]
            && !lib.any (action: lib.hasPrefix "${name}_" action) reservedActions
          ) names;
          message = "An MCP name overlaps an OpenCode or Limitless tool namespace. Use gh or github-mcp for GitHub.";
        }
        {
          assertion = lib.all (name: name != "t3-code" && !lib.hasPrefix "t3-code-" name) names;
          message = "The t3-code namespace is reserved for opencode-t3 thread connections. Use t3-external for an independently configured T3 OAuth connection.";
        }
      ]
      ++
        lib.mapAttrsToList
          (name: connection: {
            assertion = authConfigured connection.preset presetServers.${name};
            message = "${connection.preset} MCP ${name} needs settings.oauth.client_id${
              lib.optionalString (connection.preset == "slack") " and settings.oauth.client_secret"
            } for a registered OAuth client, or settings.oauth = false with settings.headers.Authorization.";
          })
          (
            lib.filterAttrs (_: connection: builtins.elem connection.preset registeredClientPresets) connections
          )
    );
  };
}
