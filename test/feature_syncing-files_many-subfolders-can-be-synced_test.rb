require "helper"

# Generated from hack/feature-tests/sync-resources.feature
# Origin: test/gui/features/sync-resources/syncResources.feature
# Feature: Syncing files
# Scenario: Many subfolders can be synced

class FeatureSyncingFilesManySubfoldersCanBeSyncedTest < E2E::Case
  host "feature-syncing-files-many-subfolders-can-be-synced", port: 18638

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "Given user \"Alice\" has created folder \"parent\" in the server" do
    server_mkdir "parent"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" creates a folder \"parent/subfolderEmpty1\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolderEmpty1"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolderEmpty2\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolderEmpty2"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolderEmpty3\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolderEmpty3"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolderEmpty4\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolderEmpty4"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolderEmpty5\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolderEmpty5"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolder1\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolder1"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolder2\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolder2"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolder3\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolder3"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolder4\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolder4"
    settle
  end

  step "And user \"Alice\" creates a folder \"parent/subfolder5\" inside the sync folder" do
    client_mkdir "ta", "parent/subfolder5"
    settle
  end

  step "And user \"Alice\" creates a file \"parent/subfolder1/test.txt\" with the following content inside the sync folder" do
    client_write "ta", "parent/subfolder1/test.txt", "test content"
    settle
  end

  step "And user \"Alice\" creates a file \"parent/subfolder2/test.txt\" with the following content inside the sync folder" do
    client_write "ta", "parent/subfolder2/test.txt", "test content"
    settle
  end

  step "And user \"Alice\" creates a file \"parent/subfolder3/test.txt\" with the following content inside the sync folder" do
    client_write "ta", "parent/subfolder3/test.txt", "test content"
    settle
  end

  step "And user \"Alice\" creates a file \"parent/subfolder4/test.txt\" with the following content inside the sync folder" do
    client_write "ta", "parent/subfolder4/test.txt", "test content"
    settle
  end

  step "And user \"Alice\" creates a file \"parent/subfolder5/test.txt\" with the following content inside the sync folder" do
    client_write "ta", "parent/subfolder5/test.txt", "test content"
    settle
  end

  step "And the user waits for file \"parent/subfolder5/test.txt\" to be synced" do
    settle
  end

  step "Then as \"Alice\" folder \"parent/subfolderEmpty1\" should exist in the server" do
    server[:dirs].should.include "parent/subfolderEmpty1"
  end

  step "And as \"Alice\" folder \"parent/subfolderEmpty2\" should exist in the server" do
    server[:dirs].should.include "parent/subfolderEmpty2"
  end

  step "And as \"Alice\" folder \"parent/subfolderEmpty3\" should exist in the server" do
    server[:dirs].should.include "parent/subfolderEmpty3"
  end

  step "And as \"Alice\" folder \"parent/subfolderEmpty4\" should exist in the server" do
    server[:dirs].should.include "parent/subfolderEmpty4"
  end

  step "And as \"Alice\" folder \"parent/subfolderEmpty5\" should exist in the server" do
    server[:dirs].should.include "parent/subfolderEmpty5"
  end

  step "And as \"Alice\" folder \"parent/subfolder1\" should exist in the server" do
    server[:dirs].should.include "parent/subfolder1"
  end

  step "And as \"Alice\" folder \"parent/subfolder2\" should exist in the server" do
    server[:dirs].should.include "parent/subfolder2"
  end

  step "And as \"Alice\" folder \"parent/subfolder3\" should exist in the server" do
    server[:dirs].should.include "parent/subfolder3"
  end

  step "And as \"Alice\" folder \"parent/subfolder4\" should exist in the server" do
    server[:dirs].should.include "parent/subfolder4"
  end

  step "And as \"Alice\" folder \"parent/subfolder5\" should exist in the server" do
    server[:dirs].should.include "parent/subfolder5"
  end

end
