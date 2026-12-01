require "helper"

class ServerOpDeleteFileTest < E2E::Case
  host "server-op-delete-file", port: 18512

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "gone.txt", "bye\n"
    settle

    mount("ta")[:files].should.include "gone.txt"
    server[:files].should.include "gone.txt"
  end

  step "a file deleted on the server is removed on the client" do
    server_rm "gone.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "gone.txt"
    server[:files].should.not.include "gone.txt"
  end
end
