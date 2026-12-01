require "helper"

class ServerOpMetadataUpdateTest < E2E::Case
  host "server-op-metadata-update", port: 18526

  step "the server and mount come up with a synced file" do
    reset
    server_up
    mount_up "ta"
    client_write "ta", "meta.txt", "same-content\n"
    settle

    content("ta", "meta.txt").should == "same-content\n"
    row = journal_row("ta", "meta.txt")
    row["remote_etag"].to_s.should.not.be.empty
  end

  step "a server-side metadata update is handled without corrupting the file" do
    before = journal_row("ta", "meta.txt")

    # ocis blocks PROPPATCH on oc:favorite (managed via Graph API) but allows arbitrary metadata.
    server_proppatch "meta.txt", '<x:openvfs-test xmlns:x="http://example.com/ns">1</x:openvfs-test>'
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:files].should.include "meta.txt"
    content("ta", "meta.txt").should == "same-content\n"
    server[:files].should.include "meta.txt"

    after = journal_row("ta", "meta.txt")
    after["sync_error"].to_s.should.be.empty
    after["remote_etag"].to_s.should.not.be.empty
  end
end
