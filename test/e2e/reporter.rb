module E2E
  class << self
    attr_accessor :reporter
  end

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
      @io.puts "      at: #{E2E.where(error)}"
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

  module Plugin
    def self.minitest_plugin_init(options)
      composite = Minitest.reporter
      composite.reporters.reject! { |r| r.is_a?(Minitest::ProgressReporter) }
      E2E.reporter = Reporter.new(options[:io] || $stdout)
      composite << E2E.reporter
    end
  end
end
