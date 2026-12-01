# frozen_string_literal: true

require "io/console"

module E2E
  # A live view of several scenarios running at once, in the shape docker
  # compose and BuildKit use: finished work scrolls up the screen, and the
  # bottom holds one row per scenario still going, showing the step it is on
  # and how long that step has been running.
  #
  # The rows come from the step hooks, not from prerecord/record. A scenario
  # here is a single minitest test that takes minutes, so those two hooks fire
  # once at each end of it and a row built from them would sit unchanged for
  # the whole run saying nothing about which stage it reached. Steps are the
  # granularity worth watching.
  #
  # Every worker thread calls in, so all state and all drawing is under one
  # mutex, and a ticker thread redraws at 10fps so the timers move while a step
  # sits in `settle`.
  #
  # Minitest's own SummaryReporter still prints the failure details and the
  # totals. This owns the live region only — StatisticsReporter#report prints
  # nothing, so replacing the summary would mean losing both.
  class ParallelReporter < Minitest::AbstractReporter
    # Raised when there is no terminal to draw on, rather than degrading into
    # something subtly broken. The region is redrawn by moving the cursor back
    # over it, so a wrapped line — which is what an unknown width guarantees —
    # makes the rollback move up too few rows and shreds the screen. A pty
    # opened without a size reports a width of 0, and 0 is truthy in Ruby, so
    # it has to be rejected rather than merely defaulted.
    NoTerminal = Class.new(RuntimeError)

    SPINNER = %w[⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏].freeze
    NAME = 26

    # The fixed furniture of a scrolled line: the scenario column, the step
    # number, the result and the elapsed time. What is left is the step name.
    FURNITURE = 46

    Live = Struct.new(:name, :total, :number, :step, :since, :state)

    def initialize(io = $stdout)
      super()
      @io = io
      @width = terminal_width
      @mutex = Mutex.new
      @live = {}
      @lines = 0
      @frame = 0
      @ok = 0
      @bad = 0
    end

    def start
      @started = Minitest.clock_time
      @io.print "\e[?25l"
      @ticker = Thread.new do
        until @stopped
          sleep 0.1
          @mutex.synchronize { draw }
        end
      end
    end

    # Called on the worker thread that is about to run the scenario, so the row
    # can be keyed to it. The step count comes off the class.
    def prerecord(klass, name)
      scenario = klass.respond_to?(:config) && klass.config
      total = klass.respond_to?(:steps) ? klass.steps.size : 0
      @mutex.synchronize do
        @live[Thread.current] =
          Live.new(scenario ? scenario.name : "#{klass}##{name}", total,
                   0, "starting", Minitest.clock_time, :running)
        draw
      end
    end

    def step_started(number, name)
      @mutex.synchronize do
        row = @live[Thread.current]
        next unless row

        row.number = number
        row.step = name
        row.since = Minitest.clock_time
        draw
      end
    end

    def step_passed(seconds, _snapshot)
      @mutex.synchronize do
        @ok += 1
        scroll(green("ok  "), seconds)
      end
    end

    def step_failed(seconds, error, snapshot, complaints)
      detail = detail_for(error, snapshot, complaints)
      @mutex.synchronize do
        @bad += 1
        @live[Thread.current]&.state = :failed
        scroll(red("FAIL"), seconds, detail)
      end
    end

    # The scenario is over, so its row goes.
    def record(result)
      @mutex.synchronize do
        @live.delete(Thread.current)
        draw
      end
      super
    end

    def report
      @mutex.synchronize do
        @stopped = true
        erase
      end
      @ticker&.join
      @io.print "\e[?25h"
    end

    private

    def terminal_width
      raise NoTerminal, "--parallel needs a terminal to draw on" unless @io.respond_to?(:tty?) && @io.tty?

      columns = (IO.console&.winsize&.last).to_i
      raise NoTerminal, "--parallel needs a terminal with a known width" unless columns.positive?

      columns
    end

    def detail_for(error, snapshot, complaints)
      detail = []
      headline = error.message.to_s.lines.first.to_s.strip
      detail << "      #{red(headline)}" unless headline.empty?
      detail << "      snapshot: #{snapshot}" if snapshot
      return detail if complaints.empty?

      detail << "      complaints:"
      complaints.last(10).each { |line| detail << "        #{clip(line, @width - 10)}" }
      detail
    end

    # A finished step, printed above the live region and left there. The caller
    # holds the mutex.
    def scroll(result, seconds, detail = [])
      row = @live[Thread.current]
      line = format("%-*s %3d  %-*s %s %6.1fs",
                    NAME, clip(row&.name.to_s, NAME), row&.number.to_i,
                    step_width, clip(row&.step.to_s, step_width), result, seconds)
      erase
      @io.puts line
      detail.each { |text| @io.puts text }
      draw
    end

    def draw
      return if @stopped

      @frame = (@frame + 1) % SPINNER.size
      lines = [header] + @live.values.map { |row| row_for(row) }
      @io.print lines.map { |line| "\e[2K#{line}\n" }.join
      @io.print "\e[J"
      @io.flush
      @lines = lines.size
    end

    def erase
      return if @lines.zero?

      @io.print "\e[#{@lines}A\e[J"
      @lines = 0
    end

    def header
      running = @live.each_value.count { |row| row.state == :running }
      blue("=> e2e") +
        format("  %d running  %d steps ok  %d failed%s", running, @ok, @bad,
               format("%*.1fs", [@width - 56, 8].max, Minitest.clock_time - @started))
    end

    def row_for(row)
      mark = row.state == :failed ? red("x") : SPINNER[@frame]
      format(" %s %-*s %-6s %-*s %5.1fs", mark,
             NAME, clip(row.name, NAME),
             "#{row.number}/#{row.total}",
             step_width - 7, clip(row.step, step_width - 7),
             Minitest.clock_time - row.since)
    end

    # Colour codes are bytes no width calculation can see, so fields are
    # clipped before they are coloured and whole lines never are.
    def step_width = [@width - FURNITURE, 24].max

    def clip(str, max)
      return str if max < 2 || str.length <= max

      "#{str[0, max - 1]}…"
    end

    def blue(str) = "\e[34m#{str}\e[0m"
    def green(str) = "\e[32m#{str}\e[0m"
    def red(str) = "\e[31m#{str}\e[0m"
  end
end
