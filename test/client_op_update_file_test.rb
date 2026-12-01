require "helper"

class ClientOpUpdateFileTest < E2E::Case
  host "client-op-update-file", port: 18541

  step "the server and both mounts come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    client_write "ta", "note.txt", "v1\n"
    settle

    content("ta", "note.txt").should == "v1\n"
    content("tb", "note.txt").should == "v1\n"
    server[:files].should.include "note.txt"
  end

  step "a file updated on client A is updated on the server and client B" do
    before = journal_row("ta", "note.txt")
    before["remote_fileid"].to_s.should.not.be.empty

    client_write "ta", "note.txt", "v2-from-a\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    content("ta", "note.txt").should == "v2-from-a\n"
    server[:files].should.include "note.txt"
    server[:sizes]["note.txt"].should == "v2-from-a\n".bytesize
    mount("ta")[:files].none? { |f| f.include?("conflict") }.should.be.true

    row_a = journal_row("ta", "note.txt")
    row_a["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_a["remote_etag"].to_s.should.not.be.empty
    row_a["sync_error"].to_s.should.be.empty

    settle

    content("tb", "note.txt").should == "v2-from-a\n"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true
    row_b = journal_row("tb", "note.txt")
    row_b["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_b["sync_error"].to_s.should.be.empty
  end
end
