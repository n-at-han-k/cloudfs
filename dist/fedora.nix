# Fedora source/binary RPM package for cloudfs.
#
# Builds from the transpiled Go source (cloudfsSrc) so the package is a normal
# Go build, not a Gob toolchain build. The Go module dependencies are vendored
# from the Nix buildGoModule goModules output for offline/reproducible builds.
{ pkgs, cloudfs, cloudfsSrc, version }:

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
  nativeBuildInputs = [ pkgs.rpm pkgs.go_1_27 pkgs.git ];

  buildPhase = ''
    runHook preBuild

    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"

    topdir="$TMPDIR/rpmbuild"
    mkdir -p "$topdir"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS,rpmdb,tmp}
    rpmdb --initdb --dbpath "$topdir/rpmdb"

    srcname="cloudfs-${version}"
    srcdir="$TMPDIR/$srcname"
    cp -r ${cloudfsSrc} "$srcdir"
    chmod -R u+w "$srcdir"
    cp -r ${cloudfs.goModules} "$srcdir/vendor"
    chmod -R u+w "$srcdir/vendor"

    tar -C "$TMPDIR" -czf "$topdir/SOURCES/$srcname.tar.gz" "$srcname"

    cat > "$topdir/SPECS/cloudfs.spec" <<'SPEC'
    Name:           cloudfs
    Version:        ${version}
    Release:        1%{?dist}
    Summary:        Virtual filesystem for cloud storage

    License:        GPL-3.0-or-later
    URL:            https://github.com/n-at-han-k/cloudfs
    Source0:        %{name}-%{version}.tar.gz

    BuildRequires:  golang
    BuildRequires:  git

    %description
    CloudFS mounts cloud storage as a local virtual filesystem.

    %prep
    %autosetup

    %build
    export GOPATH="$PWD/.gopath"
    export GOCACHE="$PWD/.gocache"
    export GO111MODULE=on
    export GOFLAGS="-mod=vendor"
    export GOPROXY=off
    export GOSUMDB=off
    export CGO_ENABLED=0
    go build -ldflags "-X main.Version=%{version}" -o cloudfs ./src

    %install
    install -Dm755 cloudfs %{buildroot}%{_bindir}/cloudfs

    %check

    %files
    %license LICENSE
    %doc README.md
    %{_bindir}/cloudfs

    %changelog
    * Tue Dec 01 2026 Nathan K <nathankidd@hey.com> - ${version}-1
    - Release ${version}
    SPEC

    rpmbuild -ba \
      --nodeps \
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
    cp "$topdir"/RPMS/${arch}/*.rpm "$out/"
    cp "$topdir"/SRPMS/*.src.rpm "$out/"

    runHook postBuild
  '';

  dontInstall = true;
}