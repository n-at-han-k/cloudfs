require "helper"

class ServerOpDeleteDirWithIgnoredChildTest < E2E::Case
  host "server-op-delete-dir-with-ignored-child", port: 18533

  step "the server and mount come up with a dir containing an ignored remote child" do
    reset
    server_up
    mount_up "ta"
    server_mkdir "dir"
    server_write "dir/keep.txt", "keep\n"
    server_write "dir/ignored_conflict-2026-01-01.txt", "ignored\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.include "dir"
    mount("ta")[:files].should.include "dir/keep.txt"
  end

  step "deleting the local dir does not delete remote dir with ignored children" do
    client_rm "ta", "dir"
    settle

    mount("ta")[:mounted].should.be.true
    server[:dirs].should.include "dir"
    server[:files].should.include "dir/ignored_conflict-2026-01-01.txt"
  end
end
