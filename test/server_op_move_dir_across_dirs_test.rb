require "helper"

class ServerOpMoveDirAcrossDirsTest < E2E::Case
  host "server-op-move-dir-across-dirs", port: 18520

  step "the server and mount come up with synced directories" do
    reset
    server_up
    mount_up "ta"
    client_mkdir "ta", "srcdir"
    client_mkdir "ta", "srcdir/child"
    client_write "ta", "srcdir/child/file.txt", "moving\n"
    client_mkdir "ta", "dst"
    settle

    mount("ta")[:files].should.include "srcdir/child/file.txt"
    mount("ta")[:dirs].should.include "dst"
  end

  step "a directory moved across directories on the server is reflected on the client" do
    server_mv "srcdir", "dst/srcdir"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "srcdir"
    mount("ta")[:dirs].should.include "dst/srcdir"
    mount("ta")[:files].should.not.include "srcdir/child/file.txt"
    mount("ta")[:files].should.include "dst/srcdir/child/file.txt"
    content("ta", "dst/srcdir/child/file.txt").should == "moving\n"
    server[:dirs].should.include "dst/srcdir"
    server[:files].should.include "dst/srcdir/child/file.txt"
  end
end
