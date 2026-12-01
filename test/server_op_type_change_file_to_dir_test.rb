require "helper"

class ServerOpTypeChangeFileToDirTest < E2E::Case
  host "server-op-type-change-file-to-dir", port: 18517

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "node", "i-am-a-file\n"
    settle

    mount("ta")[:files].should.include "node"
    content("ta", "node").should == "i-am-a-file\n"
  end

  step "the server replaces the file with a directory" do
    server_rm "node"
    server_mkdir "node"
    server_write "node/child.txt", "inside-dir\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "node"
    mount("ta")[:dirs].should.include "node"
    mount("ta")[:files].should.include "node/child.txt"
    content("ta", "node/child.txt").should == "inside-dir\n"
    server[:dirs].should.include "node"
  end
end
