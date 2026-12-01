# frozen_string_literal: true

module E2E
  class << self
    # The reporter the steps talk to. Set when minitest initialises plugins.
    attr_accessor :reporter
  end

  # Prints a scenario as its steps.
  #
  # It replaces minitest's ProgressReporter, which prints one character per
  # test. A scenario here is one test and takes minutes, so that character
  # arrives once the whole thing is over and says nothing about which stage it
  # reached. This prints each step as it starts, how long it took, and — when
  # one does not hold — the snapshot it left behind and what either side was
  # complaining about at the time.
  #
  # The failure's own detail and the run's totals are left to minitest's
  # SummaryReporter, which still runs alongside this one.
  class Reporter < Minitest::AbstractReporter
    WIDTH = 56

    def initialize(io = $stdout)
      super()
      @io = io
      @color = io.respond_to?(:tty?) && io.tty?
    end

    # A scenario is about to start. `name` is the generated test method, so the
    # scenario's own name comes off the class.
    # Called once per test method, so the header is printed only when the
    # class changes: a scenario holds one test, the suite's own tests hold many.
    def prerecord(klass, _name)
      @stepped = false
      scenario = klass.respond_to?(:config) && klass.config
      title = scenario ? scenario.name : klass.name
      return if title == @title

      @title = title
      @io.puts
      @io.puts bold(title)
    end

    # A test with no steps — the suite's own unit tests — still needs a line,
    # or the reporter prints its name and appears to hang.
    def record(result)
      return if @stepped

      @io.printf("  %<res>s %<secs>6.1fs  %<name>s\n",
                 res: result.passed? ? green("ok") : red("FAIL"),
                 secs: result.time, name: result.name)
    end

    def step_started(number, name)
      @stepped = true
      @io.printf("  %<n>2d  %<name>-#{WIDTH}s ", n: number, name: truncate(name))
      @io.flush
    end

    def step_passed(seconds, _snapshot)
      @io.printf("%<ok>s %<secs>6.1fs\n", ok: green("ok"), secs: seconds)
    end

    def step_failed(seconds, error, snapshot, complaints)
      @io.printf("%<fail>s %<secs>6.1fs\n", fail: red("FAIL"), secs: seconds)
      headline = error.message.to_s.lines.first.to_s.strip
      @io.puts "      #{red(headline)}" unless headline.empty?
      @io.puts "      snapshot: #{snapshot}" if snapshot
      return if complaints.empty?

      @io.puts "      complaints:"
      complaints.last(10).each { |line| @io.puts "        #{truncate(line, 100)}" }
    end

    private

    def truncate(str, width = WIDTH)
      str.length > width ? "#{str[0, width - 1]}…" : str
    end

    def bold(str) = @color ? "\e[1m#{str}\e[0m" : str
    def green(str) = @color ? "\e[32m#{str}\e[0m" : str
    def red(str) = @color ? "\e[31m#{str}\e[0m" : str
  end

  # Swaps the dot-per-test progress reporter for the one above, leaving
  # minitest's summary in place.
  module Plugin
    def self.minitest_plugin_init(options)
      composite = Minitest.reporter
      composite.reporters.reject! { |r| r.is_a?(Minitest::ProgressReporter) }
      E2E.reporter = Reporter.new(options[:io] || $stdout)
      composite << E2E.reporter
    end
  end
end
