require "helper"

class ServerOpMoveFileAcrossDirsTest < E2E::Case
  host "server-op-move-file-across-dirs", port: 18519

  step "the server and mount come up with a synced file and target dir" do
    reset
    server_up
    mount_up "ta"
    client_mkdir "ta", "srcdir"
    client_mkdir "ta", "dstdir"
    client_write "ta", "srcdir/file.txt", "moving\n"
    settle

    mount("ta")[:files].should.include "srcdir/file.txt"
    mount("ta")[:dirs].should.include "dstdir"
  end

  step "a file moved across directories on the server is reflected on the client" do
    server_mv "srcdir/file.txt", "dstdir/file.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "srcdir/file.txt"
    mount("ta")[:files].should.include "dstdir/file.txt"
    content("ta", "dstdir/file.txt").should == "moving\n"
    server[:files].should.not.include "srcdir/file.txt"
    server[:files].should.include "dstdir/file.txt"
  end
end
