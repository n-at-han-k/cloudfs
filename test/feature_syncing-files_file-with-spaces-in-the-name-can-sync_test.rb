require "helper"

# Generated from hack/feature-tests/sync-edge-cases.feature
# Origin: test/gui/features/sync-edge-cases/syncResources.feature
# Feature: Syncing files
# Scenario: File with spaces in the name can sync

class FeatureSyncingFilesFileWithSpacesInTheNameCanSyncTest < E2E::Case
  host "feature-syncing-files-file-with-spaces-in-the-name-can-sync", port: 18622

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" creates a file \"file with space.txt\" with the following content inside the sync folder" do
    client_write "ta", "file with space.txt", "test contents"
    settle
  end

  step "And the user waits for file \"file with space.txt\" to be synced" do
    settle
  end

  step "Then as \"Alice\" file \"file with space.txt\" should exist in the server" do
    server[:files].should.include "file with space.txt"
  end

end
