{ pkgs, dependencies }:
{
  workspace,
  sources,
  entrypoint,
  description,
  postBuild ? "",
  postInstall ? "",
}:
let
  root = ../.. + "/${workspace}";
  manifest = builtins.fromJSON (builtins.readFile (root + "/package.json"));
in
pkgs.stdenvNoCC.mkDerivation {
  pname = manifest.name;
  inherit (manifest) version;
  inherit postBuild postInstall;
  src = pkgs.lib.fileset.toSource {
    inherit root;
    fileset = pkgs.lib.fileset.unions sources;
  };
  nativeBuildInputs = [ pkgs.bun ];
  disallowedReferences = [ dependencies ];
  dontConfigure = true;
  dontFixup = true;

  buildPhase = ''
    runHook preBuild
    # Bun embeds module paths in generated code. Keep the build dependency tree out of the runtime closure.
    cp -R ${dependencies} .deps
    ln -s .deps/${workspace}/node_modules node_modules
    mkdir -p dist
    bun build ${pkgs.lib.escapeShellArg entrypoint} --target=node --format=esm --packages=bundle \
      --external effect --external 'effect/*' \
      --external @opencode/plugin --external '@opencode/plugin/*' \
      --metafile=dist/server.meta.json --outfile=dist/index.js
    runHook postBuild
  '';
  # Each hosted plugin must reuse OpenCode's Effect and plugin runtimes.
  doCheck = true;
  checkPhase = ''
    bun -e '
      const { inputs } = await Bun.file("dist/server.meta.json").json();
      const paths = Object.keys(inputs);
      if (!paths.length) throw new Error("Missing hosted bundle inputs");
      for (const path of paths) {
        if (/(^|\/)node_modules\/(effect|@opencode\/plugin)\//.test(path))
          throw new Error(`Hosted plugin bundles host runtime: ''${path}`);
      }
    '
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp dist/index.js "$out/"
    cp ${
      pkgs.writeText "${manifest.name}-package.json" (
        builtins.toJSON {
          inherit (manifest) name version;
          type = "module";
          exports = "./index.js";
        }
      )
    } "$out/package.json"
    runHook postInstall
  '';

  passthru = { inherit dependencies; };
  meta = {
    inherit description;
    platforms = pkgs.lib.platforms.all;
  };
}
