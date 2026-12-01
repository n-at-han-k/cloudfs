require "helper"

class ServerOpDeleteDirTest < E2E::Case
  host "server-op-delete-dir", port: 18514

  step "the server and mount come up with a synced directory tree" do
    reset
    server_up
    mount_up "ta"
    client_mkdir "ta", "docs"
    client_write "ta", "docs/readme.txt", "hello\n"
    settle

    mount("ta")[:dirs].should.include "docs"
    mount("ta")[:files].should.include "docs/readme.txt"
    server[:dirs].should.include "docs"
    server[:files].should.include "docs/readme.txt"
  end

  step "a directory deleted on the server is removed on the client" do
    server_rm "docs"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "docs"
    mount("ta")[:files].should.not.include "docs/readme.txt"
    server[:dirs].should.not.include "docs"
    server[:files].should.not.include "docs/readme.txt"
  end
end
