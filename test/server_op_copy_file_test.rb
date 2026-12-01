require "helper"

class ServerOpCopyFileTest < E2E::Case
  host "server-op-copy-file", port: 18525

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "original.txt", "copy-me\n"
    settle

    content("ta", "original.txt").should == "copy-me\n"
  end

  step "a file copied on the server appears on the client as a new file" do
    server_copy "original.txt", "copy.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "original.txt"
    mount("ta")[:files].should.include "copy.txt"
    content("ta", "original.txt").should == "copy-me\n"
    content("ta", "copy.txt").should == "copy-me\n"
    server[:files].should.include "copy.txt"
  end
end
