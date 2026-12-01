# Debian/Ubuntu .deb package for cloudfs.
#
# cloudfs is a single statically-linked Go binary, so packaging is just staging
# the binary and writing control metadata - no compilation inside a distro image.
{ pkgs, cloudfs, version }:

let
  arch = {
    x86_64-linux = "amd64";
    aarch64-linux = "arm64";
  }.${pkgs.stdenv.hostPlatform.system} or (throw
    "unsupported system for deb: ${pkgs.stdenv.hostPlatform.system}");
in
pkgs.stdenv.mkDerivation {
  pname = "cloudfs-deb";
  inherit version;

  dontUnpack = true;
  nativeBuildInputs = [ pkgs.dpkg ];

  buildPhase = ''
    runHook preBuild

    staging="$TMPDIR/cloudfs_${version}_${arch}"
    mkdir -p "$staging/DEBIAN" "$staging/usr/bin"

    install -Dm755 ${cloudfs}/bin/cloudfs "$staging/usr/bin/cloudfs"

    cat > "$staging/DEBIAN/control" <<EOF
    Package: cloudfs
    Version: ${version}
    Section: utils
    Priority: optional
    Architecture: ${arch}
    Maintainer: Nathan Han-Kidd <nathankidd@hey.com>
    Homepage: https://github.com/n-at-han-k/cloudfs
    Description: Virtual filesystem for cloud storage
     CloudFS mounts cloud storage as a local virtual filesystem.
    EOF
    # Strip the leading spaces from the heredoc.
    sed -i 's/^    //' "$staging/DEBIAN/control"

    mkdir -p "$out"
    dpkg-deb --root-owner-group --build "$staging" "$out/cloudfs_${version}_${arch}.deb"

    runHook postBuild
  '';

  dontInstall = true;
}