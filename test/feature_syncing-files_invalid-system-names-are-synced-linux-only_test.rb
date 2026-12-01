require "helper"

# Generated from hack/feature-tests/sync-resources.feature
# Origin: test/gui/features/sync-resources/syncResources.feature
# Feature: Syncing files
# Scenario: Invalid system names are synced (Linux only)

class FeatureSyncingFilesInvalidSystemNamesAreSyncedLinuxOnlyTest < E2E::Case
  host "feature-syncing-files-invalid-system-names-are-synced-linux", port: 18642

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "Given user \"Alice\" has created folder \"CON\" in the server" do
    server_mkdir "CON"
    settle
  end

  step "And user \"Alice\" has created folder \"test%\" in the server" do
    server_mkdir "test%"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"server content\" to \"/PRN\" in the server" do
    server_write "PRN", "server content"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"server content\" to \"/foo%\" in the server" do
    server_write "foo%", "server content"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "Then the folder \"CON\" should exist on the file system" do
    mount("ta")[:dirs].should.include "CON"
  end

  step "And the folder \"test%\" should exist on the file system" do
    mount("ta")[:dirs].should.include "test%"
  end

  step "And the file \"PRN\" should exist on the file system" do
    mount("ta")[:files].should.include "PRN"
  end

  step "And the file \"foo%\" should exist on the file system" do
    mount("ta")[:files].should.include "foo%"
  end

  step "And as \"Alice\" folder \"CON\" should exist in the server" do
    server[:dirs].should.include "CON"
  end

  step "And as \"Alice\" folder \"test%\" should exist in the server" do
    server[:dirs].should.include "test%"
  end

  step "And as \"Alice\" file \"/PRN\" should exist in the server" do
    server[:files].should.include "PRN"
  end

  step "And as \"Alice\" file \"/foo%\" should exist in the server" do
    server[:files].should.include "foo%"
  end

end
