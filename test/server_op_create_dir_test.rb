require "helper"

class ServerOpCreateDirTest < E2E::Case
  host "server-op-create-dir", port: 18513

  step "the server and mount come up" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "a directory and file created on the server appear on the client" do
    server_mkdir "docs"
    server_write "docs/readme.txt", "hello\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.include "docs"
    mount("ta")[:files].should.include "docs/readme.txt"
    content("ta", "docs/readme.txt").should == "hello\n"
    server[:dirs].should.include "docs"
    server[:files].should.include "docs/readme.txt"
  end
end
