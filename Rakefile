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
end

desc "Build the file-sync algebra PDF and open it"
task :algebra do
  sh RbConfig.ruby, "hack/file-sync-algebra-pdf.rb", "--open"
end
