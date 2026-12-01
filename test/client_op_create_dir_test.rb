require "helper"

class ClientOpCreateDirTest < E2E::Case
  host "client-op-create-dir", port: 18543

  step "the server and both mounts come up" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    settle
  end

  step "a directory created on client A appears on the server and client B" do
    client_mkdir "ta", "subdir"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:dirs].should.include "subdir"
    server[:dirs].should.include "subdir"

    row_a = journal_row("ta", "subdir")
    row_a["remote_fileid"].to_s.should.not.be.empty
    row_a["remote_etag"].to_s.should.not.be.empty
    row_a["sync_error"].to_s.should.be.empty

    settle

    mount("tb")[:dirs].should.include "subdir"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true
    row_b = journal_row("tb", "subdir")
    row_b["remote_fileid"].to_s.should == row_a["remote_fileid"].to_s
    row_b["sync_error"].to_s.should.be.empty
  end
end
