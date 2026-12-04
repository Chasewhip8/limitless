{ pkgs }:
let
  root = ../..;
  inherit (builtins.fromJSON (builtins.readFile ../../package.json)) workspaces;
in
pkgs.stdenvNoCC.mkDerivation {
  name = "limitless-workspace-dependencies";
  src = pkgs.lib.fileset.toSource {
    inherit root;
    fileset = pkgs.lib.fileset.unions (
      [
        ../../bun.lock
        ../../package.json
      ]
      ++ map (workspace: root + "/${workspace}/package.json") workspaces
    );
  };
  nativeBuildInputs = [ pkgs.bun ];
  dontConfigure = true;
  dontFixup = true;

  buildPhase = ''
    export HOME=$TMPDIR
    bun install --no-progress --frozen-lockfile --ignore-scripts --production --omit optional
  '';

  installPhase = ''
    mkdir -p "$out/node_modules"
    cp -r node_modules/.bun "$out/node_modules/"
    for workspace in ${pkgs.lib.escapeShellArgs workspaces}; do
      mkdir -p "$out/$workspace"
      cp -r "$workspace/node_modules" "$out/$workspace/"
    done

    # Bun races when linking dependency executables; neither bundle uses package bins.
    find "$out" -type d -path '*/node_modules/.bin' -prune -exec rm -rf {} +
  '';
  outputHash = "sha256-YTcSo9xgp3e2roAF0bjueijPqBhhWPeeVq5X+Z4offg=";
  outputHashAlgo = "sha256";
  outputHashMode = "recursive";
}
