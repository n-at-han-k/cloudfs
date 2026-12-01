require "helper"

class ServerOpUpdatePlaceholderFileTest < E2E::Case
  host "server-op-update-placeholder-file", port: 18530

  step "the server and mount come up" do
    reset
    server_up
    mount_up "ta"
    no_hydrate!
    settle
  end

  step "a server-created file syncs down as a placeholder" do
    server_write "remote.txt", "v1\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "remote.txt"
    row = journal_row("ta", "remote.txt")
    row["remote_etag"].to_s.should.not.be.empty
    row["state"].to_i.should == 1
  end

  step "a remote update to a placeholder file is reflected without requiring hydration" do
    server_write "remote.txt", "v2-placeholder\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "remote.txt"
    row = journal_row("ta", "remote.txt")
    row["sync_error"].to_s.should.be.empty
    row["state"].to_i.should == 1

    # Explicit read hydrates on demand and must return the updated content.
    mount_read("ta", "remote.txt").should == "v2-placeholder\n"
  end
end
