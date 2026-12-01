require "helper"

class ServerOpNestedTreeTest < E2E::Case
  host "server-op-nested-tree", port: 18523

  step "the server and mount come up" do
    reset
    server_up
    mount_up "ta"
    settle
  end

  step "a nested directory tree created on the server appears on the client" do
    server_mkdir "a"
    server_mkdir "a/b"
    server_mkdir "a/b/c"
    server_write "a/b/c/deep.txt", "deep\n"
    server_write "a/top.txt", "top\n"
    settle

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.include "a"
    mount("ta")[:dirs].should.include "a/b"
    mount("ta")[:dirs].should.include "a/b/c"
    content("ta", "a/b/c/deep.txt").should == "deep\n"
    content("ta", "a/top.txt").should == "top\n"
  end

  step "deleting the top-level directory on the server removes the whole tree on the client" do
    server_rm "a"
    settle

    # ocis may leave an empty collection shell after a recursive DELETE; remove it if so.
    if server[:dirs].include?("a")
      server_rm "a"
      settle
    end

    mount("ta")[:mounted].should.be.true
    mount("ta")[:dirs].should.not.include "a"
    mount("ta")[:dirs].should.not.include "a/b"
    mount("ta")[:dirs].should.not.include "a/b/c"
    mount("ta")[:files].should.not.include "a/b/c/deep.txt"
    mount("ta")[:files].should.not.include "a/top.txt"
    server[:files].grep_v(/^\.Trash\//).should.be.empty
  end
end
