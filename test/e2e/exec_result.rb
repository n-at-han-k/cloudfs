module E2E
  module ExecResult
    def run_command(cmd, opts = {})
      result = super
      signal = Process.last_status&.termsig

      Specinfra::CommandResult.new(
        stdout: ExecResult.text(result.stdout),
        stderr: ExecResult.text(result.stderr),
        exit_status: signal ? 128 + signal : result.exit_status,
        exit_signal: signal
      )
    end

    def self.text(str)
      str.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?")
    end
  end
end

Specinfra::Backend::Exec.prepend(E2E::ExecResult)
