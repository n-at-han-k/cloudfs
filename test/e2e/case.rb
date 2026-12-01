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

    def no_hydrate!
      facts.hydrate_content = false
    end

    def mount_read(name, path)
      res = facts.client_target.run("timeout 15 cat -- #{File.join(config.mnt(name), path).shellescape}")
      flunk "cat #{path} failed: #{res.stderr}" unless res.success?
      res.stdout
    end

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
      wait_until("opencloud dav answers", timeout: 120) { dav_ready? }
      facts.refresh!
    end

    def mount_up(name, transfer_speed: nil)
      FileUtils.mkdir_p(config.root(name))
      begin
        FileUtils.mkdir_p(config.mnt(name))
      rescue Errno::EEXIST, Errno::ENOTCONN
        local.run("fusermount3 -uz #{config.mnt(name).shellescape} 2>/dev/null || umount -l #{config.mnt(name).shellescape} 2>/dev/null || true")
        FileUtils.mkdir_p(config.mnt(name))
      end
      password = File.join(config.scratch, "dav-password")
      File.write(password, config.dav_pass)
      add = [config.cloudfs, "mount", "add", name,
             config.root(name), config.mnt(name), "--force",
             "--remote", config.dav_url, "--remote-insecure",
             "--remote-user", config.dav_user,
             "--poll-interval", config.poll_interval]
      add += ["--transfer-speed", transfer_speed] if transfer_speed
      sh!(add.shelljoin + " < #{password.shellescape}")
      sh!([config.cloudfs, "-v", "mount", "up", name].shelljoin)
      wait_until("#{name} is mounted", timeout: 30) { mounted?(config.mnt(name)) }
      facts.refresh!
    end

    def mount_down(name)
      local.run([config.cloudfs, "mount", "down", name].shelljoin)
      wait_until("#{name} is unmounted", timeout: 30) { !mounted?(config.mnt(name)) }
    rescue Minitest::Assertion
      local.run("fusermount3 -uz #{config.mnt(name).shellescape} 2>/dev/null || umount -l #{config.mnt(name).shellescape} 2>/dev/null || true")
      wait_until("#{name} is unmounted", timeout: 15) { !mounted?(config.mnt(name)) }
    ensure
      facts.refresh!
    end

    def uploads(name) = mount(name)[:uploads] || []

    def upload_pause(name, id)
      sh!([config.cloudfs, "uploads", "pause", id.to_s, "--mount", name].shelljoin)
      facts.refresh!
    end

    def upload_resume(name, id)
      sh!([config.cloudfs, "uploads", "resume", id.to_s, "--mount", name].shelljoin)
      facts.refresh!
    end

    def wait_upload(name, rel, state:, timeout: 60)
      wait_until("#{rel} upload is #{state}", timeout: timeout) do
        facts.refresh!
        uploads(name).any? { |u| u["rel"] == rel && u["state"] == state }
      end
      uploads(name).find { |u| u["rel"] == rel && u["state"] == state }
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

    def client_mv(name, from, to)
      src = File.join(config.mnt(name), from)
      dst = File.join(config.mnt(name), to)
      FileUtils.mkdir_p(File.dirname(dst))
      FileUtils.mv(src, dst)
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

    def server_exec(cmd)
      res = facts.server_target.run(cmd)
      return res.stdout if res.success?

      flunk "#{cmd}\nexit #{res.exit_status}\n#{res.stdout}#{res.stderr}"
    end

    def server_node_path(fileid)
      space, node = fileid.to_s.split("!", 2)
      flunk "bad fileid #{fileid.inspect}" if space.to_s.empty? || node.to_s.empty?

      root = "/var/lib/opencloud/storage/users"
      computed = File.join(root, "spaces", pathify(space, 1, 2), "nodes", pathify(node, 4, 2))
      return computed if server_exec("test -e #{computed.shellescape} && echo yes || echo no").strip == "yes"

      py = <<~PY
        import os, sys
        needle = sys.argv[1].encode()
        for base in ['/var/lib/opencloud/storage/users/users', '/var/lib/opencloud/storage/users/spaces']:
          for dirpath, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in ['.oc-nodes']]
            for name in dirs + files:
              p = os.path.join(dirpath, name)
              try:
                v = os.getxattr(p, 'user.oc.id')
              except Exception:
                continue
              if v == needle:
                print(p)
                sys.exit(0)
        sys.exit(1)
      PY
      found = server_exec("python3 -c #{py.shellescape} #{node.shellescape}").strip
      flunk "could not locate decomposedfs node for #{fileid}" if found.empty?
      found
    end

    def server_mpk_path(fileid)
      "#{server_node_path(fileid)}.mpk"
    end

    def server_mpk_get(fileid, key)
      node = server_node_path(fileid)
      mpk = "#{node}.mpk"
      py = <<~PY
        import msgpack, os, sys
        mpk, node, key = sys.argv[1], sys.argv[2], sys.argv[3]
        try:
          with open(mpk, 'rb') as f:
            data = msgpack.unpack(f, raw=True)
          v = data.get(key.encode(), b'')
          sys.stdout.buffer.write(v if isinstance(v, (bytes, bytearray)) else str(v).encode())
          sys.exit(0)
        except FileNotFoundError:
          pass
        try:
          v = os.getxattr(node, key)
          sys.stdout.buffer.write(v)
        except Exception:
          pass
      PY
      server_exec("python3 -c #{py.shellescape} #{mpk.shellescape} #{node.shellescape} #{key.shellescape}")
    end

    def server_mpk_set(fileid, key, value)
      node = server_node_path(fileid)
      mpk = "#{node}.mpk"
      py = <<~PY
        import msgpack, os, sys
        mpk, node, key, value = sys.argv[1], sys.argv[2], sys.argv[3].encode(), sys.argv[4].encode()
        if os.path.exists(mpk):
          with open(mpk, 'rb') as f:
            data = msgpack.unpack(f, raw=True)
          data[key] = value
          with open(mpk, 'wb') as f:
            msgpack.pack(data, f, use_bin_type=True)
        try:
          os.setxattr(node, key, value)
        except Exception:
          pass
      PY
      server_exec("python3 -c #{py.shellescape} #{mpk.shellescape} #{node.shellescape} #{key.shellescape} #{value.to_s.shellescape}")
      facts.refresh!
    end

    def server_bump_etag(fileid, dav_path = nil)
      # decomposedfs etag can be overridden by user.oc.tmp.etag in node metadata.
      etag = format('%032x', rand(2**128))
      node = server_node_path(fileid)
      mpk = "#{node}.mpk"
      py = <<~PY
        import msgpack, sys
        path, key, value = sys.argv[1], sys.argv[2].encode(), sys.argv[3].encode()
        try:
          with open(path, 'rb') as f:
            data = msgpack.unpack(f, raw=True)
        except FileNotFoundError:
          data = {}
        data[key] = value
        with open(path, 'wb') as f:
          msgpack.pack(data, f, use_bin_type=True)
      PY
      server_exec("python3 -c #{py.shellescape} #{mpk.shellescape} user.oc.tmp.etag #{etag.shellescape}")
      server_exec("setfattr -n user.oc.tmp.etag -v #{etag.shellescape} #{node.shellescape} 2>/dev/null || true")
      if dav_path
        # Trigger ocis metadata refresh so the new tmp.etag is served by PROPFIND.
        server_proppatch(dav_path, '<x:cloudfs-etag-bump xmlns:x="http://example.com/ns">1</x:cloudfs-etag-bump>')
      else
        facts.refresh!
      end
    end

    def server_move_node_no_dav(fileid, new_name, new_parent_fileid = nil)
      space, node = fileid.to_s.split("!", 2)
      new_parent_fileid ||= begin
        parentid = server_mpk_get(fileid, "user.oc.parentid")
        "#{space}!#{parentid}"
      end
      _, new_parent = new_parent_fileid.to_s.split("!", 2)

      src = server_node_path(fileid)
      old_parent = "#{space}!#{server_mpk_get(fileid, 'user.oc.parentid')}"
      old_parent_path = server_node_path(old_parent)
      new_parent_path = server_node_path(new_parent_fileid)
      old_name = server_mpk_get(fileid, "user.oc.name")

      py = <<~PY
        import msgpack, os, sys, shutil
        src, old_parent, new_parent, old_name, new_name, parentid, nodeid = sys.argv[1:8]
        # xattrs layout: the node is the file itself in the parent dir; rename it.
        if src.startswith(old_parent + os.sep) or src.startswith(old_parent + '/') or old_parent in src:
          old_path = os.path.join(old_parent, old_name)
          new_path = os.path.join(new_parent, new_name)
          if os.path.exists(old_path) and not os.path.exists(new_path):
            os.rename(old_path, new_path)
            src2 = new_path
          else:
            src2 = src if os.path.exists(src) else new_path
          try:
            os.setxattr(src2, 'user.oc.name', new_name.encode())
            os.setxattr(src2, 'user.oc.parentid', parentid.encode())
          except Exception:
            pass
        else:
          # legacy symlink layout
          def pathify(id, depth, width):
            b = ''
            i = 0
            while i < depth:
              if len(id) <= i*width+width:
                break
              b += id[i*width:i*width+width] + '/'
              i += 1
            b += id[i*width:]
            return b
          old_link = os.path.join(old_parent, old_name)
          new_link = os.path.join(new_parent, new_name)
          rel = os.path.join('../../../../../', pathify(nodeid, 4, 2))
          if os.path.lexists(old_link):
            os.remove(old_link)
          try:
            os.symlink(rel, new_link)
          except Exception:
            pass
          for p in (src, src + '.mpk'):
            if os.path.exists(p):
              try:
                os.setxattr(p, 'user.oc.name', new_name.encode())
                os.setxattr(p, 'user.oc.parentid', parentid.encode())
              except Exception:
                pass
        mpk = src + '.mpk'
        if os.path.exists(mpk):
          with open(mpk, 'rb') as f:
            data = msgpack.unpack(f, raw=True)
          data[b'user.oc.name'] = new_name.encode()
          data[b'user.oc.parentid'] = parentid.encode()
          with open(mpk, 'wb') as f:
            msgpack.pack(data, f, use_bin_type=True)
      PY
      server_exec("python3 -c #{py.shellescape} #{src.shellescape} #{old_parent_path.shellescape} #{new_parent_path.shellescape} #{old_name.shellescape} #{new_name.shellescape} #{new_parent.shellescape} #{node.shellescape}")
      server_bump_etag(old_parent)
      server_bump_etag(new_parent_fileid) if new_parent_fileid != old_parent
      facts.refresh!
    end

    private

    def pathify(id, depth, width)
      b = +""
      i = 0
      while i < depth
        break if id.length <= i * width + width

        b << id[i * width, width]
        b << "/"
        i += 1
      end
      b << id[i * width..] if i * width < id.length
      b
    end

    def settle(cycles = 3)
      sleep(Config::POLL_SECONDS * cycles)
      facts.refresh!
    end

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

    def dav_ready?
      uri = URI.join(config.dav_url, "")
      req = Net::HTTPGenericRequest.new("PROPFIND", true, true, uri.request_uri)
      req.basic_auth(config.dav_user, config.dav_pass)
      req["Depth"] = "0"
      req["Content-Type"] = "application/xml; charset=utf-8"
      req.body = '<?xml version="1.0"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>'
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                            verify_mode: OpenSSL::SSL::VERIFY_NONE,
                            open_timeout: 5, read_timeout: 10) { |http| http.request(req) }
      res.code.to_i == 207
    rescue StandardError
      false
    end

    def dav(method, path, body, expect:, headers: {})
      escaped = path.to_s.split("/").map { |s| URI.encode_www_form_component(s).gsub("+", "%20") }.join("/")
      uri = URI.join(config.dav_url, escaped)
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
