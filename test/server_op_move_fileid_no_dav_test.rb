require "helper"

class ServerOpMoveFileidNoDavTest < E2E::Case
  host "server-op-move-fileid-no-dav", port: 18532

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "old-name.txt", "same-content\n"
    settle

    row = journal_row("ta", "old-name.txt")
    row["remote_fileid"].to_s.should.not.be.empty
    content("ta", "old-name.txt").should == "same-content\n"
  end

  step "a server-side rename keeping the same fileid is handled without DAV MOVE" do
    before = journal_row("ta", "old-name.txt")
    server_move_node_no_dav(before["remote_fileid"], "new-name.txt")
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "old-name.txt"
    mount("ta")[:files].should.include "new-name.txt"
    content("ta", "new-name.txt").should == "same-content\n"

    after = journal_row("ta", "new-name.txt")
    after["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    after["sync_error"].to_s.should.be.empty
    journal_row("ta", "old-name.txt")["path"].should.be.nil
  end
end
