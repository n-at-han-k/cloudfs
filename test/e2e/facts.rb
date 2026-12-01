module E2E
  class Facts
    MOUNT_TIMEOUT = 15

    LOG_LINES = 300
    DECISION_LINES = 80

    DECISION = /msg="reconcile"|sync action op=|sync: skip blacklisted|previous sync failed, requesting full discovery|discover remote: (recorded|unchanged, subtree not listed|incomplete entry)|sync: done/.freeze

    STORAGE = "/var/lib/opencloud/storage/users"
    SPACE = %r{^.*/storage/users/users/[^/]+/}
    SPACE_FILE = %r{^f .*/storage/users/users/[^/]+/}
    SPACE_DIR = %r{^d .*/storage/users/users/[^/]+/}
    BOOKKEEPING = %r{/storage/users/users/[^/]+/(?:\.oc-|\.Trash(?:/|$))}

    attr_reader :client_target, :server_target
    attr_accessor :hydrate_content

    def initialize(config)
      @config = config
      @client = @client_target = Target.client(config)
      @server = @server_target = Target.server(config)
      @hydrate_content = true
      refresh!
    end

    def refresh!
      @cache = {}
      self
    end

    def cli = fetch(:cli) { gather_cli }

    def client = fetch(:client) { gather_client }

    def server = fetch(:server) { gather_server }

    def mount(name) = client.fetch(name, {})

    def to_h = { cli: cli, client: client, server: server }

    def complaints
      client.flat_map { |name, m|
        (m[:warnings] + m[:decisions].last(DECISION_LINES)).uniq.map { |l| "#{name}: #{l}" }
      } + server[:errors].map { |l| "server: #{l}" }
    rescue StandardError => e
      ["facts: #{e.message}"]
    end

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

    def cloudfs(*args) = ([@config.cloudfs] + args).shelljoin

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
      status = @client.run(cloudfs("status"))
      ls = @client.run(cloudfs("mount", "ls"))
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
      status = yaml(@client.sh(cloudfs("mount", "status", name)))
      running = status["running"] == true

      db = json(@client.sh(db_script(name)), {})
      tree = tree_of(cfg["mountpoint"])
      placeholders = if @hydrate_content
        nil
      else
        (db["files"] || []).each_with_object({}) do |f, h|
          h[f["path"]] = true if f["state"] == 1 && f["is_dir"] == 0
        end
      end
      content, unreadable = read_all(cfg["mountpoint"], tree, placeholders)
      log = @client.sh(log_script(name)).lines.map(&:chomp)

      {
        config: cfg,
        status: status,
        auth: yaml(@client.sh(cloudfs("auth", "status", name))),
        uploads: running ? json(@client.sh(cloudfs("uploads", "ls", "--mount", name))) : nil,
        downloads: running ? json(@client.sh(cloudfs("downloads", "ls", "--mount", name))) : nil,
        mounted: @client.check(:check_file_is_mounted, cfg["mountpoint"]),
        db: db,
        journal: db["files"] || [],
        conflicts: db["conflicts"] || [],
        blacklist: db["blacklist"] || [],
        selectivesync: db["selectivesync"] || [],
        paths: tree_of(cfg["root"]).keys.sort,
        tree: tree,
        files: tree.select { |_, e| e[:type] == "f" }.keys.sort,
        dirs: tree.select { |_, e| e[:type] == "d" }.keys.sort,
        content: content,
        unreadable: unreadable,
        log: log,
        warnings: log.grep(/\b(WRN|ERR|FTL|warn|error)\b/i),
        decisions: log.grep(DECISION)
      }
    end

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

    def log_script(mount)
      log = @config.log(mount).shellescape
      "[ -f #{log} ] && sed 's/\\x1b\\[[0-9;]*m//g' #{log} || true"
    end

    def tree_of(dir)
      out = @client.sh("timeout #{MOUNT_TIMEOUT} find #{dir.shellescape} " \
                       "-mindepth 1 -printf '%y\\t%s\\t%P\\n' 2>/dev/null")
      out.lines.filter_map do |line|
        type, size, rel = line.chomp.split("\t", 3)
        next if rel.nil? || rel.empty?

        [rel, { type: type, size: size.to_i }]
      end.to_h
    end

    def read_all(dir, tree, skip = nil)
      content = {}
      unreadable = {}
      tree.each do |rel, entry|
        next unless entry[:type] == "f"
        next if skip&.include?(rel)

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
      tree = @server.sh("find #{STORAGE} -printf '%y %10s %p\\n' 2>/dev/null")
                    .lines.map(&:chomp)
      nodes = tree.grep(SPACE_FILE).grep_v(BOOKKEEPING)
      log = @client.sh("cd #{@config.repo.shellescape} && #{@config.compose} " \
                       "logs --no-color --tail #{LOG_LINES} 2>&1").lines.map(&:chomp)

      {
        container: container_facts,
        tree: tree,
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
