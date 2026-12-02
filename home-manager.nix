{ config, lib, pkgs, ... }:

let
  cfg = config.services.cloudfs;
  jsonFormat = pkgs.formats.json { };

  mountModule = { name, ... }: {
    options = {
      enable = lib.mkEnableOption "this cloudfs mount" // { default = true; };

      name = lib.mkOption {
        type = lib.types.str;
        default = name;
        description = "Mount name used by cloudfs for config and credential lookup.";
      };

      root = lib.mkOption {
        type = lib.types.str;
        description = "Local sync/root directory.";
      };

      mountpoint = lib.mkOption {
        type = lib.types.str;
        description = "FUSE mountpoint path.";
      };

      remote = lib.mkOption {
        type = lib.types.str;
        description = "Remote WebDAV base URL.";
      };

      remoteUser = lib.mkOption {
        type = lib.types.str;
        description = "Remote WebDAV username.";
      };

      remoteInsecure = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Skip TLS verification for the remote WebDAV endpoint.";
      };

      owner = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Registered CloudFS owner to verify.";
      };

      pollInterval = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "30s";
        description = "How often to rescan the remote, e.g. 30s.";
      };

      transferSpeed = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "1MB/s";
        description = "Maximum transfer speed, e.g. 1MB/s.";
      };

      passwordFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = ''
          Path to a file containing the remote password. When set, the Home
          Manager activation script runs `cloudfs auth set` for this mount.
          This is imperative: the password is read at activation time and stored
          in the system keyring, not in the Nix store or generated config.
        '';
      };

      service = {
        enable = lib.mkEnableOption "systemd user service for this mount" // { default = true; };

        wantedBy = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "default.target" ];
          description = "Systemd targets that should want this mount service.";
        };

        restart = lib.mkOption {
          type = lib.types.str;
          default = "on-failure";
          description = "Systemd Restart= value.";
        };

        restartSec = lib.mkOption {
          type = lib.types.int;
          default = 5;
          description = "Systemd RestartSec= value.";
        };

        extraArgs = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Extra arguments passed to `cloudfs mount run`.";
        };
      };
    };

    config = {
      name = lib.mkDefault name;
    };
  };

  enabledMounts = lib.filterAttrs (_: m: m.enable) cfg.mounts;

  mkMountConfig = name: m: {
    name = m.name;
    root = m.root;
    mountpoint = m.mountpoint;
    remote = m.remote;
    remote_user = m.remoteUser;
    remote_insecure = m.remoteInsecure;
    owner = if m.owner == null then "" else m.owner;
    poll_interval = if m.pollInterval == null then "" else m.pollInterval;
    transfer_speed = if m.transferSpeed == null then "" else m.transferSpeed;
  };

  mountConfigFile = name: m: {
    name = "cloudfs/mounts/${name}.json";
    value = {
      source = jsonFormat.generate "cloudfs-mount-${name}.json" (mkMountConfig name m);
    };
  };

  mountService = name: m:
    let
      dataHome = "${config.xdg.dataHome}/cloudfs/mounts/${name}";
      runtimeHome = "${config.xdg.runtimeDir or "/run/user/%U"}/cloudfs/mounts/${name}";
      dbPath = "${dataHome}/journal.db";
      socketPath = "${runtimeHome}/control.sock";
      args = [
        "mount"
        "run"
        m.root
        m.mountpoint
        "--name"
        m.name
        "--db"
        dbPath
        "--socket"
        socketPath
        "--remote"
        m.remote
      ]
      ++ lib.optionals m.remoteInsecure [ "--remote-insecure" ]
      ++ lib.optionals (m.owner != null && m.owner != "") [ "--owner" m.owner ]
      ++ lib.optionals (m.pollInterval != null && m.pollInterval != "") [ "--poll-interval" m.pollInterval ]
      ++ lib.optionals (m.transferSpeed != null && m.transferSpeed != "") [ "--transfer-speed" m.transferSpeed ]
      ++ m.service.extraArgs;
    in
    {
      name = "cloudfs-mount-${name}";
      value = {
        Unit = {
          Description = "CloudFS mount ${name}";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
        };
        Service = {
          Type = "simple";
          ExecStart = "${lib.getExe cfg.package} ${lib.escapeShellArgs args}";
          Restart = m.service.restart;
          RestartSec = m.service.restartSec;
          NoNewPrivileges = true;
          PrivateTmp = true;
        };
        Install = {
          WantedBy = m.service.wantedBy;
        };
      };
    };

  passwordActivation = name: m:
    lib.nameValuePair "cloudfs-auth-${name}" (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ -f ${lib.escapeShellArg (toString m.passwordFile)} ]; then
        $DRY_RUN_CMD ${lib.getExe cfg.package} auth set ${lib.escapeShellArg m.name} \
          --username ${lib.escapeShellArg m.remoteUser} \
          < ${lib.escapeShellArg (toString m.passwordFile)} || \
          echo "cloudfs: failed to set credentials for ${name}; run 'cloudfs auth set ${name} --username ${m.remoteUser}' manually" >&2
      else
        echo "cloudfs: passwordFile for ${name} does not exist: ${toString m.passwordFile}" >&2
      fi
    '');
in
{
  options.services.cloudfs = {
    enable = lib.mkEnableOption "CloudFS";

    package = lib.mkPackageOption pkgs "cloudfs" { };

    mounts = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule mountModule);
      default = { };
      description = "Declarative CloudFS mount configurations.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = lib.mapAttrsToList (name: m: {
      assertion = builtins.match "[^/\\\\.][^/\\\\]*" name != null && !(lib.hasInfix ".." name);
      message = "services.cloudfs.mounts.${name}: name must not contain '/', '\\', or '..'";
    }) enabledMounts;

    home.packages = [ cfg.package ];

    xdg.configFile = lib.mapAttrs' mountConfigFile enabledMounts;

    systemd.user.services = lib.mapAttrs' mountService (lib.filterAttrs (_: m: m.service.enable) enabledMounts);

    home.activation = lib.mapAttrs' passwordActivation (
      lib.filterAttrs (_: m: m.passwordFile != null) enabledMounts
    );
  };
}
