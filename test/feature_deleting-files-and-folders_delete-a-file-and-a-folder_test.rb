require "helper"

# Generated from hack/feature-tests/delete.feature
# Origin: test/gui/features/delete-files-folders/delete.feature
# Feature: deleting files and folders
# Scenario: Delete a file and a folder

class FeatureDeletingFilesAndFoldersDeleteAFileAndAFolderTest < E2E::Case
  host "feature-deleting-files-and-folders-delete-a-file-and-a-folde", port: 18600

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "Given user \"Alice\" has uploaded file with content \"test file 1\" to \"textfile1.txt\" in the server" do
    server_write "textfile1.txt", "test file 1"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"test file 2\" to \"textfile2.txt\" in the server" do
    server_write "textfile2.txt", "test file 2"
    settle
  end

  step "And user \"Alice\" has created folder \"test-folder1\" in the server" do
    server_mkdir "test-folder1"
    settle
  end

  step "And user \"Alice\" has created folder \"test-folder2\" in the server" do
    server_mkdir "test-folder2"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When the user deletes the file \"textfile1.txt\"" do
    client_rm "ta", "textfile1.txt"
    settle
  end

  step "And the user deletes the folder \"test-folder1\"" do
    client_rm "ta", "test-folder1"
    settle
  end

  step "And the user waits for the files to sync" do
    settle
  end

  step "Then as \"Alice\" file \"textfile1.txt\" should not exist in the server" do
    server[:files].should.not.include "textfile1.txt"
  end

  step "And as \"Alice\" folder \"test-folder1\" should not exist in the server" do
    server[:dirs].should.not.include "test-folder1"
  end

  step "And as \"Alice\" file \"textfile2.txt\" should exist in the server" do
    server[:files].should.include "textfile2.txt"
  end

  step "And as \"Alice\" folder \"test-folder2\" should exist in the server" do
    server[:dirs].should.include "test-folder2"
  end

end
