require "helper"

# Generated from hack/feature-tests/moveFilesFolders.feature
# Origin: test/gui/features/move-files-folders/moveFilesFolders.feature
# Feature: move file and folder
# Scenario: Move folder and file from level 5 sub-folder to sync root

class FeatureMoveFileAndFolderMoveFolderAndFileFromLevel5SubFolderToSyncRootTest < E2E::Case
  host "feature-move-file-and-folder-move-folder-and-file-from-level", port: 18604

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

  step "Given user \"Alice\" has created folder \"folder1/folder2/folder3/folder4/folder5/test-folder\" in the server" do
    server_mkdir "folder1/folder2/folder3/folder4/folder5/test-folder"
    settle
  end

  step "And user \"Alice\" has uploaded file with content \"openCloud\" to \"folder1/folder2/folder3/folder4/folder5/lorem.txt\" in th" do
    server_write "folder1/folder2/folder3/folder4/folder5/lorem.txt", "openCloud"
    settle
  end

  step "And mount is up" do
    mount_up "ta"
    settle
  end

  step "When user \"Alice\" moves file \"folder1/folder2/folder3/folder4/folder5/lorem.txt\" to \"/\" in the sync folder" do
    client_mv "ta", "folder1/folder2/folder3/folder4/folder5/lorem.txt", "lorem.txt"
    settle
  end

  step "And user \"Alice\" moves folder \"folder1/folder2/folder3/folder4/folder5/test-folder\" to \"/\" in the sync folder" do
    client_mv "ta", "folder1/folder2/folder3/folder4/folder5/test-folder", "test-folder"
    settle
  end

  step "And the user waits for the files to sync" do
    settle
  end

  step "Then as \"Alice\" the file \"lorem.txt\" should have the content \"openCloud\" in the server" do
    content("ta", "lorem.txt").should == "openCloud"
    server[:files].should.include "lorem.txt"
  end

  step "And as \"Alice\" folder \"test-folder\" should exist in the server" do
    server[:dirs].should.include "test-folder"
  end

  step "And as \"Alice\" file \"folder1/folder2/folder3/folder4/folder5/lorem.txt\" should not exist in the server" do
    server[:files].should.not.include "folder1/folder2/folder3/folder4/folder5/lorem.txt"
  end

  step "And as \"Alice\" folder \"folder1/folder2/folder3/folder4/folder5/test-folder\" should not exist in the server" do
    server[:dirs].should.not.include "folder1/folder2/folder3/folder4/folder5/test-folder"
  end

end
