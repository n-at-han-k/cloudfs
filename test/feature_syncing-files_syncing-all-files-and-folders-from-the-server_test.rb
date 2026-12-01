require "helper"

# Generated from hack/feature-tests/sync-resources.feature
# Origin: test/gui/features/sync-resources/syncResources.feature
# Feature: Syncing files
# Scenario: Syncing all files and folders from the server

class FeatureSyncingFilesSyncingAllFilesAndFoldersFromTheServerTest < E2E::Case
  host "feature-syncing-files-syncing-all-files-and-folders-from-the", port: 18634

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "Given user \"Alice\" has created folder \"simple-folder\" in the server" do
    server_mkdir "simple-folder"
    settle
  end

  step "And user \"Alice\" has created folder \"large-folder\" in the server" do
    server_mkdir "large-folder"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"test content\" to \"uploaded-lorem.txt\" in the server" do
    server_write "uploaded-lorem.txt", "test content"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "Then the file \"uploaded-lorem.txt\" should exist on the file system" do
    mount("ta")[:files].should.include "uploaded-lorem.txt"
  end

  step "And the file \"uploaded-lorem.txt\" should exist on the file system with the following content" do
    content("ta", "uploaded-lorem.txt").should == "test content"
  end

  step "And the folder \"simple-folder\" should exist on the file system" do
    mount("ta")[:dirs].should.include "simple-folder"
  end

  step "And the folder \"large-folder\" should exist on the file system" do
    mount("ta")[:dirs].should.include "large-folder"
  end

end
