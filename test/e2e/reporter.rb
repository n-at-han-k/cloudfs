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
  # One scenario at a time: a step's line is opened when it starts and closed
  # when it ends, which two scenarios would interleave into nonsense. A run of
  # several at once uses ParallelReporter instead.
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

    def start
      @io.puts
    end

    # A scenario is about to start. `name` is the generated test method, so the
    # scenario's own name comes off the class.
    def prerecord(klass, _name)
      @io.puts
      scenario = klass.respond_to?(:config) && klass.config
      @io.puts bold(scenario ? scenario.name : klass.name)
    end

    def step_started(number, name)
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

    def report
      @io.puts
    end

    private

    def truncate(str, width = WIDTH)
      str.length > width ? "#{str[0, width - 1]}…" : str
    end

    def bold(str) = @color ? "\e[1m#{str}\e[0m" : str
    def green(str) = @color ? "\e[32m#{str}\e[0m" : str
    def red(str) = @color ? "\e[31m#{str}\e[0m" : str
  end

  # Swaps minitest's dot-per-test progress reporter for one of ours, and puts
  # it ahead of SummaryReporter so a live region is torn down before the
  # failure details and totals are printed — CompositeReporter#report walks its
  # reporters in order.
  module Plugin
    def self.minitest_plugin_options(opts, options)
      opts.on "--parallel", "Live dashboard for scenarios running at once" do
        options[:e2e_parallel] = true
      end
    end

    def self.minitest_plugin_init(options)
      io = options[:io] || $stdout
      composite = Minitest.reporter
      composite.reporters.reject! { |r| r.is_a?(Minitest::ProgressReporter) }

      E2E.reporter =
        if options[:e2e_parallel]
          begin
            ParallelReporter.new(io)
          rescue ParallelReporter::NoTerminal => e
            abort "e2e: #{e.message}"
          end
        else
          Reporter.new(io)
        end

      composite.reporters.unshift(E2E.reporter)
    end
  end
end
