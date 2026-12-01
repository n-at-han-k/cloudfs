# frozen_string_literal: true

module E2E
  # One scenario, run as one minitest test.
  #
  # A scenario is a state and a series of steps. Its steps run in the order
  # they are declared, each one acting on a side and then asserting against the
  # facts, and the facts are regathered around every one of them: dropped
  # before the step runs, gathered again the moment the step reads them, and
  # snapshotted to /tmp/ovfs/snapshots/<scenario> once it returns. Nothing a step asserts
  # was read before the thing it is asserting about.
  #
  # The first failing step stops the scenario, because every step after it
  # would be asserting against a state no one meant to create.
  class Case < Minitest::Test
    # Scenarios go on minitest's thread pool. Its Parallel::Test::ClassMethods
    # replaces Runnable.run with one that pushes onto a queue shared by every
    # parallel suite, so three classes holding one test each still run at the
    # same time. Inherited by every scenario, and a no-op when MT_CPU is 1.
    parallelize_me!

    class << self
      attr_reader :config

      # Names this scenario and the opencloud port it gets to itself, and
      # defines the one minitest test that walks its steps.
      def host(name, port:)
        @config = Config.new(name, port: port)
        define_method(:"test_#{name.tr("-", "_")}") { run_steps }
      end

      def steps = @steps ||= []

      # Declares one stage of the scenario: what it does, and what must then be
      # true. `settle` inside the block is how a step waits for sync.
      def step(name, &block)
        steps << [name, block]
      end
    end

    def config = self.class.config

    def facts = @facts ||= Facts.new(config)

    # The scenario's progress on disk. It decides which steps this process
    # runs and whether anything is torn down when it exits. Not `run`, which
    # is Minitest::Test's own method for executing the test.
    def progress = @progress ||= Run.for(config.name)

    # Steps are ordered and stateful, so the suite holds one test per scenario
    # rather than one per step: minitest may run tests in any order, and a step
    # on its own has nothing to assert.
    def run_steps
      steps = self.class.steps
      progress.started(config, steps.map(&:first))
      limit = progress.target(steps.size)

      steps.each_with_index do |(name, block), index|
        number = index + 1
        next if number <= progress.completed   # already run, and still standing
        break if number > limit           # stop here, leave both sides up

        E2E.reporter&.step_started(number, name)
        started = Time.now
        begin
          facts.refresh!
          instance_exec(&block)
          elapsed = Time.now - started
          snapshot = facts.snapshot!(label(number, name))
          progress.passed(number, elapsed, snapshot)
          E2E.reporter&.step_passed(elapsed, snapshot)
        rescue Exception => e # rubocop:disable Lint/RescueException
          elapsed = Time.now - started
          snapshot = facts.snapshot!(label(number, name))
          progress.failed(number, elapsed, snapshot, e.message)
          E2E.reporter&.step_failed(elapsed, e, snapshot, facts.complaints)
          raise
        end
      end

      progress.done!(steps.size) if progress.completed >= steps.size
    end

    # Both sides come down only when the scenario finished every step, or when
    # `[stop]` asked for it. A scenario that is part way through or that failed
    # is left standing — daemons running, server up, snapshots in place — so
    # the step it stopped at can be inspected where it stopped.
    def teardown
      return unless progress.teardown?

      stop_everything
      FileUtils.rm_rf(config.scratch)
      progress.clear!
    end

    # Facts ----------------------------------------------------------------
    # What a step asserts against. All of it comes from Facts; a step never
    # reads a side itself.

    def mount(name) = facts.mount(name)
    def server = facts.server
    def cli = facts.cli

    def content(name, path) = mount(name)[:content][path]

    def journal_row(name, path)
      mount(name)[:journal].find { |row| row["path"] == path } || {}
    end

    # Actions --------------------------------------------------------------
    # Everything a step does to either side. Each one invalidates the facts, so
    # the next read gathers the side as the action left it.

    # Whatever an earlier run left behind is stopped and deleted, so a scenario
    # starts from nothing even if its predecessor was interrupted.
    def reset
      stop_everything
      FileUtils.rm_rf(config.scratch)
      FileUtils.rm_rf(config.snapshots)
      FileUtils.mkdir_p(config.dirs)
      facts.refresh!
    end

    # The health wait is outside the lock, which is where the time goes: only
    # the build and the container start are serialised.
    def server_up
      with_build_lock do
        sh!("cd #{config.repo.shellescape} && #{config.compose} up -d --build")
      end
      wait_until("opencloud answers /health", timeout: 120) { healthy? }
      facts.refresh!
    end

    # Registers a mount, brings it up and waits for the kernel to show it. Its
    # two directories are named after it: <scratch>/root-<name> and
    # <scratch>/mnt-<name>.
    def mount_up(name)
      FileUtils.mkdir_p([config.root(name), config.mnt(name)])
      # The CLI takes the password on stdin, and specinfra's Exec backend does
      # not pipe one, so it comes from a file inside the scratch tree.
      password = File.join(config.scratch, "dav-password")
      File.write(password, config.dav_pass)
      sh!([config.openvfs, "mount", "add", name,
           config.root(name), config.mnt(name), "--force",
           "--remote", config.dav_url, "--remote-insecure",
           "--remote-user", config.dav_user,
           "--poll-interval", config.poll_interval].shelljoin +
          " < #{password.shellescape}")
      sh!([config.openvfs, "mount", "up", name].shelljoin)
      wait_until("#{name} is mounted", timeout: 30) { mounted?(config.mnt(name)) }
      facts.refresh!
    end

    def mount_down(name)
      local.run([config.openvfs, "mount", "down", name].shelljoin)
      facts.refresh!
    end

    # Client state: written through FUSE on the mountpoint, exactly as an
    # application would.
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

    # rm_r, not rm_rf: rm_rf swallows every error, so an unlink the mount
    # refuses would look exactly like one that worked.
    def client_rm(name, path)
      FileUtils.rm_r(File.join(config.mnt(name), path))
      facts.refresh!
    end

    # Server state: straight at the DAV endpoint, so the change arrives the way
    # another client's would.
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

    # Sync is asynchronous: a step that changed state lets a few poll cycles
    # pass before it looks.
    def settle(cycles = 3)
      sleep(Config::POLL_SECONDS * cycles)
      facts.refresh!
    end

    private

    # The client side, as the same specinfra backend the facts come from.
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

    def dav(method, path, body, expect:)
      uri = URI.join(config.dav_url, path)
      req = Net::HTTPGenericRequest.new(method, !body.nil?, true, uri.request_uri)
      req.basic_auth(config.dav_user, config.dav_pass)
      req.body = body if body
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                            verify_mode: OpenSSL::SSL::VERIFY_NONE) { |http| http.request(req) }
      return res if expect.include?(res.code.to_i)

      flunk "#{method} #{uri} answered #{res.code}: #{res.body}"
    end

    # A command whose failure is the test's failure, rather than a data point.
    def sh!(cmd)
      res = local.run(cmd)
      return res.stdout if res.success?

      flunk "#{cmd}\nexit #{res.exit_status}\n#{res.stdout}#{res.stderr}"
    end

    # Safe to run when nothing is up, so `reset` can use it to clear whatever
    # an earlier run left behind.
    def stop_everything
      cli[:config][:mounts].each_key { |name| mount_down(name) }
      # Every mountpoint under the scratch tree, not just the ones this
      # scenario registered: one interrupted before its teardown leaves mounts
      # behind that make the scratch tree undeletable.
      local.run(<<~SH)
        grep ' #{config.scratch}/' /proc/mounts | awk '{print $2}' | while read -r m; do
          fusermount3 -uz "$m" || umount -l "$m" || true
        done
      SH
      local.run("cd #{config.repo.shellescape} && #{config.compose} down -v")
      facts.refresh!
    end

    # Scenarios run in parallel but every one of them builds the same image
    # tag, so only one may be inside `--build` at a time. A file lock rather
    # than a Mutex: each scenario is its own process.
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
