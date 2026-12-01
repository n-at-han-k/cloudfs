require "helper"

class UploadRestartTest < E2E::Case
  host "upload-restart", port: 18651

  step "the server and mount come up with slow transfer speed" do
    reset
    server_up
    mount_up "ta", transfer_speed: "64KB/s"
    no_hydrate!
  end

  step "a large local file starts uploading" do
    @content = Random.new(2).bytes(3 * 1024 * 1024)
    client_write "ta", "big.bin", @content

    job = wait_upload("ta", "big.bin", state: "Running", timeout: 90)
    @upload_id = job["id"].to_i
    @upload_id.should.be > 0
  end

  step "the mount is stopped while the upload is in progress" do
    facts.refresh!
    job = uploads("ta").find { |u| u["rel"] == "big.bin" }
    job.should.not.be.nil
    job["bytes_sent"].to_i.should.be > 0

    mount_down "ta"
  end

  step "the mount restarts and the upload completes" do
    mount_up "ta", transfer_speed: "64KB/s"
    no_hydrate!

    wait_upload("ta", "big.bin", state: "Done", timeout: 180)
    settle
    facts.hydrate_content = false
    facts.refresh!
    server[:sizes]["big.bin"].should == @content.bytesize
  end
end
