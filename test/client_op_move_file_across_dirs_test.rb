require "helper"

class ClientOpMoveFileAcrossDirsTest < E2E::Case
  host "client-op-move-file-across-dirs", port: 18547

  step "the server and both mounts come up with a synced file and target dir" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    client_mkdir "ta", "srcdir"
    client_mkdir "ta", "dstdir"
    client_write "ta", "srcdir/file.txt", "moving\n"
    settle

    mount("ta")[:files].should.include "srcdir/file.txt"
    mount("ta")[:dirs].should.include "dstdir"
    mount("tb")[:files].should.include "srcdir/file.txt"
    mount("tb")[:dirs].should.include "dstdir"
  end

  step "a file moved across directories on client A is reflected on the server and client B" do
    before = journal_row("ta", "srcdir/file.txt")
    before["remote_fileid"].to_s.should.not.be.empty

    client_mv "ta", "srcdir/file.txt", "dstdir/file.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "srcdir/file.txt"
    mount("ta")[:files].should.include "dstdir/file.txt"
    content("ta", "dstdir/file.txt").should == "moving\n"
    server[:files].should.not.include "srcdir/file.txt"
    server[:files].should.include "dstdir/file.txt"
    server[:dirs].should.include "srcdir"
    server[:dirs].should.include "dstdir"
    mount("ta")[:files].none? { |f| f.include?("conflict") }.should.be.true

    row_a = journal_row("ta", "dstdir/file.txt")
    row_a["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_a["sync_error"].to_s.should.be.empty
    journal_row("ta", "srcdir/file.txt")["path"].should.be.nil

    settle

    mount("tb")[:files].should.not.include "srcdir/file.txt"
    mount("tb")[:files].should.include "dstdir/file.txt"
    content("tb", "dstdir/file.txt").should == "moving\n"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true
    row_b = journal_row("tb", "dstdir/file.txt")
    row_b["remote_fileid"].to_s.should == before["remote_fileid"].to_s
    row_b["sync_error"].to_s.should.be.empty
    journal_row("tb", "srcdir/file.txt")["path"].should.be.nil
  end
end
