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

    row_a = journal_row("ta", "from-a.txt")
    row_a["remote_fileid"].to_s.should.not.be.empty
    row_a["remote_etag"].to_s.should.not.be.empty
    row_a["sync_error"].to_s.should.be.empty

    settle

    mount("tb")[:files].should.include "from-a.txt"
    content("tb", "from-a.txt").should == "hello-from-a\n"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true

    row_b = journal_row("tb", "from-a.txt")
    row_b["remote_fileid"].to_s.should == row_a["remote_fileid"].to_s
    row_b["remote_etag"].to_s.should.not.be.empty
    row_b["sync_error"].to_s.should.be.empty
  end
end
