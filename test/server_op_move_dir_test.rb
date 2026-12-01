require "helper"

class ServerOpMoveDirTest < E2E::Case
  host "server-op-move-dir", port: 18516

  step "the server and mount come up with a synced directory tree" do
    reset
    server_up
    mount_up "ta"
    client_mkdir "ta", "docs"
    client_write "ta", "docs/readme.txt", "hello\n"
    settle

    mount("ta")[:dirs].should.include "docs"
    mount("ta")[:files].should.include "docs/readme.txt"
  end

  step "a directory moved on the server is moved on the client" do
    server_mv "docs", "archive"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "docs"
    mount("ta")[:dirs].should.include "archive"
    mount("ta")[:files].should.not.include "docs/readme.txt"
    mount("ta")[:files].should.include "archive/readme.txt"
    content("ta", "archive/readme.txt").should == "hello\n"
    server[:dirs].should.not.include "docs"
    server[:dirs].should.include "archive"
    server[:files].should.include "archive/readme.txt"
  end
end
