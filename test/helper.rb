# frozen_string_literal: true

# The end-to-end suite: minitest drives the steps, specinfra runs the commands
# the facts are gathered with.
#
#   rake test:e2e                               # every scenario
#   rake test:e2e:standard-client-a-solo        # one of them
#   E2E_KEEP=1 rake test:e2e:standard-client-a-solo
#
# With E2E_KEEP set nothing is torn down: the daemons stay up, the server stays
# up, and /tmp/ovfs/snapshots/<scenario> holds one file per step — the whole state of both
# sides at that point — so a step that did not hold is read, not debugged.

$LOAD_PATH.unshift(__dir__)

require "fileutils"
require "json"
require "net/http"
require "openssl"
require "shellwords"
require "uri"
require "yaml"

# specinfra predates Ruby 4.0's chilled string literals and mutates a few of
# them per command, which is thousands of identical warnings over a run. The
# gem is not ours to fix and nothing else in the suite mutates a literal.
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
require "e2e/target"
require "e2e/facts"
require "e2e/reporter"
require "e2e/case"

Minitest.register_plugin E2E::Plugin

# `"a".should == "b"`, as a minitest plugin. See test/minitest/should_plugin.rb.
Minitest.load "should"
