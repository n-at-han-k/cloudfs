require "helper"

class ServerOpMetadataEtagOnlyTest < E2E::Case
  host "server-op-metadata-etag-only", port: 18531

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "meta.txt", "same-content\n"
    settle

    content("ta", "meta.txt").should == "same-content\n"
    row = journal_row("ta", "meta.txt")
    row["remote_etag"].to_s.should.not.be.empty
    row["remote_fileid"].to_s.should.not.be.empty
  end

  step "a server-side etag-only metadata change is observed by the client" do
    before = journal_row("ta", "meta.txt")
    server_bump_etag(before["remote_fileid"], "meta.txt")
    settle

    mount("ta")[:mounted].should.be.true
    content("ta", "meta.txt").should == "same-content\n"
    after = journal_row("ta", "meta.txt")
    after["sync_error"].to_s.should.be.empty
    after["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    after["remote_etag"].to_s.should.not.be.empty
    after["remote_etag"].to_s.should.not == before["remote_etag"].to_s
  end
end
