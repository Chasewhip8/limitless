{ mkOpenCodePlugin }:
mkOpenCodePlugin {
  workspace = "clients/t3";
  entrypoint = "./opencode-plugin/index.ts";
  sources = [
    ../bridge
    ../opencode-plugin
    ../protocol.ts
  ];
  postBuild = ''
    # The standalone Bun launcher bundles its own Effect runtime; Bun provides undici.
    bun build bridge/cli.ts --target=node --format=esm --packages=bundle \
      --external undici --outfile=dist/t3.js
  '';
  postInstall = ''
    cp dist/t3.js "$out/"
    cp -r opencode-plugin/prompts "$out/prompts"
  '';
  description = "T3 bridge and OpenCode session policy";
}
