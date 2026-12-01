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
    client_write "ta", "note.txt", "v2-from-a\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    content("ta", "note.txt").should == "v2-from-a\n"
    server[:files].should.include "note.txt"
    server[:sizes]["note.txt"].should == "v2-from-a\n".bytesize

    settle

    content("tb", "note.txt").should == "v2-from-a\n"
  end
end
