require "helper"

class UploadPauseTest < E2E::Case
  host "upload-pause", port: 18650

  step "the server and mount come up with slow transfer speed" do
    reset
    server_up
    mount_up "ta", transfer_speed: "64KB/s"
    no_hydrate!
  end

  step "a large local file starts uploading" do
    @content = Random.new(1).bytes(3 * 1024 * 1024)
    client_write "ta", "big.bin", @content

    job = wait_upload("ta", "big.bin", state: "Running", timeout: 90)
    @upload_id = job["id"].to_i
    @upload_id.should.be > 0
    job["bytes_sent"].to_i.should.be >= 0
  end

  step "the upload can be paused and stays paused" do
    upload_pause "ta", @upload_id
    paused = wait_upload("ta", "big.bin", state: "Paused", timeout: 30)
    paused["bytes_sent"].to_i.should.be > 0

    @paused_bytes = paused["bytes_sent"].to_i
    sleep 2
    facts.refresh!
    after = uploads("ta").find { |u| u["rel"] == "big.bin" }
    after["state"].should == "Paused"
    after["bytes_sent"].to_i.should == @paused_bytes
  end

  step "the upload resumes and reaches the server" do
    upload_resume "ta", @upload_id
    wait_upload("ta", "big.bin", state: "Done", timeout: 120)

    settle
    facts.hydrate_content = false
    facts.refresh!
    server[:sizes]["big.bin"].should == @content.bytesize
  end
end
