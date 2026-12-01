require "helper"

class StandardClientOfflineReconnectTest < E2E::Case
  host "standard-client-offline-reconnect", port: 18507

  step "the server and both mounts come up synced" do
    reset
    server_up
    mount_up "ta"
    mount_up "tb"
    settle

    client_write "ta", "shared.txt", "v1\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    content("ta", "shared.txt").should == "v1\n"
    content("tb", "shared.txt").should == "v1\n"
    server[:files].should.include "shared.txt"
  end

  step "mount B goes offline" do
    mount_down "tb"
    settle
  end

  step "A and the server diverge while B is offline" do
    client_write "ta", "from-a.txt", "a\n"
    server_write "from-server.txt", "s\n"
    client_write "ta", "shared.txt", "v2-a\n"
    server_write "shared.txt", "v2-server\n"
    settle

    content("ta", "from-a.txt").should == "a\n"
    server[:files].should.include "from-server.txt"
  end

  step "mount B reconnects and converges" do
    mount_up "tb"
    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    mount("tb")[:tree].should.include "from-a.txt"
    mount("tb")[:tree].should.include "from-server.txt"
    content("tb", "from-a.txt").should == "a\n"
    content("tb", "from-server.txt").should == "s\n"

    mount("tb")[:tree].should.include "shared.txt"
    server[:files].should.include "shared.txt"

    settle

    mount("ta")[:mounted].should.be.true
    mount("tb")[:mounted].should.be.true
    server[:files].should.include "shared.txt"
  end
end
