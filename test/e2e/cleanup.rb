module E2E
  module Cleanup
    TRIES = 5

    UNMOUNT = [["fusermount3", "-u"], ["fusermount", "-u"], ["umount"],
               ["fusermount3", "-uz"], ["umount", "-l"]].freeze

    def self.call(dir)
      unmount(dir)
      kill(dir)
      unmount(dir)
      mountpoints(dir)
    end

    def self.mountpoints(dir)
      File.readlines("/proc/mounts").filter_map do |line|
        point = unescape(line.split(" ")[1].to_s)
        point if under?(point, dir)
      end.sort_by { |point| -point.length }
    rescue Errno::ENOENT
      []
    end

    def self.daemons(dir)
      Dir["/proc/[0-9]*/cmdline"].filter_map do |path|
        args = File.read(path).split("\0")
        next unless File.basename(args[0].to_s) == "cloudfs"
        next unless mount_run?(args)
        next unless args.any? { |arg| under?(arg, dir) }

        Integer(File.basename(File.dirname(path)))
      rescue Errno::ENOENT, Errno::ESRCH, Errno::EACCES, ArgumentError
        nil
      end
    end

    # `cloudfs mount up` passes its own global flags through to the daemon it
    # spawns, so `mount run` is not always at argv[1..2] - a verbose `mount up`
    # leaves `cloudfs -v mount run ...` behind.
    def self.mount_run?(args)
      index = args.index("mount")
      !index.nil? && index.positive? && args[index + 1] == "run"
    end

    def self.unmount(dir)
      TRIES.times do
        points = mountpoints(dir)
        break if points.empty?

        points.each { |point| unmount_one(point) }
        sleep 0.2
      end
    end

    def self.kill(dir)
      signal("TERM", daemons(dir))
      TRIES.times do
        break if daemons(dir).empty?

        sleep 0.4
      end
      signal("KILL", daemons(dir))
    end

    def self.signal(name, pids)
      pids.each do |pid|
        Process.kill(name, pid)
      rescue Errno::ESRCH, Errno::EPERM
        nil
      end
    end

    def self.unmount_one(point)
      UNMOUNT.any? do |tool|
        system(*tool, point, in: File::NULL, out: File::NULL, err: File::NULL)
      end
    end

    def self.under?(path, dir) = path == dir || path.start_with?("#{dir}/")

    def self.unescape(str) = str.gsub(/\\(\d{3})/) { Regexp.last_match(1).to_i(8).chr }
  end
end
