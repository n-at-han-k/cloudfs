{
  description = "cloudfs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        gemset = import ./gemset.nix;

        ffiPack = {
          x86_64-linux = {
            platform = "x86_64-linux-gnu";
            sha256 = "0bbmph141hwnn3m4k8hx8nhy1imfjpz87h595ww4n1xf5r6b2gcx";
          };
          aarch64-linux = {
            platform = "aarch64-linux-gnu";
            sha256 = "1pw0q28nvllqysx7g9gv6vy2gz6csbiwm8rx37hzbn7zj5pz025j";
          };
          aarch64-darwin = {
            platform = "arm64-darwin";
            sha256 = "06q06ylk32yma4ms84sd6cxhlcvp1sbbyal58q51n98r2jpil1qr";
          };
          x86_64-darwin = {
            platform = "x86_64-darwin";
            sha256 = "15m4rlngxc2ff6pb4b1a11fbvkxl16vn4jgndh4kacng4c2kjw5a";
          };
        }.${system};

        gobPack = (import ./gob-lang.nix).${system};

        tblsVersion = "1.97.0";
        tblsPack = {
          x86_64-linux = {
            asset = "tbls_v${tblsVersion}_linux_amd64.tar.gz";
            sha256 = "16jfqv35r0l87v6fxlvjw2jw9lf6ayxnwni6s0kbdncmhi01zj23";
          };
          aarch64-linux = {
            asset = "tbls_v${tblsVersion}_linux_arm64.tar.gz";
            sha256 = "0c8c5jcypcf0nwdm25dpprp8zv38z4y3s6xljrf7i0398syqdjsz";
          };
          aarch64-darwin = {
            asset = "tbls_v${tblsVersion}_darwin_arm64.zip";
            sha256 = "1ffq1awb99pmm2km68lv43gsd821fnv5mx2640d4512f8wnrhw5h";
          };
          x86_64-darwin = {
            asset = "tbls_v${tblsVersion}_darwin_amd64.zip";
            sha256 = "1lx2pmbwrgqnv02ay3dgvikl7fsdq88ywk83axayzjx82hz64l18";
          };
        }.${system};

        tbls = pkgs.stdenvNoCC.mkDerivation {
          pname = "tbls";
          version = tblsVersion;
          src = pkgs.fetchurl {
            url = "https://github.com/k1LoW/tbls/releases/download/v${tblsVersion}/${tblsPack.asset}";
            sha256 = tblsPack.sha256;
          };
          nativeBuildInputs = pkgs.lib.optionals pkgs.stdenvNoCC.isDarwin [ pkgs.unzip ];
          unpackPhase = ''
            if [[ "$src" == *.zip ]]; then
              unzip "$src"
            else
              tar xzf "$src"
            fi
          '';
          installPhase = ''
            mkdir -p $out/bin
            install -m755 tbls $out/bin/tbls
          '';
        };

        gems = pkgs.bundlerEnv {
          name = "gob-gems";
          ruby = pkgs.ruby_4_0;
          gemfile = ./Gemfile;
          lockfile = ./Gemfile.lock;
          groups = [ "default" "development" ];
          gemset = pkgs.lib.recursiveUpdate gemset {
            ffi.platform = ffiPack.platform;
            ffi.source.sha256 = ffiPack.sha256;

            gob-lang.platform = gobPack.platform;
            gob-lang.source.sha256 = gobPack.sha256;
          };
        };
        version = pkgs.lib.strings.trim (builtins.readFile ./VERSION);

        cloudfsSrc = pkgs.stdenv.mkDerivation {
          pname = "cloudfs-src";
          inherit version;
          src = self;
          nativeBuildInputs = [ gems gems.wrappedRuby ];
          buildPhase = ''
            export HOME="$TMPDIR"
            export LANG=C.UTF-8
            export LC_ALL=C.UTF-8
            mkdir -p out
            gob transpile src -o ./out/src
            cp go.mod go.sum out/
            cp LICENSE README.md out/
          '';
          installPhase = ''
            cp -r out $out
          '';
        };

        cloudfs = pkgs.buildGoModule {
          pname = "cloudfs";
          inherit version;
          src = cloudfsSrc;

          vendorHash = "sha256-nGwI4vzjvf9nd+GbjIWkFI0GcUtMW+GoK9hZrNwZPg0=";

          nativeBuildInputs = [ pkgs.pkg-config ];
          buildInputs = [ pkgs.fuse3 pkgs.libxml2 ];

          env.CGO_ENABLED = "0";

          ldflags = [ "-X main.Version=${version}" ];

          subPackages = [ "./src" ];

          postInstall = ''
            mv $out/bin/src $out/bin/cloudfs
          '';

          meta = with pkgs.lib; {
            description = "Virtual filesystem for cloud storage";
            homepage = "https://github.com/n-at-han-k/cloudfs";
            license = licenses.gpl3Plus;
            mainProgram = "cloudfs";
            platforms = platforms.linux;
          };
        };

        cloudfsBin = pkgs.callPackage ./dist/nix/package.nix { };
      in
      {
        packages = {
          default = cloudfsBin;
          inherit cloudfs;
          bin = cloudfsBin;
          source = cloudfsSrc;
          deb = import ./dist/debian.nix { inherit pkgs cloudfs cloudfsSrc version; };
          rpm = import ./dist/fedora.nix { inherit pkgs cloudfs cloudfsSrc version; };
        };

        devShells.default = pkgs.mkShell {
          nativeBuildInputs = with pkgs; [
            pkg-config
          ];

          buildInputs = with pkgs; [
            bundix
            gems
            gems.wrappedRuby

            go_1_27
            gopls
            gotools

            fuse3
            libxml2
            bat
            sqlite
            tbls
            tmux
            gnupg

            ansible

            # hack/file-sync-algebra-pdf.rb renders its markdown to PDF with
            # pandoc; typst is pandoc's PDF engine here, so no TeX is needed.
            pandoc
            typst
          ];

          shellHook = ''
            export GEM_PATH="${gems}/${pkgs.ruby_4_0.gemPath}"''${GEM_PATH:+:$GEM_PATH}
            export BUNDLE_FORCE_RUBY_PLATFORM=false
            export BUNDLE_GEMFILE="$PWD/Gemfile"
            export BUNDLE_FROZEN=false
            export PATH="$PWD/build:$PWD/bin:$PWD/hack:$PATH"

            # zsh globs the brackets in `rake test:e2e[client-new-file]`.
            if [ -n "''${ZSH_VERSION:-}" ]; then
              alias rake='noglob rake'
            fi
          '';
        };

        devShells.ci = pkgs.mkShell {
          nativeBuildInputs = with pkgs; [
            pkg-config
          ];

          buildInputs = with pkgs; [
            gems
            gems.wrappedRuby

            go_1_27

            fuse3
            libxml2
            sqlite
          ];

          shellHook = ''
            export GEM_PATH="${gems}/${pkgs.ruby_4_0.gemPath}"''${GEM_PATH:+:$GEM_PATH}
            export BUNDLE_FORCE_RUBY_PLATFORM=false
            export BUNDLE_GEMFILE="$PWD/Gemfile"
            export BUNDLE_FROZEN=false
            export PATH="$PWD/build:$PWD/bin:$PWD/hack:$PATH"
          '';
        };
      }) // {
        homeManagerModules = {
          default = ./dist/nix/home-manager.nix;
          cloudfs = ./dist/nix/home-manager.nix;
        };
      };
}
