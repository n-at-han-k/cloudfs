require "helper"

class ClientOpMoveFileTest < E2E::Case
  host "client-op-move-file", port: 18545

  step "the server and both mounts come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    client_write "ta", "old.txt", "move-me\n"
    settle

    mount("ta")[:files].should.include "old.txt"
    mount("tb")[:files].should.include "old.txt"
    content("tb", "old.txt").should == "move-me\n"
  end

  step "a file moved on client A is moved on the server and client B" do
    before = journal_row("ta", "old.txt")
    before["remote_fileid"].to_s.should.not.be.empty

    client_mv "ta", "old.txt", "new.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "old.txt"
    mount("ta")[:files].should.include "new.txt"
    content("ta", "new.txt").should == "move-me\n"
    server[:files].should.not.include "old.txt"
    server[:files].should.include "new.txt"
    mount("ta")[:files].none? { |f| f.include?("conflict") }.should.be.true

    row_a = journal_row("ta", "new.txt")
    row_a["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_a["sync_error"].to_s.should.be.empty
    journal_row("ta", "old.txt")["path"].should.be.nil

    settle

    mount("tb")[:files].should.not.include "old.txt"
    mount("tb")[:files].should.include "new.txt"
    content("tb", "new.txt").should == "move-me\n"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true
    row_b = journal_row("tb", "new.txt")
    row_b["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_b["sync_error"].to_s.should.be.empty
    journal_row("tb", "old.txt")["path"].should.be.nil
  end
end
