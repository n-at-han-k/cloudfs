require "fileutils"
require "json"
require "time"

require_relative "config"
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

      system(RbConfig.ruby, "-I", "test", file) if ran
      puts Run.for(scenario).line
    end

    def self.all(files)
      files.each { |file| Run.for(scenario(file)).advance!(to: "all") }
      system(RbConfig.ruby, "-I", "test", "-e",
             'Dir["test/*_test.rb"].sort.each { |f| require File.expand_path(f) }')
      puts
      files.each { |file| puts Run.for(scenario(file)).line }
    end

    def self.scenario(file) = File.basename(file, "_test.rb").tr("_", "-")

    def self.status_all
      files = Dir[File.join(Config::TMP, "*.json")].sort
      return puts "nothing running" if files.empty?

      files.each { |file| puts Run.for(File.basename(file, ".json")).line }
    end
  end
end
