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
    sh "go build -o cloudfs ./src"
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
      "./#{BUILD_DIR}/cloudfs", "mount", "add",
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
    session = "cloudfs-test"
    config = ".tmuxinator-test.yml"
    system("tmux", "kill-session", "-t", session, out: File::NULL, err: File::NULL)
    sh "tmuxinator", "start", "-p", config
  end

  desc "Run transpiled Gob unit tests"
  task :unit => [:build] do
    cd BUILD_DIR do
      sh "go", "test", "./src/..."
    end
  end

  namespace :e2e do
    desc "Run every scenario"
    task all: [:build] do
      require_relative "test/e2e/control"
      E2E::Control.all(Dir["test/*_test.rb"].sort)
    end

    desc "Unmount and reap anything left behind under tmp/e2e, then remove it"
    task :clean do
      require_relative "test/e2e/control"
      E2E::Control.clean
    end

    desc "Every scenario still standing, and the step it is at"
    task :status do
      require_relative "test/e2e/control"
      E2E::Control.status_all
    end

    # One task per scenario. With no argument it runs to the end; [status],
    # [next] and [stop] act on whatever is standing, and step=N runs up to
    # step N. Progress lives in tmp/e2e/<scenario>.json.
    Dir["test/*_test.rb"].sort.each do |file|
      name = File.basename(file, "_test.rb").tr("_", "-")

      desc "Run #{name}; or [status], [next], [stop], step=N"
      task name, [:command] do |_t, args|
        require_relative "test/e2e/control"
        Rake::Task["build"].invoke unless args[:command] == "status"
        E2E::Control.call(name, file, args[:command], ENV["step"])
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
    db = "/tmp/opencode/cloudfs-schema.db"
    svg = "/tmp/opencode/cloudfs-schema.svg"
    FileUtils.mkdir_p("/tmp/opencode")
    sh "./#{BUILD_DIR}/cloudfs", "schema", "-o", db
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

  desc "Update docs/ from the latest gob docs on GitHub"
  task :"update-docs" do
    api = "https://api.github.com/repos/n-at-han-k/gob/contents/docs"
    files = JSON.parse(`curl -fsSL #{api}`)
    abort("Failed to fetch gob docs listing from #{api}") unless $?.success? && files.is_a?(Array)

    FileUtils.mkdir_p("docs")
    files.select { |f| f["type"] == "file" }.each do |f|
      name = f["name"]
      url = f["download_url"]
      dest = File.join("docs", name)
      abort("Missing download_url for #{name}") unless url

      puts "Fetching #{url}"
      sh "curl", "-fsSL", "-o", dest, url
    end
  end
end

namespace :nix do
  desc "Update dist/nix/cloudfs-binaries.nix from GitHub release assets"
  task :update, [:version] do |_t, args|
    version = (args[:version] || File.read("VERSION")).strip.sub(/^v/, "")
    abort("VERSION is empty") if version.empty?

    base = "https://github.com/n-at-han-k/cloudfs/releases/download/v#{version}"
    assets = {
      "x86_64-linux" => "cloudfs_linux_amd64",
      "aarch64-linux" => "cloudfs_linux_arm64"
    }

    hashes = {}
    assets.each do |nix_system, asset|
      url = "#{base}/#{asset}"
      puts "Fetching #{url}"
      hash = `nix-prefetch-url --type sha256 #{url}`.lines.last&.strip
      abort("Failed to prefetch #{url}") unless $?.success? && hash && !hash.empty?
      hashes[nix_system] = hash
    end

    path = "dist/nix/cloudfs-binaries.nix"
    entries = {}
    if File.exist?(path)
      File.read(path).scan(/"([^"]+)"\s*=\s*\{\s*x86_64-linux\s*=\s*"([^"]+)";\s*aarch64-linux\s*=\s*"([^"]+)";\s*\};/m) do |v, amd64, arm64|
        entries[v] = { "x86_64-linux" => amd64, "aarch64-linux" => arm64 }
      end
    end

    entries[version] = hashes

    body = +"# Generated by: rake nix:update\n"
    body << "{\n"
    entries.keys.sort_by { |v| v.split(".").map { |n| Integer(n) rescue 0 } }.each do |v|
      e = entries[v]
      body << "  \"#{v}\" = {\n"
      body << "    x86_64-linux = \"#{e["x86_64-linux"]}\";\n"
      body << "    aarch64-linux = \"#{e["aarch64-linux"]}\";\n"
      body << "  };\n"
    end
    body << "}\n"

    File.write(path, body)
    puts "Wrote #{path} for cloudfs #{version}"
  end
end
