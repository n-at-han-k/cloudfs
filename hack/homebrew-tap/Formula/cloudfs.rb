class Cloudfs < Formula
  desc "Virtual filesystem for cloud storage"
  homepage "https://github.com/n-at-han-k/cloudfs"
  version "1.1.3"
  license "GPL-3.0-or-later"
  depends_on :linux

  on_linux do
    if Hardware::CPU.arm?
      url "https://github.com/n-at-han-k/cloudfs/releases/download/v#{version}/cloudfs_linux_arm64"
      sha256 "16ae2d336618e13666979187d0508956d576acf19d1bb73d7bd55d637187dd86"
    else
      url "https://github.com/n-at-han-k/cloudfs/releases/download/v#{version}/cloudfs_linux_amd64"
      sha256 "cdbc7d9c90122899af0e344eeb607d09746bf8dab7985712a7d555f8a00988b8"
    end
  end

  def install
    binary = stable.url.split("/").last
    bin.install binary => "cloudfs"
  end

  test do
    assert_match "cloudfs", shell_output("#{bin}/cloudfs --version")
  end
end
