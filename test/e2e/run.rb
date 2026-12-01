module E2E
  class Run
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

    def target(count)
      asked = @state.fetch("target", "all")
      asked == "all" ? count : asked.to_i
    end

    def teardown? = @state["teardown"] == true || status == "done"

    def advance!(to:)
      return false unless to == "all" || to > completed

      write("target" => to, "teardown" => false)
      true
    end

    def stop!
      write("target" => 0, "teardown" => true)
      true
    end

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

    def failed(number, seconds, snapshot, message, where = nil)
      record(number, "failed", seconds: seconds, snapshot: snapshot,
                               message: message, where: where)
      write("completed" => number - 1, "status" => "failed", "failed_step" => number)
    end

    def done!(count) = write("completed" => count, "status" => "done")

    def clear!
      File.delete(@path) if File.exist?(@path)
    end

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
