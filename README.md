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
