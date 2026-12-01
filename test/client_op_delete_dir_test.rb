require "helper"

class ClientOpDeleteDirTest < E2E::Case
  host "client-op-delete-dir", port: 18544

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
    server[:dirs].should.include "docs"
    server[:files].should.include "docs/readme.txt"
  end

  step "a directory deleted on client A is removed on the server and client B" do
    client_rm "ta", "docs"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "docs"
    mount("ta")[:files].should.not.include "docs/readme.txt"
    server[:dirs].should.not.include "docs"
    server[:files].should.not.include "docs/readme.txt"

    settle

    mount("tb")[:dirs].should.not.include "docs"
    mount("tb")[:files].should.not.include "docs/readme.txt"
  end
end
