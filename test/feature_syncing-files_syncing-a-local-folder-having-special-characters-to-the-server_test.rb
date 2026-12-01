require "helper"

# Generated from hack/feature-tests/sync-edge-cases.feature
# Origin: test/gui/features/sync-edge-cases/syncResources.feature
# Feature: Syncing files
# Scenario: Syncing a local folder having special characters to the server

class FeatureSyncingFilesSyncingALocalFolderHavingSpecialCharactersToTheServerTest < E2E::Case
  host "feature-syncing-files-syncing-a-local-folder-having-special", port: 18625

  step "Given user \"Alice\" has set up a client with default settings" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" creates a folder \"~`!@\#$^&()-_=+{[}];',)💥🫨❤️‍🔥\" inside the sync folder" do
    client_mkdir "ta", "~`!@\#$^&()-_=+{[}];',)💥🫨❤️‍🔥"
    settle
  end

  step "And the user waits for folder \"~`!@\#$^&()-_=+{[}];',)💥🫨❤️‍🔥\" to be synced" do
    settle
  end

  step "Then as \"Alice\" folder \"~`!@\#$^&()-_=+{[}];',)💥🫨❤️‍🔥\" should exist in the server" do
    server[:dirs].should.include "~`!@\#$^&()-_=+{[}];',)💥🫨❤️‍🔥"
  end

end
