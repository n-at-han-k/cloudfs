# Fedora .rpm package for cloudfs.
#
# cloudfs is a single statically-linked Go binary, so packaging is just staging
# the binary and running rpmbuild - no compilation inside a distro image.
{ pkgs, cloudfs, version }:

let
  arch = {
    x86_64-linux = "x86_64";
    aarch64-linux = "aarch64";
  }.${pkgs.stdenv.hostPlatform.system} or (throw
    "unsupported system for rpm: ${pkgs.stdenv.hostPlatform.system}");
in
pkgs.stdenv.mkDerivation {
  pname = "cloudfs-rpm";
  inherit version;

  dontUnpack = true;
  nativeBuildInputs = [ pkgs.rpm ];

  buildPhase = ''
    runHook preBuild

    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"

    topdir="$TMPDIR/rpmbuild"
    mkdir -p "$topdir"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS,rpmdb,tmp}
    rpmdb --initdb --dbpath "$topdir/rpmdb"

    cat > "$topdir/SPECS/cloudfs.spec" <<'SPEC'
    Name:           cloudfs
    Version:        ${version}
    Release:        1%{?dist}
    Summary:        Virtual filesystem for cloud storage
    License:        AGPL-3.0-or-later
    URL:            https://github.com/n-at-han-k/cloudfs

    %description
    CloudFS mounts cloud storage as a local virtual filesystem.

    %prep

    %build

    %install
    install -Dm755 %{_sourcedir}/cloudfs %{buildroot}%{_bindir}/cloudfs

    %files
    %{_bindir}/cloudfs
    SPEC

    install -Dm755 ${cloudfs}/bin/cloudfs "$topdir/SOURCES/cloudfs"

    rpmbuild -bb \
      --define "_topdir $topdir" \
      --define "_dbpath $topdir/rpmdb" \
      --define "_tmppath $topdir/tmp" \
      --define "_prefix /usr" \
      --define "_exec_prefix /usr" \
      --define "_bindir /usr/bin" \
      --define "_libdir /usr/lib64" \
      --define "_datadir /usr/share" \
      --target ${arch} \
      "$topdir/SPECS/cloudfs.spec"

    mkdir -p "$out"
    cp "$topdir"/RPMS/${arch}/cloudfs-${version}-1*.${arch}.rpm "$out/"

    runHook postBuild
  '';

  dontInstall = true;
}