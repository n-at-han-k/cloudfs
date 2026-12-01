require "helper"

# Generated from hack/feature-tests/sync-resources.feature
# Origin: test/gui/features/sync-resources/syncResources.feature
# Feature: Syncing files
# Scenario: Sync invalid system names (Windows only)

class FeatureSyncingFilesSyncInvalidSystemNamesWindowsOnlyTest < E2E::Case
  host "feature-syncing-files-sync-invalid-system-names-windows-only", port: 18643

  step "Given user \"Alice\" has created folder \"CON\" in the server" do
    server_mkdir "CON"
    settle
  end

  step "And user \"Alice\" has created folder \"test%\" in the server" do
    server_mkdir "test%"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"server content\" to \"/PRN\" in the server" do
    server_write "/PRN", "server content"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"server content\" to \"/foo%\" in the server" do
    server_write "/foo%", "server content"
    settle
  end

  step "And user \"Alice\" has set up a client with default settings" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "Then the folder \"test%\" should exist on the file system" do
    mount("ta")[:dirs].should.include "test%"
  end

  step "And the file \"foo%\" should exist on the file system" do
    mount("ta")[:files].should.include "foo%"
  end

  step "But the folder \"CON\" should not exist on the file system" do
    mount("ta")[:dirs].should.not.include "CON"
  end

  step "And the file \"PRN\" should not exist on the file system" do
    mount("ta")[:files].should.not.include "PRN"
  end

end
