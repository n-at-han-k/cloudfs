# frozen_string_literal: true

require "fileutils"
require "json"
require "time"

require_relative "config"
require_relative "run"

module E2E
  # What the rake tasks call. It writes the scenario's state file, runs the
  # test process if there is anything to do, and prints where things stand.
  #
  # Nothing is passed to the test process: it reads the same file.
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

    # `rake test:e2e:all` sets every scenario's target, runs them one after
    # another in a single process so there is one reporter and one summary,
    # then reports where each of them ended up.
    def self.all(files)
      files.each { |file| Run.for(scenario(file)).advance!(to: "all") }
      system(RbConfig.ruby, "-I", "test", "-e",
             'Dir["test/*_test.rb"].sort.each { |f| require File.expand_path(f) }')
      puts
      files.each { |file| puts Run.for(scenario(file)).line }
    end

    def self.scenario(file) = File.basename(file, "_test.rb").tr("_", "-")

    # Every scenario that is still standing. A scenario run to completion
    # clears its own file, so the list is exactly what is still up.
    def self.status_all
      files = Dir[File.join(Config::TMP, "*.json")].sort
      return puts "nothing running" if files.empty?

      files.each { |file| puts Run.for(File.basename(file, ".json")).line }
    end
  end
end
