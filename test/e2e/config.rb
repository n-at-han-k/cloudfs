# frozen_string_literal: true

module E2E
  # One test's slice of the machine: its scratch tree, the opencloud port and
  # compose project it gets to itself, and the environment both sides run in.
  #
  # A scenario names itself and its port; everything else is derived, so two
  # scenarios never share a mount, a database, a container or a port and the
  # suite can be run in any order.
  class Config
    # This file lives at <repo>/test/e2e.
    REPO = File.expand_path("../..", __dir__)

    # Everything a run produces lives here: one state file and one directory
    # per scenario.
    TMP = File.join(REPO, "tmp", "e2e")

    # A scenario's progress, which outlives the process that wrote it.
    def self.state(scenario) = File.join(TMP, "#{scenario}.json")

    # How often a mount rescans the remote. The daemon's own default is 30s,
    # which paces a whole run at one step per half minute; tests pass this to
    # `mount add` instead and settle in multiples of it.
    POLL_SECONDS = 2

    attr_reader :name, :port

    def initialize(name, port:)
      @name = name
      @port = port
    end

    def repo = REPO
    def openvfs = File.join(REPO, "build", "openvfs")
    def compose = "docker compose -f docker-compose.yml -f test/compose.test.yml"

    def home = "#{TMP}/#{name}"
    def scratch = "#{home}/scratch"
    def project = "ovfs-#{name}"
    def container = "#{project}-opencloud-1"
    def state = Config.state(name)

    # Sibling of the scratch tree, not inside it: teardown deletes the scratch
    # tree, and a failing step's snapshot is the evidence for the failure.
    def snapshots = "#{home}/snapshots"

    # Where the client keeps its state, given the XDG redirect in #env.
    def xdg_config = "#{scratch}/client/config"
    def xdg_data = "#{scratch}/client/data"
    def config_dir = "#{xdg_config}/openvfs"
    def data_dir = "#{xdg_data}/openvfs"

    # A mount's two directories, named after the mount itself.
    def root(mount) = "#{scratch}/root-#{mount}"
    def mnt(mount) = "#{scratch}/mnt-#{mount}"
    def journal(mount) = "#{data_dir}/mounts/#{mount}/journal.db"
    def log(mount) = "#{data_dir}/mounts/#{mount}/openvfs.log"

    def poll_interval = "#{POLL_SECONDS}s"
    def settle_seconds = POLL_SECONDS * 3

    def dav_url = "https://127.0.0.1:#{port}/remote.php/dav/files/admin/"
    def dav_user = "admin"
    def dav_pass = "admin"

    # Both sides' environment: the client's XDG dirs and the server's compose
    # project, port and bind mounts. Every command the suite runs gets this.
    def env
      {
        "XDG_CONFIG_HOME" => xdg_config,
        "XDG_DATA_HOME" => xdg_data,
        "XDG_STATE_HOME" => "#{scratch}/client/state",
        "XDG_RUNTIME_DIR" => "#{scratch}/client/runtime",
        "COMPOSE_PROJECT_NAME" => project,
        "OPENCLOUD_PORT" => port.to_s,
        "OC_URL" => "https://127.0.0.1:#{port}",
        "IDP_ISS" => "https://127.0.0.1:#{port}",
        "OC_ETC" => "#{scratch}/server/etc",
        "OC_VAR" => "#{scratch}/server/var",
        "OC_UID" => Process.uid.to_s,
        "OC_GID" => Process.gid.to_s
      }
    end

    # The tree a test starts from, as the environment above expects it.
    def dirs
      ["#{scratch}/server/etc", "#{scratch}/server/var",
       xdg_config, xdg_data, "#{scratch}/client/state",
       "#{scratch}/client/runtime"]
    end
  end
end
