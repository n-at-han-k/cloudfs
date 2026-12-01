# frozen_string_literal: true

module E2E
  # One side of the test, wrapped around a specinfra backend: the local machine
  # for the client, the opencloud container for the server.
  #
  # specinfra owns everything below this line. It detects what it is talking to
  # (nixos here, alpine in the container), turns a resource method like
  # `:check_file_is_mounted` into the command that family of OS wants, and runs
  # it over the right transport — a local spawn for Exec, `docker exec` for
  # Dockercli — so the suite never spells out a transport or an OS difference.
  class Target
    # The client: the machine the daemon and the CLI run on.
    def self.client(config)
      new(Specinfra::Backend::Exec.new(env: config.env))
    end

    # The server: inside the container, because an endpoint answers with what
    # it is willing to serve and what a step asserts is what the server stored.
    def self.server(config)
      new(Specinfra::Backend::Dockercli.new(docker_container: config.container,
                                            env: config.env))
    end

    attr_reader :backend

    def initialize(backend)
      @backend = backend
    end

    # specinfra's own convention, as Specinfra::Runner applies it: a `check_`
    # resource method is a yes/no question answered by the exit status, and a
    # `get_` one answers with stdout.
    def check(meth, *args) = run(backend.command.get(meth, *args)).success?

    def get(meth, *args) = run(backend.command.get(meth, *args)).stdout

    def run(cmd) = backend.run_command(cmd)

    # stdout of a command whose failure is itself a data point, which is most
    # of them while gathering facts.
    def sh(cmd) = run(cmd).stdout
  end
end
