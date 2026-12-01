module E2E
  class Case < Minitest::Test
    class << self
      attr_reader :config

      def host(name, port:)
        @config = Config.new(name, port: port)
        define_method(:"test_#{name.tr("-", "_")}") { run_steps }
      end

      def steps = @steps ||= []

      def step(name, &block)
        steps << [name, block]
      end
    end

    def config = self.class.config

    def facts = @facts ||= Facts.new(config)

    def progress = @progress ||= Run.for(config.name)

    def run_steps
      steps = self.class.steps
      progress.started(config, steps.map(&:first))
      limit = progress.target(steps.size)

      steps.each_with_index do |(name, block), index|
        number = index + 1
        next if number <= progress.completed
        break if number > limit

        E2E.reporter&.step_started(number, name)
        started = Time.now
        begin
          facts.refresh!
          instance_exec(&block)
          elapsed = Time.now - started
          snapshot = facts.snapshot!(label(number, name))
          progress.passed(number, elapsed, snapshot)
          E2E.reporter&.step_passed(elapsed, snapshot)
        rescue Exception => e
          elapsed = Time.now - started
          snapshot = facts.snapshot!(label(number, name))
          progress.failed(number, elapsed, snapshot, e.message, E2E.where(e))
          E2E.reporter&.step_failed(elapsed, e, snapshot, facts.complaints)
          raise
        end
      end

      progress.done!(steps.size) if progress.completed >= steps.size
    end

    def teardown
      return unless progress.teardown?

      stop_everything
      FileUtils.rm_rf(config.scratch)
      return warn("e2e: #{config.scratch} survived teardown") if File.exist?(config.scratch)

      progress.clear!
    end

    def mount(name) = facts.mount(name)
    def server = facts.server
    def cli = facts.cli

    def content(name, path) = mount(name)[:content][path]

    def journal_row(name, path)
      mount(name)[:journal].find { |row| row["path"] == path } || {}
    end

    def reset
      stop_everything
      FileUtils.rm_rf(config.scratch)
      FileUtils.rm_rf(config.snapshots)
      FileUtils.mkdir_p(config.dirs)
      facts.refresh!
    end

    def server_up
      with_build_lock do
        sh!("cd #{config.repo.shellescape} && #{config.compose} up -d --build")
      end
      wait_until("opencloud answers /health", timeout: 120) { healthy? }
      facts.refresh!
    end

    def mount_up(name)
      FileUtils.mkdir_p([config.root(name), config.mnt(name)])
      password = File.join(config.scratch, "dav-password")
      File.write(password, config.dav_pass)
      sh!([config.openvfs, "mount", "add", name,
           config.root(name), config.mnt(name), "--force",
           "--remote", config.dav_url, "--remote-insecure",
           "--remote-user", config.dav_user,
           "--poll-interval", config.poll_interval].shelljoin +
          " < #{password.shellescape}")
      sh!([config.openvfs, "-v", "mount", "up", name].shelljoin)
      wait_until("#{name} is mounted", timeout: 30) { mounted?(config.mnt(name)) }
      facts.refresh!
    end

    def mount_down(name)
      local.run([config.openvfs, "mount", "down", name].shelljoin)
      facts.refresh!
    end

    def client_write(name, path, content)
      full = File.join(config.mnt(name), path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, content)
      facts.refresh!
    end

    def client_mkdir(name, path)
      FileUtils.mkdir_p(File.join(config.mnt(name), path))
      facts.refresh!
    end

    def client_rm(name, path)
      FileUtils.rm_r(File.join(config.mnt(name), path))
      facts.refresh!
    end

    def server_write(path, content)
      dav("PUT", path, content, expect: [201, 204])
      facts.refresh!
    end

    def server_mkdir(path)
      dav("MKCOL", path, nil, expect: [201, 405])
      facts.refresh!
    end

    def server_rm(path)
      dav("DELETE", path, nil, expect: [204, 404])
      facts.refresh!
    end

    def server_mv(from, to)
      dest = URI.join(config.dav_url, to).to_s
      dav("MOVE", from, nil, expect: [201, 204], headers: { "Destination" => dest, "Overwrite" => "T" })
      facts.refresh!
    end

    def server_copy(from, to)
      dest = URI.join(config.dav_url, to).to_s
      dav("COPY", from, nil, expect: [201, 204], headers: { "Destination" => dest, "Overwrite" => "T" })
      facts.refresh!
    end

    def server_proppatch(path, properties_xml)
      body = <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <d:propertyupdate xmlns:d="DAV:">
          <d:set><d:prop>#{properties_xml}</d:prop></d:set>
        </d:propertyupdate>
      XML
      dav("PROPPATCH", path, body, expect: [207, 200, 204], headers: { "Content-Type" => "application/xml" })
      facts.refresh!
    end

    def settle(cycles = 3)
      sleep(Config::POLL_SECONDS * cycles)
      facts.refresh!
    end

    private

    def local = facts.client_target

    def mounted?(path) = local.check(:check_file_is_mounted, path)

    def healthy?
      uri = URI("https://127.0.0.1:#{config.port}/health")
      Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                      verify_mode: OpenSSL::SSL::VERIFY_NONE,
                      open_timeout: 5, read_timeout: 5) do |http|
        http.get(uri.request_uri).code == "200"
      end
    rescue StandardError
      false
    end

    def dav(method, path, body, expect:, headers: {})
      uri = URI.join(config.dav_url, path)
      req = Net::HTTPGenericRequest.new(method, !body.nil?, true, uri.request_uri)
      req.basic_auth(config.dav_user, config.dav_pass)
      headers.each { |k, v| req[k] = v }
      req.body = body if body
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                            verify_mode: OpenSSL::SSL::VERIFY_NONE) { |http| http.request(req) }
      return res if expect.include?(res.code.to_i)

      flunk "#{method} #{uri} answered #{res.code}: #{res.body}"
    end

    def sh!(cmd)
      res = local.run(cmd)
      return res.stdout if res.success?

      flunk "#{cmd}\nexit #{res.exit_status}\n#{res.stdout}#{res.stderr}"
    end

    def stop_everything
      cli[:config][:mounts].each_key { |name| mount_down(name) }
      leftover = Cleanup.call(config.scratch)
      warn "e2e: still mounted after teardown: #{leftover.join(", ")}" unless leftover.empty?
      local.run("cd #{config.repo.shellescape} && #{config.compose} down -v")
      facts.refresh!
    end

    def with_build_lock
      FileUtils.mkdir_p(Config::TMP)
      File.open(File.join(Config::TMP, "build.lock"), File::CREAT | File::RDWR) do |lock|
        lock.flock(File::LOCK_EX)
        begin
          yield
        ensure
          lock.flock(File::LOCK_UN)
        end
      end
    end

    def wait_until(what, timeout:, interval: 1)
      deadline = Time.now + timeout
      loop do
        return if yield
        flunk "timed out after #{timeout}s waiting until #{what}" if Time.now > deadline

        sleep interval
      end
    end

    def label(number, name)
      slug = name.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
      format("step-%<n>02d-%<slug>s", n: number, slug: slug)
    end
  end
end
