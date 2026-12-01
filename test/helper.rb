# frozen_string_literal: true

# The end-to-end suite: minitest drives the steps, specinfra runs the commands
# the facts are gathered with.
#
#   rake test:e2e:all                                # every scenario, at once
#   rake test:e2e:status                             # what is still standing
#   rake test:e2e:standard-client-a-solo             # run it to the end
#   rake test:e2e:standard-client-a-solo[status]     # where this one is
#   rake test:e2e:standard-client-a-solo[next]       # one more step, stay up
#   rake test:e2e:standard-client-a-solo[stop]       # destroy it
#   rake test:e2e:standard-client-a-solo step=3      # run up to step 3
#
# A scenario that has not finished is left standing: the daemons keep running,
# the server stays up, and tmp/e2e/<scenario>/snapshots holds one file per step
# — the whole state of both sides at that point — so a step that did not hold
# is read, not debugged. Progress is in tmp/e2e/<scenario>.json.

$LOAD_PATH.unshift(__dir__)

require "fileutils"
require "json"
require "net/http"
require "openssl"
require "shellwords"
require "time"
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

require "e2e/mutex"
require "e2e/exec_result"
require "e2e/config"
require "e2e/run"
require "e2e/target"
require "e2e/facts"
require "e2e/reporter"
require "e2e/parallel_reporter"
require "e2e/case"
require "e2e/should"

Minitest.register_plugin E2E::Plugin
