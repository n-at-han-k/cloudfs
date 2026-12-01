require "helper"

class ServerOpUpdateDownloadedFileTest < E2E::Case
  host "server-op-update-downloaded-file", port: 18522

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "data.txt", "v1\n"
    settle

    content("ta", "data.txt").should == "v1\n"
    server[:files].should.include "data.txt"
  end

  step "the file is hydrated locally before the remote update" do
    # Reading through facts/harness hydrates the file; assert it is present and readable.
    content("ta", "data.txt").should == "v1\n"
    row = journal_row("ta", "data.txt")
    row["remote_etag"].to_s.should.not.be.empty
  end

  step "a remote update to a hydrated file is reflected on the client" do
    server_write "data.txt", "v2-downloaded\n"
    settle

    mount("ta")[:mounted].should.be.true
    content("ta", "data.txt").should == "v2-downloaded\n"
    server[:sizes]["data.txt"].should == "v2-downloaded\n".bytesize
  end
end
