module E2E
  class Target
    def self.client(config)
      new(Specinfra::Backend::Exec.new(env: config.env))
    end

    def self.server(config)
      new(Specinfra::Backend::Dockercli.new(docker_container: config.container,
                                            env: config.env))
    end

    attr_reader :backend

    def initialize(backend)
      @backend = backend
    end

    def check(meth, *args) = run(backend.command.get(meth, *args)).success?

    def get(meth, *args) = run(backend.command.get(meth, *args)).stdout

    def run(cmd) = backend.run_command(cmd)

    def sh(cmd) = run(cmd).stdout
  end
end
