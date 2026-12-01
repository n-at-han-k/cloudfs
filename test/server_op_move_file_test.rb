require "helper"

class ServerOpMoveFileTest < E2E::Case
  host "server-op-move-file", port: 18515

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "old.txt", "move-me\n"
    settle

    mount("ta")[:files].should.include "old.txt"
    content("ta", "old.txt").should == "move-me\n"
  end

  step "a file moved on the server is moved on the client" do
    server_mv "old.txt", "new.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "old.txt"
    mount("ta")[:files].should.include "new.txt"
    content("ta", "new.txt").should == "move-me\n"
    server[:files].should.not.include "old.txt"
    server[:files].should.include "new.txt"
  end
end
