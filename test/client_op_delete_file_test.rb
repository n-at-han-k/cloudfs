require "helper"

class ClientOpDeleteFileTest < E2E::Case
  host "client-op-delete-file", port: 18542

  step "the server and both mounts come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    client_write "ta", "gone.txt", "bye\n"
    settle

    mount("ta")[:files].should.include "gone.txt"
    mount("tb")[:files].should.include "gone.txt"
    server[:files].should.include "gone.txt"
  end

  step "a file deleted on client A is removed on the server and client B" do
    client_rm "ta", "gone.txt"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("ta")[:files].should.not.include "gone.txt"
    server[:files].should.not.include "gone.txt"
    mount("ta")[:files].none? { |f| f.include?("conflict") }.should.be.true

    settle

    mount("tb")[:files].should.not.include "gone.txt"
    mount("tb")[:files].none? { |f| f.include?("conflict") }.should.be.true
    journal_row("ta", "gone.txt")["path"].should.be.nil
    journal_row("tb", "gone.txt")["path"].should.be.nil
  end
end
