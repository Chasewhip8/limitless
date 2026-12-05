{ pkgs }:
let
  inherit (pkgs) lib stdenvNoCC;
  inherit (stdenvNoCC.hostPlatform) isDarwin isLinux system;
  version = "2.4.4";
  sources = {
    x86_64-linux = {
      archive = "linux-x64.tar.gz";
      hash = "sha256-xwpDyy+7+XJKq6LH+kcST1r0NPOCCD+rAVCOCO1RyTw=";
    };
    aarch64-linux = {
      archive = "linux-arm64.tar.gz";
      hash = "sha256-2rxi2zMlRaQ6j6F2/v2ZKUUn3fRNiCdypqm1J0MKLpo=";
    };
    aarch64-darwin = {
      archive = "darwin-arm64.zip";
      hash = "sha256-xiX+SvapNRuA8R7ss5MqWEhL08g91x3+RCj74ycxe3s=";
    };
    x86_64-darwin = {
      archive = "darwin-x64.zip";
      hash = "sha256-OIEozOUv949PKOxyo9PpmyN8jEdLFrt+QGk51CA1ZEs=";
    };
  };
  source = sources.${system} or (throw "OpenCode 2 is unsupported on ${system}");
in
stdenvNoCC.mkDerivation {
  pname = "opencode";
  inherit version;

  src = pkgs.fetchurl {
    name = "opencode-${version}-${source.archive}";
    url = "https://opencode.ai/files/bin/${version}/opencode-${source.archive}";
    inherit (source) hash;
  };
  sourceRoot = ".";

  strictDeps = true;
  nativeBuildInputs = [
    pkgs.makeWrapper
  ]
  ++ lib.optionals isLinux [ pkgs.autoPatchelfHook ]
  ++ lib.optionals isDarwin [ pkgs.unzip ];

  # The bundled watcher and other native addons load at runtime and need a transitive search path.
  runtimeDependencies = lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib ];
  patchelfFlags = lib.optionals isLinux [ "--force-rpath" ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 opencode "$out/bin/opencode"
    wrapProgram "$out/bin/opencode" --prefix PATH : ${lib.makeBinPath [ pkgs.ripgrep ]}

    runHook postInstall
  '';

  doInstallCheck = stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform;
  nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
  # `opencode --version` creates its log directory under HOME. The Darwin sandbox
  # sets HOME to the read-only /var/empty, and the hook otherwise scrubs the
  # environment, so supply a writable HOME explicitly.
  preInstallCheck = ''
    export HOME="$(mktemp -d)"
  '';
  versionCheckKeepEnvironment = [ "HOME" ];
  versionCheckProgramArg = "--version";

  meta = {
    description = "OpenCode 2 CLI";
    homepage = "https://opencode.ai";
    downloadPage = "https://opencode.ai/docs/#cli";
    license = lib.licenses.mit;
    mainProgram = "opencode";
    platforms = builtins.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
