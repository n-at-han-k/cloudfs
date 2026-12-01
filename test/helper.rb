$LOAD_PATH.unshift(__dir__)

require "fileutils"
require "json"
require "net/http"
require "openssl"
require "shellwords"
require "time"
require "uri"
require "yaml"

module Warning
  def self.warn(message, category: nil)
    return if message.include?("literal string will be frozen")

    super
  end
end

require "minitest/autorun"
require "specinfra"

module E2E; end

require "e2e/exec_result"
require "e2e/config"
require "e2e/cleanup"
require "e2e/run"
require "e2e/target"
require "e2e/facts"
require "e2e/reporter"
require "e2e/case"
require "e2e/should"

Minitest.register_plugin E2E::Plugin
