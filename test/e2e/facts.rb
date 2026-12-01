# frozen_string_literal: true

module E2E
  # The whole state of both sides, gathered through specinfra and cached until
  # something changes it.
  #
  # This is the only thing in the suite that reads either side. A step sets
  # state and asserts against these facts; it probes nothing itself, so what a
  # step asserts is exactly what its snapshot under /tmp/ovfs/snapshots holds.
  #
  # Every command is best-effort. Gathering runs *because* something is wrong
  # as often as it runs when everything is right, and a catalog that aborts
  # half way tells you nothing.
  class Facts
    # A wedged mount makes any read of it block forever, so every read of the
    # client's mountpoints is bounded. A non-zero rc is itself a data point.
    MOUNT_TIMEOUT = 15

    # How much of the server's log is worth keeping beside a failure.
    LOG_LINES = 300

    # Where the posix storage driver keeps user content. Everything under a
    # space root is what a client sees; .oc-* is the driver's own bookkeeping.
    STORAGE = "/var/lib/opencloud/storage/users"
    SPACE = %r{^.*/storage/users/users/[^/]+/}
    SPACE_FILE = %r{^f .*/storage/users/users/[^/]+/}
    SPACE_DIR = %r{^d .*/storage/users/users/[^/]+/}
    BOOKKEEPING = %r{/storage/users/users/[^/]+/\.oc-}

    # The two sides, as specinfra backends. Actions run their commands through
    # the same targets the facts are gathered with, so there is exactly one way
    # into either side.
    attr_reader :client_target, :server_target

    def initialize(config)
      @config = config
      @client = @client_target = Target.client(config)
      @server = @server_target = Target.server(config)
      refresh!
    end

    # Drop everything gathered so far; the next read gathers again.
    #
    # Every action calls this and every step is bracketed by it, so no
    # assertion can read a fact from before the thing it is asserting about.
    def refresh!
      @cache = {}
      self
    end

    # The CLI's own view: `status`, `mount ls`, and its config directory.
    def cli = fetch(:cli) { gather_cli }

    # Per registered mount, keyed by mount name.
    def client = fetch(:client) { gather_client }

    # The server's storage, container and log.
    def server = fetch(:server) { gather_server }

    def mount(name) = client.fetch(name, {})

    def to_h = { cli: cli, client: client, server: server }

    # Everything either side complained about, which is what names the step
    # that went wrong.
    def complaints
      client.flat_map { |name, m| m[:warnings].map { |l| "#{name}: #{l}" } } +
        server[:errors].map { |l| "server: #{l}" }
    rescue StandardError => e
      ["facts: #{e.message}"]
    end

    # One file per step, holding the whole state of both sides at that point,
    # so a step that does not hold is read rather than debugged.
    def snapshot!(label)
      path = File.join(@config.snapshots, "#{label}.json")
      body = JSON.pretty_generate({ snapshot: label }.merge(to_h))
      FileUtils.mkdir_p(@config.snapshots)
      File.write(path, "#{body}\n")
      File.write(File.join(@config.snapshots, "latest.json"), "#{body}\n")
      path
    rescue StandardError => e
      warn "e2e: could not snapshot #{label}: #{e.message}"
      nil
    end

    private

    def fetch(key, &block) = @cache.key?(key) ? @cache[key] : @cache[key] = block.call

    def openvfs(*args) = ([@config.openvfs] + args).shelljoin

    # The mounts the CLI has registered, as the config files themselves.
    def configs
      fetch(:configs) do
        listing = @client.sh("ls -1 #{@config.config_dir.shellescape}/mounts/*.json 2>/dev/null")
        listing.lines.map(&:strip).reject(&:empty?).sort.filter_map do |path|
          JSON.parse(@client.get(:get_file_content, path))
        rescue JSON::ParserError
          nil
        end
      end
    end

    def gather_cli
      status = @client.run(openvfs("status"))
      ls = @client.run(openvfs("mount", "ls"))
      tree = @client.sh("find #{@config.config_dir.shellescape} -type f 2>/dev/null")

      {
        status: {
          names: table_names(status.stdout),
          running: status.stdout[%r{(\d+)/\d+ mounts running}, 1].to_i,
          configured: status.stdout[%r{\d+/(\d+) mounts running}, 1].to_i,
          stdout: status.stdout
        },
        ls: { names: table_names(ls.stdout), stdout: ls.stdout },
        config: {
          dir: @config.config_dir,
          paths: relative(tree.lines.map(&:strip).reject(&:empty?), @config.config_dir),
          mounts: configs.to_h { |cfg| [cfg["name"], cfg] }
        }
      }
    end

    # `status` and `mount ls` print the same tabwriter table — NAME STATUS PID
    # MOUNTPOINT REMOTE — and `status` follows it with an "n/m mounts running"
    # summary. The names are the first column of every line after the header.
    def table_names(stdout)
      stdout.lines.drop(1)
            .select { |l| l.match?(/^\S/) }
            .reject { |l| l.include?("mounts running") }
            .map { |l| l[/^(\S+)/, 1] }
            .sort
    end

    def gather_client
      configs.to_h { |cfg| [cfg["name"], mount_facts(cfg)] }
    end

    def mount_facts(cfg)
      name = cfg["name"]
      status = yaml(@client.sh(openvfs("mount", "status", name)))
      running = status["running"] == true

      db = json(@client.sh(db_script(name)), {})
      tree = tree_of(cfg["mountpoint"])
      content, unreadable = read_all(cfg["mountpoint"], tree)
      log = @client.sh(log_script(name)).lines.map(&:chomp)

      {
        config: cfg,
        status: status,
        auth: yaml(@client.sh(openvfs("auth", "status", name))),
        # Only a running mount has queues to ask about; asking a stopped one
        # is an error, not an empty queue.
        uploads: running ? json(@client.sh(openvfs("uploads", "ls", "--mount", name))) : nil,
        downloads: running ? json(@client.sh(openvfs("downloads", "ls", "--mount", name))) : nil,
        # What the kernel thinks, which is not what the daemon thinks.
        mounted: @client.check(:check_file_is_mounted, cfg["mountpoint"]),
        db: db,
        journal: db["files"] || [],
        conflicts: db["conflicts"] || [],
        blacklist: db["blacklist"] || [],
        selectivesync: db["selectivesync"] || [],
        # The local tree, which is the daemon's own cache, not the mountpoint.
        paths: tree_of(cfg["root"]).keys.sort,
        # What the mountpoint shows, as data rather than as `ls` text:
        # presence, absence and content are all asserted off this.
        tree: tree,
        files: tree.select { |_, e| e[:type] == "f" }.keys.sort,
        dirs: tree.select { |_, e| e[:type] == "d" }.keys.sort,
        content: content,
        # A file the mountpoint lists but will not open is the interesting
        # case, so it is recorded as such rather than left out — which would
        # look exactly like a path that was never there.
        unreadable: unreadable,
        log: log,
        warnings: log.grep(/\b(WRN|ERR|FTL|warn|error)\b/i)
      }
    end

    # Read-only, so gathering can never take a write lock or checkpoint the WAL
    # out from under the daemon: a harness that perturbs what it measures is
    # worse than no harness.
    def db_script(mount)
      db = @config.journal(mount).shellescape
      <<~SH
        db=#{db}
        [ -f "$db" ] || { echo '{}'; exit 0; }
        printf '{'
        first=1
        for t in $(sqlite3 -readonly "$db" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"); do
          [ "$first" -eq 1 ] || printf ','
          first=0
          printf '"%s":' "$t"
          out=$(sqlite3 -readonly -json "$db" "SELECT * FROM \\"$t\\"")
          printf '%s' "${out:-[]}"
        done
        printf '}'
      SH
    end

    # The daemon's own account of what it did. The colour escapes are stripped
    # so a snapshot stays greppable.
    def log_script(mount)
      log = @config.log(mount).shellescape
      "[ -f #{log} ] && sed 's/\\x1b\\[[0-9;]*m//g' #{log} || true"
    end

    # path => {type:, size:}, relative to dir.
    def tree_of(dir)
      out = @client.sh("timeout #{MOUNT_TIMEOUT} find #{dir.shellescape} " \
                       "-mindepth 1 -printf '%y\\t%s\\t%P\\n' 2>/dev/null")
      out.lines.filter_map do |line|
        type, size, rel = line.chomp.split("\t", 3)
        next if rel.nil? || rel.empty?

        [rel, { type: type, size: size.to_i }]
      end.to_h
    end

    def read_all(dir, tree)
      content = {}
      unreadable = {}
      tree.each do |rel, entry|
        next unless entry[:type] == "f"

        res = @client.run("timeout #{MOUNT_TIMEOUT} cat -- #{File.join(dir, rel).shellescape}")
        if res.success?
          content[rel] = res.stdout
        else
          unreadable[rel] = res.stderr.strip.empty? ? "unreadable" : res.stderr.strip
        end
      end
      [content, unreadable]
    end

    def gather_server
      # Listed inside the container: the posix driver keeps user content as
      # plain files under storage/users/users/<owner>/.
      tree = @server.sh("find #{STORAGE} -printf '%y %10s %p\\n' 2>/dev/null")
                    .lines.map(&:chomp)
      nodes = tree.grep(SPACE_FILE).grep_v(BOOKKEEPING)
      log = @client.sh("cd #{@config.repo.shellescape} && #{@config.compose} " \
                       "logs --no-color --tail #{LOG_LINES} 2>&1").lines.map(&:chomp)

      {
        container: container_facts,
        tree: tree,
        # The same `find` output, as the paths a client sees.
        files: nodes.map { |l| l.sub(SPACE, "") }.sort,
        dirs: tree.grep(SPACE_DIR).grep_v(BOOKKEEPING)
                  .map { |l| l.sub(SPACE, "") }.sort,
        sizes: nodes.to_h { |l| [l.sub(SPACE, ""), l[/^\S+ +(\d+) /, 1].to_i] },
        log: log,
        errors: log.grep(/\b(error|fatal|panic)\b/i)
      }
    end

    def container_facts
      res = @client.run("docker inspect -f " \
                        "'{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}} {{.State.StartedAt}}' " \
                        "#{@config.container.shellescape}")
      return { exists: false, status: "", health: "", started: "" } unless res.success?

      status, health, started = res.stdout.strip.split(" ", 3)
      { exists: true, status: status.to_s, health: health.to_s, started: started.to_s }
    end

    def relative(paths, dir) = paths.map { |p| p.delete_prefix("#{dir}/") }.sort

    def yaml(str)
      YAML.safe_load(str.to_s) || {}
    rescue Psych::Exception
      {}
    end

    def json(str, fallback = nil)
      JSON.parse(str.to_s)
    rescue JSON::ParserError
      fallback
    end
  end
end
