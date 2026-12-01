require "helper"

# Generated from hack/feature-tests/moveFilesFolders.feature
# Origin: test/gui/features/move-files-folders/moveFilesFolders.feature
# Feature: move file and folder
# Scenario: Move files from one folder to another

class FeatureMoveFileAndFolderMoveFilesFromOneFolderToAnotherTest < E2E::Case
  host "feature-move-file-and-folder-move-files-from-one-folder-to-a", port: 18607

  step "Given server and mount are ready" do
    reset
    server_up
  end

  step "And user \"Alice\" has created folder \"folder1\" in the server" do
    server_mkdir "folder1"
    settle
  end

  step "And user \"Alice\" has created folder \"folder1/folder2\" in the server" do
    server_mkdir "folder1/folder2"
    settle
  end

  step "And user \"Alice\" has created folder \"folder1/folder2/folder3\" in the server" do
    server_mkdir "folder1/folder2/folder3"
    settle
  end

  step "And user \"Alice\" has created folder \"folder1/folder2/folder3/folder4\" in the server" do
    server_mkdir "folder1/folder2/folder3/folder4"
    settle
  end

  step "And user \"Alice\" has created folder \"folder1/folder2/folder3/folder4/folder5\" in the server" do
    server_mkdir "folder1/folder2/folder3/folder4/folder5"
    settle
  end

  step "Given user \"Alice\" has uploaded file with content \"test file 1\" to \"folder1/file1.txt\" in the server" do
    server_write "folder1/file1.txt", "test file 1"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"test file 2\" to \"folder1/file2.txt\" in the server" do
    server_write "folder1/file2.txt", "test file 2"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" moves file \"folder1/file1.txt\" to \"folder1/folder2\" in the sync folder" do
    client_mv "ta", "folder1/file1.txt", "folder1/folder2/file1.txt"
    settle
  end

  step "And user \"Alice\" moves file \"folder1/file2.txt\" to \"folder1/folder2\" in the sync folder" do
    client_mv "ta", "folder1/file2.txt", "folder1/folder2/file2.txt"
    settle
  end

  step "And the user waits for the files to sync" do
    settle
  end

  step "Then as \"Alice\" the file \"folder1/folder2/file1.txt\" should have the content \"test file 1\" in the server" do
    content("ta", "folder1/folder2/file1.txt").should == "test file 1"
    server[:files].should.include "folder1/folder2/file1.txt"
  end

  step "And as \"Alice\" the file \"folder1/folder2/file2.txt\" should have the content \"test file 2\" in the server" do
    content("ta", "folder1/folder2/file2.txt").should == "test file 2"
    server[:files].should.include "folder1/folder2/file2.txt"
  end

  step "And as \"Alice\" file \"folder1/file1.txt\" should not exist in the server" do
    server[:files].should.not.include "folder1/file1.txt"
  end

  step "And as \"Alice\" file \"folder1/file2.txt\" should not exist in the server" do
    server[:files].should.not.include "folder1/file2.txt"
  end

end
