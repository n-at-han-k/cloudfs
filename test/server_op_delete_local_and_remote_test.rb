require "helper"

class ServerOpDeleteLocalAndRemoteTest < E2E::Case
  host "server-op-delete-local-and-remote", port: 18529

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "gone.txt", "bye\n"
    settle

    mount("ta")[:files].should.include "gone.txt"
  end

  step "a file deleted both locally and on the server stays gone cleanly" do
    client_rm "ta", "gone.txt"
    server_rm "gone.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "gone.txt"
    server[:files].should.not.include "gone.txt"
    mount("ta")[:journal].find { |row| row["path"] == "gone.txt" }.should.be.nil
  end
end
