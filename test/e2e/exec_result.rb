# frozen_string_literal: true

module E2E
  # Two corrections to what specinfra's Exec backend hands back. Both matter
  # because every fact in the suite is the stdout or the exit status of one of
  # its commands, and the Dockercli backend used for the server subclasses it.
  #
  # 1. A command killed by a signal is reported as having succeeded.
  #
  #    `spawn_command` ends with
  #
  #      return stdout, stderr, stats.exitstatus
  #
  #    which drops `stats.termsig`, and Process::Status#exitstatus is nil for a
  #    process that was signalled rather than exited. CommandResult then does
  #
  #      @exit_status = args[:exit_status] || 0
  #
  #    so the nil becomes 0 and `success?` answers true. specinfra's Ssh
  #    backend threads a real :exit_signal through; Exec never sets one.
  #
  #    It matters here because the suite reads mountpoints that may be wedged.
  #    A read that was killed would come back as a successful read with no
  #    output — an empty file — when the entire point of recording a path as
  #    unreadable is that it must not look like one that was never there.
  #
  #    `spawn_command` waits with Process.waitpid2 on the calling thread, so
  #    the status it threw away is still in Process.last_status.
  #
  # 2. stdout and stderr come back as ASCII-8BIT, because `spawn_command`
  #    accumulates them with IO#read_nonblock. Any byte above 0x7f — the `…`
  #    in a daemon log line, a UTF-8 filename — then makes
  #    JSON.generate raise `"\xC2" from ASCII-8BIT to UTF-8`, which is to say
  #    a step's snapshot silently fails to be written at exactly the moment
  #    something interesting is in the log.
  #
  # 3. Two scenarios running at once would corrupt each other's environment.
  #
  #    `run_command` wraps every command in `with_env`, which sets the
  #    *process's* ENV, spawns, and restores it. With scenarios on minitest's
  #    thread pool one would overwrite the other's XDG dirs and
  #    COMPOSE_PROJECT_NAME, then spawn `openvfs` against the wrong mount.
  #
  #    So one command runs at a time. The lock covers only the command, not the
  #    sleeping — `settle` and the health wait are where a run's time actually
  #    goes, and they stay concurrent. It also subsumes the image build: every
  #    scenario runs `compose up --build` against the same tag and only one can
  #    be inside it.
  module ExecResult
    def run_command(cmd, opts = {})
      result = E2E.mutex(:command) { super }
      signal = Process.last_status&.termsig

      Specinfra::CommandResult.new(
        stdout: ExecResult.text(result.stdout),
        stderr: ExecResult.text(result.stderr),
        exit_status: signal ? 128 + signal : result.exit_status,
        exit_signal: signal
      )
    end

    # Command output read as bytes, read as text. Invalid bytes are replaced
    # rather than raising, so one unlucky byte in a log cannot cost a snapshot.
    def self.text(str)
      str.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?")
    end
  end
end

Specinfra::Backend::Exec.prepend(E2E::ExecResult)
