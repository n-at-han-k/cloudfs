require "helper"

class ServerOpTypeChangeDirToFileTest < E2E::Case
  host "server-op-type-change-dir-to-file", port: 18518

  step "the server and mount come up with a synced directory" do
    reset
    server_up
    mount_up "ta"
    client_mkdir "ta", "node"
    client_write "ta", "node/child.txt", "inside-dir\n"
    settle

    mount("ta")[:dirs].should.include "node"
    mount("ta")[:files].should.include "node/child.txt"
  end

  step "the server replaces the directory with a file" do
    server_rm "node"
    server_write "node", "i-am-a-file\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "node"
    mount("ta")[:files].should.include "node"
    content("ta", "node").should == "i-am-a-file\n"
    server[:files].should.include "node"
  end
end
