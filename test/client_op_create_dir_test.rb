require "helper"

class ClientOpCreateDirTest < E2E::Case
  host "client-op-create-dir", port: 18543

  step "the server and both mounts come up" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    settle
  end

  step "a directory created on client A appears on the server and client B" do
    client_mkdir "ta", "subdir"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:dirs].should.include "subdir"
    server[:dirs].should.include "subdir"

    settle

    mount("tb")[:dirs].should.include "subdir"
  end
end
