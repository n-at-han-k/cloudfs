require "helper"

class ClientOpCreateFileTest < E2E::Case
  host "client-op-create-file", port: 18540

  step "the server and both mounts come up" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    settle
  end

  step "a file created on client A appears on the server and client B" do
    client_write "ta", "from-a.txt", "hello-from-a\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-a\n".bytesize

    settle

    mount("tb")[:files].should.include "from-a.txt"
    content("tb", "from-a.txt").should == "hello-from-a\n"
  end
end
