# frozen_string_literal: true

module E2E
  # A scenario's progress, persisted to tmp/e2e/<scenario>.json after every
  # step.
  #
  # The file is the API. A rake task writes what should happen next, the test
  # process writes what did happen, and `rake test:e2e:status` is a glob. No
  # process has to still be running for any of that to work, because what the
  # file describes is not in a process: the mounts, the container and the
  # scratch tree outlive whatever created them. That is also why `next` works
  # — it does not resume a paused process, it starts a new one and runs the
  # next step against state that is still standing.
  class Run
    # fresh   nothing has run
    # paused  some steps have run and held; both sides are up
    # failed  a step did not hold; both sides are up, at that step
    # done    every step ran and held
    def self.for(scenario) = new(scenario)

    attr_reader :scenario

    def initialize(scenario)
      @scenario = scenario
      @path = Config.state(scenario)
      @state = read
    end

    def completed = @state["completed"].to_i
    def status = @state["status"] || "fresh"
    def steps = @state["steps"] || []
    def port = @state["port"]
    def exist? = File.exist?(@path)

    # `target` is stored as a step number, or "all" for a whole run, because
    # the task that writes it does not know how many steps a scenario has.
    # Absent means all of them, so running a test file directly runs the whole
    # scenario and only an explicit target narrows it.
    def target(count)
      asked = @state.fetch("target", "all")
      asked == "all" ? count : asked.to_i
    end

    def teardown? = @state["teardown"] == true || status == "done"

    # What a rake task asks for. False means there is nothing to do, which is
    # what makes `step=3` a no-op once step 3 has run.
    def advance!(to:)
      return false unless to == "all" || to > completed

      write("target" => to, "teardown" => false)
      true
    end

    def stop!
      write("target" => 0, "teardown" => true)
      true
    end

    # Written by the test process, after every step.
    # Names and numbers the steps, keeping what earlier processes recorded
    # against them — this runs at the start of every process, not every run.
    def started(config, names)
      known = steps.to_h { |step| [step["number"], step] }
      write("port" => config.port,
            "scratch" => config.scratch,
            "snapshots" => config.snapshots,
            "steps" => names.each_with_index.map do |name, index|
              (known[index + 1] || { "result" => "pending" })
                .merge("number" => index + 1, "name" => name)
            end)
    end

    def passed(number, seconds, snapshot)
      record(number, "ok", seconds: seconds, snapshot: snapshot)
      write("completed" => number, "status" => "paused")
    end

    # `completed` stays below the failing step, so `next` retries it once
    # whatever it caught has been fixed.
    def failed(number, seconds, snapshot, message)
      record(number, "failed", seconds: seconds, snapshot: snapshot, message: message)
      write("completed" => number - 1, "status" => "failed", "failed_step" => number)
    end

    def done!(count) = write("completed" => count, "status" => "done")

    def clear!
      File.delete(@path) if File.exist?(@path)
    end

    # One line for `rake test:e2e:status`.
    def line
      return format("%-26s %s", scenario, "not running") unless exist?

      at = steps.find { |step| step["number"] == completed + 1 }
      format("%-26s %-6s %s  %s", scenario, status,
             "#{completed}/#{steps.size}",
             at ? "at: #{at["name"]}" : "")
    end

    private

    def read
      JSON.parse(File.read(@path))
    rescue Errno::ENOENT, JSON::ParserError
      {}
    end

    def record(number, result, **rest)
      entry = steps.find { |step| step["number"] == number } || { "number" => number }
      entry.merge!("result" => result, **rest.transform_keys(&:to_s).compact)
      write("steps" => steps.reject { |step| step["number"] == number }
                            .push(entry).sort_by { |step| step["number"] })
    end

    def write(values)
      @state = @state.merge(values)
                     .merge("scenario" => scenario, "updated_at" => Time.now.utc.iso8601)
      FileUtils.mkdir_p(File.dirname(@path))
      File.write(@path, "#{JSON.pretty_generate(@state)}\n")
      @state
    end
  end
end
