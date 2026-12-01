# frozen_string_literal: true

require "helper"

# Mount A alone, then mount B added to a remote that already holds a file.
#
# The part neither other scenario covers: a client that joins late has to
# discover what is already on the server rather than receive it as a change,
# and A must not lose anything while it does.
class StandardClientDelayedBTest < E2E::Case
  host "standard-client-delayed-b", port: 18505

  step "the server and mount A come up" do
    reset
    server_up
    mount_up "ta"
    settle

    mount("ta")[:mounted].should.be.true
  end

  step "mount A and the server agree before B exists" do
    client_write "ta", "from-a.txt", "hello-from-a\n"
    settle

    mount("ta")[:tree].should.include "from-a.txt"
    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-a\n".bytesize

    row = journal_row("ta", "from-a.txt")
    row["remote_etag"].to_s.should.not.be.empty
    row["last_synced_etag"].to_s.should.not.be.empty
    row["dirty"].to_i.should == 0
    row["sync_error"].to_s.should.be.empty
  end

  step "mount B discovers the file that was already there" do
    mount_up "tb"
    settle

    mount("tb")[:mounted].should.be.true
    mount("tb")[:tree].should.include "from-a.txt"
    content("tb", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    journal_row("tb", "from-a.txt")["remote_etag"].to_s.should.not.be.empty

    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:tree].should.include "from-a.txt"
    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
  end

  step "a change made on the server reaches both mounts" do
    server_write "from-a.txt", "hello-from-server-v2\n"
    settle

    content("ta", "from-a.txt").should == "hello-from-server-v2\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-server-v2\n".bytesize

    settle

    content("tb", "from-a.txt").should == "hello-from-server-v2\n"
  end

  step "a file written on mount B reaches the server and mount A" do
    client_write "tb", "from-b.txt", "hello-from-b\n"
    settle

    mount("ta")[:tree].should.include "from-a.txt"
    mount("ta")[:tree].should.include "from-b.txt"
    content("ta", "from-b.txt").should == "hello-from-b\n"
    server[:files].should.include "from-a.txt"
    server[:files].should.include "from-b.txt"
    server[:sizes]["from-b.txt"].should == "hello-from-b\n".bytesize
  end

  step "a deletion on mount A reaches the server and mount B" do
    client_rm "ta", "from-b.txt"
    settle

    mount("tb")[:tree].should.include "from-a.txt"
    mount("tb")[:tree].should.not.include "from-b.txt"
    server[:files].should.include "from-a.txt"
    server[:files].should.not.include "from-b.txt"
  end

  # Either outcome is allowed; what is not allowed is losing the file or
  # wedging either mount.
  step "a file changed on mount A and the server conflicts or converges" do
    client_write "ta", "from-a.txt", "edited-on-a\n"
    server_write "from-a.txt", "edited-on-server\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:tree].should.include "from-a.txt"
    server[:files].should.include "from-a.txt"

    settle

    mount("tb")[:mounted].should.be.true
    mount("tb")[:tree].should.include "from-a.txt"
    server[:files].should.include "from-a.txt"
  end
end
