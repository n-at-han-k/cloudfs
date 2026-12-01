# frozen_string_literal: true

require "helper"

# Two mounts of the same remote, both up from the start.
#
# Everything standard-client-a-solo covers, plus the part only two clients
# sharing a remote can show: a change made on one has to reach the other
# through the server, so every step here asserts on both mounts.
class StandardClientABTest < E2E::Case
  host "standard-client-a-b", port: 18504

  step "the server and both mounts come up" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
  end

  step "both mounts start empty and synced" do
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    server[:files].should.be.empty
  end

  step "a file written on mount A reaches the server and mount B" do
    client_write "ta", "from-a.txt", "hello-from-a\n"
    settle

    mount("ta")[:tree].should.include "from-a.txt"
    content("ta", "from-a.txt").should == "hello-from-a\n"
    server[:files].should.include "from-a.txt"
    server[:sizes]["from-a.txt"].should == "hello-from-a\n".bytesize
    mount("ta")[:journal].map { |row| row["path"] }.should.include "from-a.txt"

    settle

    mount("tb")[:tree].should.include "from-a.txt"
    content("tb", "from-a.txt").should == "hello-from-a\n"
    mount("tb")[:journal].map { |row| row["path"] }.should.include "from-a.txt"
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

    settle

    mount("tb")[:tree].should.include "from-a.txt"
    mount("tb")[:tree].should.include "from-b.txt"
    content("tb", "from-a.txt").should == "hello-from-server-v2\n"
    content("tb", "from-b.txt").should == "hello-from-b\n"
  end

  step "a deletion on mount A reaches the server and mount B" do
    client_rm "ta", "from-b.txt"
    settle

    mount("tb")[:tree].should.include "from-a.txt"
    mount("tb")[:tree].should.not.include "from-b.txt"
    server[:files].should.include "from-a.txt"
    server[:files].should.not.include "from-b.txt"

    settle

    mount("ta")[:tree].should.include "from-a.txt"
    mount("ta")[:tree].should.not.include "from-b.txt"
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
