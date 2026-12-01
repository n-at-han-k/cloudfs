require "helper"

class ServerOpMoveOverwriteTest < E2E::Case
  host "server-op-move-overwrite", port: 18521

  step "the server and mount come up with two synced files" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "src.txt", "from-src\n"
    client_write "ta", "dst.txt", "from-dst\n"
    settle

    content("ta", "src.txt").should == "from-src\n"
    content("ta", "dst.txt").should == "from-dst\n"
  end

  step "a server MOVE overwrites an existing target" do
    server_mv "src.txt", "dst.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "src.txt"
    mount("ta")[:files].should.include "dst.txt"
    content("ta", "dst.txt").should == "from-src\n"
    server[:files].should.not.include "src.txt"
    server[:files].should.include "dst.txt"
  end
end
