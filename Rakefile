require "rake"
require "pathname"
require "fileutils"
require "open3"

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

  desc "Start dev mount"
  task up: ["mount:setup"] do
    cfg = dev_mount_config
    sh "./#{BUILD_DIR}/openvfs", "mount", "up", cfg[:name]
  end

  desc "Stop dev mount"
  task down: [:build] do
    cfg = dev_mount_config
    sh "./#{BUILD_DIR}/openvfs", "mount", "down", cfg[:name]
  end

  desc "Run dev mount in foreground"
  task run: ["mount:setup"] do
    cfg = dev_mount_config
    db = Pathname.new(ENV.fetch("DB", "tmp/journal.db")).expand_path.to_s
    socket = Pathname.new(ENV.fetch("SOCKET", "tmp/client.sock")).expand_path.to_s
    sh "./#{BUILD_DIR}/openvfs", "mount", "run", cfg[:root], cfg[:mountpoint],
       "--name", cfg[:name], "--db", db, "--socket", socket, "--remote", cfg[:remote], "--remote-insecure"
  end
end

desc "Transpile every .gob source into #{BUILD_DIR}/"
task :transpile do
  sh "#{GOB} transpile #{SOURCE_DIRS.join(" ")} -o ./#{BUILD_DIR}"
end
