require "helper"

class ClientOpMoveDirTest < E2E::Case
  host "client-op-move-dir", port: 18546

  step "the server and both mounts come up with a synced directory tree" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    client_mkdir "ta", "docs"
    client_write "ta", "docs/readme.txt", "hello\n"
    settle

    mount("ta")[:dirs].should.include "docs"
    mount("ta")[:files].should.include "docs/readme.txt"
    mount("tb")[:dirs].should.include "docs"
    mount("tb")[:files].should.include "docs/readme.txt"
  end

  step "a directory moved on client A is moved on the server and client B" do
    client_mv "ta", "docs", "archive"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "docs"
    mount("ta")[:dirs].should.include "archive"
    mount("ta")[:files].should.not.include "docs/readme.txt"
    mount("ta")[:files].should.include "archive/readme.txt"
    content("ta", "archive/readme.txt").should == "hello\n"
    server[:dirs].should.not.include "docs"
    server[:dirs].should.include "archive"
    server[:files].should.include "archive/readme.txt"

    settle

    mount("tb")[:dirs].should.not.include "docs"
    mount("tb")[:dirs].should.include "archive"
    mount("tb")[:files].should.not.include "docs/readme.txt"
    mount("tb")[:files].should.include "archive/readme.txt"
    content("tb", "archive/readme.txt").should == "hello\n"
  end
end
