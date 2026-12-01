require "helper"

class ServerOpCopyDeleteBecomesMoveTest < E2E::Case
  host "server-op-copy-delete-becomes-move", port: 18528

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "old-name.txt", "same-content\n"
    settle

    content("ta", "old-name.txt").should == "same-content\n"
  end

  step "server copy+delete is handled as old gone and new present" do
    server_copy "old-name.txt", "new-name.txt"
    server_rm "old-name.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "old-name.txt"
    mount("ta")[:files].should.include "new-name.txt"
    content("ta", "new-name.txt").should == "same-content\n"
    server[:files].should.not.include "old-name.txt"
    server[:files].should.include "new-name.txt"
  end
end
