require "helper"

# Generated from hack/feature-tests/moveFilesFolders.feature
# Origin: test/gui/features/move-files-folders/moveFilesFolders.feature
# Feature: move file and folder
# Scenario: Rename a file and a folder

class FeatureMoveFileAndFolderRenameAFileAndAFolderTest < E2E::Case
  host "feature-move-file-and-folder-rename-a-file-and-a-folder", port: 18606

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

  step "Given user \"Alice\" has uploaded file with content \"test file 1\" to \"textfile.txt\" in the server" do
    server_write "textfile.txt", "test file 1"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When the user renames a file \"textfile.txt\" to \"lorem.txt\"" do
    client_mv "ta", "textfile.txt", "lorem.txt"
    settle
  end

  step "And the user renames a folder \"folder1\" to \"FOLDER\"" do
    client_mv "ta", "folder1", "FOLDER"
    settle
  end

  step "And the user waits for the files to sync" do
    settle
  end

  step "Then as \"Alice\" the file \"lorem.txt\" should have the content \"test file 1\" in the server" do
    content("ta", "lorem.txt").should == "test file 1"
    server[:files].should.include "lorem.txt"
  end

  step "And as \"Alice\" folder \"FOLDER\" should exist in the server" do
    server[:dirs].should.include "FOLDER"
  end

  step "But as \"Alice\" file \"textfile.txt\" should not exist in the server" do
    server[:files].should.not.include "textfile.txt"
  end

  step "And as \"Alice\" folder \"folder1\" should not exist in the server" do
    server[:dirs].should.not.include "folder1"
  end

end
