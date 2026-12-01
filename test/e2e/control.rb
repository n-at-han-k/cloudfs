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

    # `rake test:e2e:all` sets every scenario's target and then runs them in
    # one process, so there is one reporter and one summary. They run at the
    # same time on minitest's thread pool (see Case.parallelize_me!), which is
    # what --parallel reports on: the live dashboard, rather than the
    # step-at-a-time reporter a single scenario gets.
    def self.all(files)
      files.each { |file| Run.for(scenario(file)).advance!(to: "all") }
      # `--` or ruby takes --parallel for one of its own options rather than
      # leaving it in ARGV for minitest to parse.
      system(RbConfig.ruby, "-I", "test", "-e",
             'Dir["test/*_test.rb"].sort.each { |f| require File.expand_path(f) }',
             "--", "--parallel")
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
