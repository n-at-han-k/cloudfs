require "fileutils"
require "open3"
require "json"
require "time"

require_relative "config"
require_relative "cleanup"
require_relative "run"

module E2E
  module Control
    def self.call(scenario, file, command, step)
      run = Run.for(scenario)

      ran = case command
            when "status" then return puts(run.line)
            when "next" then run.advance!(to: run.completed + 1)
            when "stop" then run.stop!
            else run.advance!(to: step ? Integer(step) : "all")
            end

      ok = ran ? system(RbConfig.ruby, "-I", "test", file) : true
      puts Run.for(scenario).line
      exit 1 unless ok
    end

    def self.all(files)
      files.each { |file| Run.for(scenario(file)).advance!(to: "all") }
      ok = system(RbConfig.ruby, "-I", "test", "-e",
                  'Dir["test/*_test.rb"].sort.each { |f| require File.expand_path(f) }')
      puts
      files.each { |file| puts Run.for(scenario(file)).line }
      exit 1 unless ok
    end

    def self.scenario(file) = File.basename(file, "_test.rb").tr("_", "-")

    def self.clean
      scenarios = Dir[File.join(Config::TMP, "*")]
                  .select { |path| File.directory?(path) }
                  .map { |path| File.basename(path) }.sort

      leftover = Cleanup.call(Config::TMP)
      scenarios.each { |scenario| compose_rm("ovfs-#{scenario}") }
      FileUtils.rm_rf(Config::TMP) if leftover.empty?

      return puts "swept #{scenarios.size} scenario(s) from #{Config::TMP}" if leftover.empty?

      puts "could not unmount, so #{Config::TMP} was left in place:"
      leftover.each { |point| puts "  #{point}" }
    end

    def self.compose_rm(project)
      filter = "label=com.docker.compose.project=#{project}"
      ids = docker("ps", "-aq", "--filter", filter)
      docker("rm", "-f", *ids) unless ids.empty?
      volumes = docker("volume", "ls", "-q", "--filter", filter)
      docker("volume", "rm", "-f", *volumes) unless volumes.empty?
    end

    def self.docker(*args)
      out, status = Open3.capture2e("docker", *args)
      status.success? ? out.split : []
    end

    def self.status_all
      files = Dir[File.join(Config::TMP, "*.json")].sort
      return puts "nothing running" if files.empty?

      files.each { |file| puts Run.for(File.basename(file, ".json")).line }
    end
  end
end
