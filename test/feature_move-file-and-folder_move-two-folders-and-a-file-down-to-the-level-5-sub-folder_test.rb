require "helper"

# Generated from hack/feature-tests/moveFilesFolders.feature
# Origin: test/gui/features/move-files-folders/moveFilesFolders.feature
# Feature: move file and folder
# Scenario: Move two folders and a file down to the level 5 sub-folder

class FeatureMoveFileAndFolderMoveTwoFoldersAndAFileDownToTheLevel5SubFolderTest < E2E::Case
  host "feature-move-file-and-folder-move-two-folders-and-a-file-dow", port: 18605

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

  step "And user \"Alice\" has created folder \"test-folder1\" in the server" do
    server_mkdir "test-folder1"
    settle
  end

  step "And user \"Alice\" has created folder \"test-folder2\" in the server" do
    server_mkdir "test-folder2"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"openCloud test\" to \"testFile.txt\" in the server" do
    server_write "testFile.txt", "openCloud test"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" moves folder \"test-folder1\" to \"folder1/folder2/folder3/folder4/folder5\" in the sync folder" do
    client_mv "ta", "test-folder1", "folder1/folder2/folder3/folder4/folder5/test-folder1"
    settle
  end

  step "And user \"Alice\" moves folder \"test-folder2\" to \"folder1/folder2/folder3/folder4/folder5\" in the sync folder" do
    client_mv "ta", "test-folder2", "folder1/folder2/folder3/folder4/folder5/test-folder2"
    settle
  end

  step "And user \"Alice\" moves file \"testFile.txt\" to \"folder1/folder2/folder3/folder4/folder5\" in the sync folder" do
    client_mv "ta", "testFile.txt", "folder1/folder2/folder3/folder4/folder5/testFile.txt"
    settle
  end

  step "And the user waits for the files to sync" do
    settle
  end

  step "Then as \"Alice\" the file \"folder1/folder2/folder3/folder4/folder5/testFile.txt\" should have the content \"openCloud test\"" do
    content("ta", "folder1/folder2/folder3/folder4/folder5/testFile.txt").should == "openCloud test"
    server[:files].should.include "folder1/folder2/folder3/folder4/folder5/testFile.txt"
  end

  step "And as \"Alice\" folder \"folder1/folder2/folder3/folder4/folder5/test-folder1\" should exist in the server" do
    server[:dirs].should.include "folder1/folder2/folder3/folder4/folder5/test-folder1"
  end

  step "And as \"Alice\" folder \"folder1/folder2/folder3/folder4/folder5/test-folder2\" should exist in the server" do
    server[:dirs].should.include "folder1/folder2/folder3/folder4/folder5/test-folder2"
  end

  step "And as \"Alice\" file \"testFile.txt\" should not exist in the server" do
    server[:files].should.not.include "testFile.txt"
  end

  step "And as \"Alice\" folder \"test-folder1\" should not exist in the server" do
    server[:dirs].should.not.include "test-folder1"
  end

  step "And as \"Alice\" folder \"test-folder2\" should not exist in the server" do
    server[:dirs].should.not.include "test-folder2"
  end

end
