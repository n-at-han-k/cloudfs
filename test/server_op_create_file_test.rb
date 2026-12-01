require "helper"

class ServerOpCreateFileTest < E2E::Case
  host "server-op-create-file", port: 18510

  step "the server and mount come up" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "a file created on the server appears on the client" do
    server_write "hello.txt", "hello-from-server\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "hello.txt"
    content("ta", "hello.txt").should == "hello-from-server\n"
    server[:files].should.include "hello.txt"
  end
end
