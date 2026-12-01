require "helper"

class ServerOpRestoreChangedFileTest < E2E::Case
  host "server-op-restore-changed-file", port: 18527

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "note.txt", "v1\n"
    settle

    content("ta", "note.txt").should == "v1\n"
  end

  step "the file is deleted locally and changed on the server" do
    client_rm "ta", "note.txt"
    server_write "note.txt", "v2-from-server\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "note.txt"
    content("ta", "note.txt").should == "v2-from-server\n"
    server[:files].should.include "note.txt"
  end
end
