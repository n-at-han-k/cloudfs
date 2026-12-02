# cloudfs

```
CloudFS - virtual filesystem for cloud storage

Usage:
  cloudfs [command]

Available Commands:
  auth        Manage mount credentials
  completion  Generate the autocompletion script for the specified shell
  downloads   Manage downloads for a mount
  help        Help about any command
  logs        Show mount logs
  mount       Manage CloudFS mounts
  status      Show overall CloudFS status
  uploads     Manage uploads for a mount

Flags:
  -h, --help      help for cloudfs
  -v, --verbose   verbose logging

Use "cloudfs [command] --help" for more information about a command.
```

## Install

### Debian/Ubuntu

To install:

```sh
(type -p wget >/dev/null || (sudo apt update && sudo apt install wget -y)) \
	&& sudo mkdir -p -m 755 /etc/apt/keyrings \
	&& out=$(mktemp) && wget -nv -O$out https://n-at-han-k.github.io/cloudfs/public.gpg \
	&& cat $out | sudo gpg --dearmor -o /etc/apt/keyrings/cloudfs.gpg > /dev/null \
	&& sudo chmod go+r /etc/apt/keyrings/cloudfs.gpg \
	&& sudo mkdir -p -m 755 /etc/apt/sources.list.d \
	&& echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/cloudfs.gpg] https://n-at-han-k.github.io/cloudfs/apt stable main" | sudo tee /etc/apt/sources.list.d/cloudfs.list > /dev/null \
	&& sudo apt update \
	&& sudo apt install cloudfs -y
```

To upgrade:

```sh
sudo apt update
sudo apt install cloudfs
```

### Fedora/RHEL

To install:

```sh
sudo curl -fsSL https://n-at-han-k.github.io/cloudfs/rpm/cloudfs.repo -o /etc/yum.repos.d/cloudfs.repo \
	&& sudo dnf install -y cloudfs
```

To upgrade:

```sh
sudo dnf upgrade cloudfs
```

### Nix

To install the CLI:

```sh
nix profile install github:n-at-han-k/cloudfs
```

With Home Manager, add the flake input and module:

```nix
{
  inputs.cloudfs.url = "github:n-at-han-k/cloudfs";

  outputs = { home-manager, cloudfs, ... }: {
    homeConfigurations.my-user = home-manager.lib.homeManagerConfiguration {
      modules = [
        cloudfs.homeManagerModules.default
        {
          services.cloudfs = {
            enable = true;
            mounts.work = {
              root = "/home/me/OpenCloud";
              mountpoint = "/home/me/mnt/work";
              remote = "https://cloud.example.com/remote.php/dav/files/me/";
              remoteUser = "me";
              # passwordFile = "/run/secrets/cloudfs-work"; # optional: sets keyring at activation
            };
          };
        }
      ];
    };
  };
}
```

### openSUSE/SUSE

To install:

```sh
sudo zypper addrepo https://n-at-han-k.github.io/cloudfs/rpm/cloudfs.repo \
	&& sudo zypper --gpg-auto-import-keys refresh \
	&& sudo zypper install -y cloudfs
```

To upgrade:

```sh
sudo zypper refresh
sudo zypper update cloudfs
```

### Homebrew (Linux)

```sh
brew install n-at-han-k/tap/cloudfs
```

### Arch Linux

To install, add the repo key and repo to `/etc/pacman.conf`:

```sh
curl -fsSL https://n-at-han-k.github.io/cloudfs/public.gpg | sudo pacman-key --add -
sudo pacman-key --lsign-key 3961C3FFF06B3F67
printf '\n[cloudfs]\nSigLevel = Required DatabaseOptional\nServer = https://n-at-han-k.github.io/cloudfs/arch/$arch\n' | sudo tee -a /etc/pacman.conf
sudo pacman -Sy cloudfs
```

To upgrade:

```sh
sudo pacman -Sy cloudfs
```

## Download

Prebuilt binaries from the [latest release](https://github.com/n-at-han-k/cloudfs/releases/latest):

- [cloudfs_linux_amd64](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_linux_amd64)
- [cloudfs_linux_arm64](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_linux_arm64)

Debian/Ubuntu packages:

- [cloudfs_amd64.deb](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_amd64.deb)
- [cloudfs_arm64.deb](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_arm64.deb)

Fedora/RHEL packages:

- [cloudfs_x86_64.rpm](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_x86_64.rpm)
- [cloudfs_aarch64.rpm](https://github.com/n-at-han-k/cloudfs/releases/latest/download/cloudfs_aarch64.rpm)

## Development

```sh
rake --tasks
```
