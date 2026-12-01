module E2E
  class Config
    REPO = File.expand_path("../..", __dir__)

    TMP = File.join(REPO, "tmp", "e2e")

    def self.state(scenario) = File.join(TMP, "#{scenario}.json")

    POLL_SECONDS = 2

    attr_reader :name, :port

    def initialize(name, port:)
      @name = name
      @port = port
    end

    def repo = REPO
    def cloudfs = File.join(REPO, "build", "cloudfs")
    def compose = "docker compose -f docker-compose.yml -f test/compose.test.yml"

    def home = "#{TMP}/#{name}"
    def scratch = "#{home}/scratch"
    def project = "ovfs-#{name}"
    def container = "#{project}-opencloud-1"
    def state = Config.state(name)

    def snapshots = "#{home}/snapshots"

    def xdg_config = "#{scratch}/client/config"
    def xdg_data = "#{scratch}/client/data"
    def config_dir = "#{xdg_config}/cloudfs"
    def data_dir = "#{xdg_data}/cloudfs"

    def root(mount) = "#{scratch}/root-#{mount}"
    def mnt(mount) = "#{scratch}/mnt-#{mount}"
    def journal(mount) = "#{data_dir}/mounts/#{mount}/journal.db"
    def log(mount) = "#{data_dir}/mounts/#{mount}/cloudfs.log"

    def poll_interval = "#{POLL_SECONDS}s"
    def settle_seconds = POLL_SECONDS * 3

    def dav_url = "https://127.0.0.1:#{port}/remote.php/dav/files/admin/"
    def dav_user = "admin"
    def dav_pass = "admin"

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

    def dirs
      ["#{scratch}/server/etc", "#{scratch}/server/var",
       xdg_config, xdg_data, "#{scratch}/client/state",
       "#{scratch}/client/runtime"]
    end
  end
end
