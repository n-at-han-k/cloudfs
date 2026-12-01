require "helper"

class ServerOpBatchCreateTest < E2E::Case
  host "server-op-batch-create", port: 18524

  step "the server and mount come up" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "many server-side creates in one poll cycle are all handled" do
    10.times do |i|
      server_write "file-#{i}.txt", "content-#{i}\n"
    end
    server_mkdir "bulk"
    5.times do |i|
      server_write "bulk/item-#{i}.txt", "bulk-#{i}\n"
    end
    settle

    mount("ta")[:mounted].should.be.true
    10.times do |i|
      name = "file-#{i}.txt"
      mount("ta")[:files].should.include name
      content("ta", name).should == "content-#{i}\n"
    end
    mount("ta")[:dirs].should.include "bulk"
    5.times do |i|
      name = "bulk/item-#{i}.txt"
      mount("ta")[:files].should.include name
      content("ta", name).should == "bulk-#{i}\n"
    end
  end
end
