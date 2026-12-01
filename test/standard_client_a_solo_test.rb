# frozen_string_literal: true

require "helper"

# One client against the server, with nothing else touching the remote.
#
# The baseline for the two-client scenarios: every step here involves only
# mount A and the server, so anything that fails in standard-client-a-b or
# standard-client-delayed-b but passes here is about two clients sharing a
# remote rather than about syncing at all.
class StandardClientASoloTest < E2E::Case
  host "standard-client-a-solo", port: 18506

  step "the server and mount A come up" do
    reset
    server_up
    mount_up "ta"
  end

  step "mount A starts empty and synced" do
    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.be.empty
    server[:files].should.be.empty
  end

  step "a file written on mount A reaches the server" do
    client_write "ta", "from-a.txt", "hello-from-a\n"
    settle

    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-a\n".bytesize

    row = journal_row("ta", "from-a.txt")
    row["remote_etag"].to_s.should.not.be.empty
    row["last_synced_etag"].to_s.should.not.be.empty
    row["dirty"].to_i.should == 0
    row["sync_error"].to_s.should.be.empty
  end

  # The same state a few sync cycles later: an upload that is undone by the
  # next sync shows up here and nowhere else.
  step "the file survives the next sync cycle" do
    settle

    mount("ta")[:mounted].should.be.true
    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-a\n".bytesize
    mount("ta")[:journal].map { |row| row["path"] }.should.include "from-a.txt"
  end

  step "mount A receives a change made on the server" do
    server_write "from-a.txt", "hello-from-server-v2\n"
    settle

    content("ta", "from-a.txt").should == "hello-from-server-v2\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-server-v2\n".bytesize
  end

  step "a second file reaches both sides" do
    client_write "ta", "second.txt", "hello-second\n"
    settle

    mount("ta")[:files].should == ["from-a.txt", "second.txt"]
    server[:files].should == ["from-a.txt", "second.txt"]
    content("ta", "second.txt").should == "hello-second\n"
    server[:sizes]["second.txt"].should == "hello-second\n".bytesize
  end

  step "a deletion on mount A reaches the server" do
    client_rm "ta", "second.txt"
    settle

    mount("ta")[:files].should == ["from-a.txt"]
    server[:files].should == ["from-a.txt"]
  end

  # Either outcome is allowed; what is not allowed is losing the file or
  # wedging the mount.
  step "a file changed on both sides conflicts or converges" do
    client_write "ta", "from-a.txt", "edited-on-a\n"
    server_write "from-a.txt", "edited-on-server\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "from-a.txt"
    server[:files].should.include "from-a.txt"
  end
end
