{ lib
, stdenvNoCC
, fetchurl
, makeWrapper
, installShellFiles
, fuse3
, version ? lib.strings.trim (builtins.readFile ../../VERSION)
, binaries ? import ./cloudfs-binaries.nix
}:

let
  system = stdenvNoCC.hostPlatform.system;
  resolvedVersion =
    if binaries ? ${version} then version
    else lib.last (lib.sort lib.versionOlder (builtins.attrNames binaries));
  asset = {
    x86_64-linux = "cloudfs_linux_amd64";
    aarch64-linux = "cloudfs_linux_arm64";
  }.${system} or (throw "cloudfs: unsupported system ${system}");
  sha256 = binaries.${resolvedVersion}.${system}
    or (throw "cloudfs: no binary hash for version ${resolvedVersion} on ${system}");
in
stdenvNoCC.mkDerivation {
  pname = "cloudfs";
  version = resolvedVersion;

  src = fetchurl {
    url = "https://github.com/n-at-han-k/cloudfs/releases/download/v${resolvedVersion}/${asset}";
    inherit sha256;
  };

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper installShellFiles ];

  installPhase = ''
    runHook preInstall

    install -Dm755 $src $out/bin/cloudfs
    wrapProgram $out/bin/cloudfs \
      --prefix PATH : ${lib.makeBinPath [ fuse3 ]}

    if [ -x $out/bin/cloudfs ]; then
      installShellCompletion --cmd cloudfs \
        --bash <($out/bin/cloudfs completion bash) \
        --zsh <($out/bin/cloudfs completion zsh) \
        --fish <($out/bin/cloudfs completion fish) || true
    fi

    runHook postInstall
  '';

  meta = with lib; {
    description = "Virtual filesystem for cloud storage";
    homepage = "https://github.com/n-at-han-k/cloudfs";
    license = licenses.gpl3Plus;
    mainProgram = "cloudfs";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
  };
}
