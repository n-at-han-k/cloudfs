require "helper"

class ServerOpUpdateFileTest < E2E::Case
  host "server-op-update-file", port: 18511

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "note.txt", "v1\n"
    settle

    content("ta", "note.txt").should == "v1\n"
    server[:files].should.include "note.txt"
  end

  step "a file updated on the server is updated on the client" do
    server_write "note.txt", "v2-from-server\n"
    settle

    mount("ta")[:mounted].should.be.true
    content("ta", "note.txt").should == "v2-from-server\n"
    server[:sizes]["note.txt"].should == "v2-from-server\n".bytesize
  end
end
