require "rake"
require "pathname"
require "fileutils"
require "open3"
require "json"

SOURCE_DIRS = ["src"].freeze
BUILD_DIR = "build"

# The gob on PATH, unless GOB_CHECKOUT points at a gob working copy, which lets
# an unreleased fix be tried against this tree before it ships as a gem.
GOB = if (checkout = ENV["GOB_CHECKOUT"])
  "ruby -I#{checkout}/lib #{checkout}/exe/gob"
else
  "gob"
end

desc "Default: build"
task default: [:build]

desc "Transpile every .gob source into #{BUILD_DIR}/ and compile it"
task :build do
  FileUtils.rm_rf(BUILD_DIR)
  FileUtils.mkdir_p(BUILD_DIR)
  sh "#{GOB} transpile src -o ./#{BUILD_DIR}/src"
  FileUtils.cp("go.mod", "#{BUILD_DIR}/go.mod")
  FileUtils.cp("go.sum", "#{BUILD_DIR}/go.sum")
  cd BUILD_DIR do
    sh "go build -o openvfs ./src"
  end
end

def dev_mount_config
  {
    name:        ENV.fetch("NAME", "dev"),
    root:        Pathname.new(ENV.fetch("ROOT", "tmp")).expand_path.to_s,
    mountpoint:  Pathname.new(ENV.fetch("MOUNTPOINT", "tmp/mnt")).expand_path.to_s,
    remote:      ENV.fetch("REMOTE", "https://localhost:18473/remote.php/dav/files/admin/"),
    remote_user: ENV.fetch("REMOTE_USER", "admin"),
    remote_pass: ENV.fetch("REMOTE_PASS", "admin")
  }
end

namespace :mount do
  desc "Register dev mount config and credentials (admin:admin by default)"
  task setup: [:build] do
    cfg = dev_mount_config
    cmd = [
      "./#{BUILD_DIR}/openvfs", "mount", "add",
      cfg[:name], cfg[:root], cfg[:mountpoint],
      "--remote", cfg[:remote],
      "--remote-user", cfg[:remote_user],
      "--remote-insecure",
      "--force"
    ]
    out, status = Open3.capture2e(*cmd, stdin_data: cfg[:remote_pass])
    abort(out) unless status.success?
    puts out
  end
end

desc "Transpile every .gob source into #{BUILD_DIR}/"
task :transpile do
  sh "#{GOB} transpile #{SOURCE_DIRS.join(" ")} -o ./#{BUILD_DIR}"
end

namespace :test do
  desc "Start file-transfer smoke test in tmuxinator (restarts existing session)"
  task :file_transfer do
    session = "openvfs-test"
    config = ".tmuxinator-test.yml"
    system("tmux", "kill-session", "-t", session, out: File::NULL, err: File::NULL)
    sh "tmuxinator", "start", "-p", config
  end

  desc "Run one end-to-end test by name"
  task :e2e, [:name] => ["e2e:spec"] do |_t, args|
    abort("usage: rake test:e2e[<test>] -- see rake test:e2e:list") unless args[:name]
    cd "e2e" do
      sh "ansible-playbook", "tests/#{args[:name]}.yml"
    end
  end

  namespace :e2e do
    desc "Regenerate e2e/roles/state_vars_cli.yml from the CLI's own command tree"
    task spec: [:build] do
      require "yaml"

      out, status = Open3.capture2("./#{BUILD_DIR}/openvfs", "spec")
      abort("openvfs spec failed") unless status.success?

      defaults = { "name" => "t", "mount" => "t" }
      commands = {}
      walk = lambda do |c|
        if c["commands"]
          c["commands"].each { |sub| walk.call(sub) }
        elsif !c["path"].to_s.empty? && c["path"] != "spec"
          argv = c["path"].split(".")
          c.fetch("args", []).each { |a| argv << (defaults[a] || "<#{a}>") }
          c.fetch("flags", []).each do |f|
            key = f["name"]
            next unless defaults.key?(key)
            argv << "--#{key}" << defaults[key]
          end
          entry = { "argv" => argv }
          entry["stdin"] = c.dig("annotations", "stdin") if c.dig("annotations", "stdin")
          commands[c["path"]] = entry
        end
      end
      walk.call(JSON.parse(out))

      path = "e2e/roles/state_vars_cli.yml"
      File.write(path, <<~HEADER + { "cli_commands" => commands }.to_yaml.sub(/\A---\n/, ""))
        # Every command the CLI exposes, with a ready-to-run argv using the e2e
        # test defaults (mount name "t"). Generated from `openvfs spec` by:
        #   rake test:e2e:spec
        #
        # DO NOT EDIT. Regenerate it when the CLI changes.
      HEADER
      puts "Wrote #{path} (#{commands.size} commands)"
    end

    desc "List end-to-end tests"
    task :list do
      puts Dir["e2e/tests/*.yml"].map { |f| File.basename(f, ".yml") }.sort
    end

    # One task per test, so no shell quoting of brackets is needed.
    Dir["e2e/tests/*.yml"].sort.each do |file|
      name = File.basename(file, ".yml")

      desc "Run the #{name} end-to-end test"
      task name => [:spec] do
        cd "e2e" do
          sh "ansible-playbook", "tests/#{name}.yml"
        end
      end
    end
  end
end

desc "Build the file-sync algebra PDF and open it"
task :algebra do
  sh RbConfig.ruby, "hack/file-sync-algebra-pdf.rb", "--open"
end

namespace :db do
  desc "Generate the journal schema diagram and open it"
  task diagram: [:build] do
    db = "/tmp/opencode/openvfs-schema.db"
    svg = "/tmp/opencode/openvfs-schema.svg"
    FileUtils.mkdir_p("/tmp/opencode")
    sh "./#{BUILD_DIR}/openvfs", "schema", "-o", db
    sh "tbls", "out", "-c", ".tbls.yml", "-t", "svg", "-o", svg, "sqlite://#{db}"
    sh "xdg-open", svg
  end
end

namespace :gob do
  desc "Update gob-lang to latest version, refresh Gemfile.lock/gemset.nix, and write gob-lang.nix"
  task :update do
    latest = JSON.parse(`curl -fsSL https://rubygems.org/api/v1/gems/gob-lang.json`)["version"]
    abort("Failed to determine latest gob-lang version") unless $?.success? && latest && !latest.empty?

    major_minor = latest.split(".").first(2).join(".")
    gemfile = File.read("Gemfile")
    updated = gemfile.sub(/^gem "gob-lang",\s*"~> [^"]+"/, "gem \"gob-lang\", \"~> #{major_minor}\"")
    if updated != gemfile
      File.write("Gemfile", updated)
      puts "Updated Gemfile gob-lang pin to ~> #{major_minor}"
    else
      puts "Gemfile gob-lang pin already allows latest (#{latest})"
    end

    env = {
      "BUNDLE_GEMFILE" => File.expand_path("Gemfile"),
      "BUNDLE_FROZEN" => "false"
    }
    cmd = "bundix -l --gemfile=Gemfile --lockfile=Gemfile.lock --gemset=gemset.nix"
    if defined?(Bundler)
      Bundler.with_unbundled_env { sh(env, cmd) }
    else
      sh(env, cmd)
    end

    lock = File.read("Gemfile.lock")
    version = lock[/^    gob-lang \(([\d.]+)\)$/, 1]
    abort("gob-lang version not found in Gemfile.lock") unless version

    platforms = {
      "x86_64-linux"   => "x86_64-linux",
      "aarch64-linux"  => "aarch64-linux",
      "aarch64-darwin" => "arm64-darwin",
      "x86_64-darwin"  => "x86_64-darwin"
    }

    entries = platforms.map do |nix_system, gem_platform|
      url = "https://rubygems.org/downloads/gob-lang-#{version}-#{gem_platform}.gem"
      puts "Fetching #{url}"
      hash = `nix-prefetch-url --type sha256 #{url}`.lines.last&.strip
      abort("Failed to prefetch #{url}") unless $?.success? && hash && !hash.empty?

      [nix_system, gem_platform, hash]
    end

    body = +"# Generated from Gemfile.lock by: rake gob:update\n"
    body << "# gob-lang #{version}\n"
    body << "{\n"
    entries.each do |nix_system, gem_platform, hash|
      body << "  #{nix_system} = {\n"
      body << "    platform = \"#{gem_platform}\";\n"
      body << "    sha256 = \"#{hash}\";\n"
      body << "  };\n"
    end
    body << "}\n"

    File.write("gob-lang.nix", body)
    puts "Wrote gob-lang.nix for gob-lang #{version}"
  end
end
