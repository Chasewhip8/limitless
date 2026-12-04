{ pkgs, mkOpenCodePlugin }:
mkOpenCodePlugin {
  workspace = "plugins/limitless";
  entrypoint = "./index.ts";
  sources = [
    ./index.ts
    ./core
    ./lib
    ./providers
    ./tools
  ];
  postInstall = ''
    substituteInPlace "$out/index.js" --replace-fail "@GIT_BIN@" "${pkgs.git}/bin/git"
  '';
  description = "OpenCode server plugin for project artifacts, source research, and provider policy";
}
