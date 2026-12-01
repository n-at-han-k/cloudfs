# frozen_string_literal: true

require "e2e/should"

# A minitest plugin, loaded minitest's own way: `Minitest.load "should"`
# requires this file and adds "should" to Minitest.extensions, so
# plugin_should_init runs with the run's options like any other plugin.
module Minitest
  # Where `should` finds the test to assert against.
  #
  # minitest 6 has no global "current test" on purpose — `_(x).must_equal`
  # carries the test along in the Expectation it returns, and the Object
  # monkeypatch that let `x.must_equal y` work is gone. A bare `should` on
  # Object has nowhere to carry anything, so the running test is recorded for
  # the duration of each one.
  #
  # before_setup/after_teardown rather than setup/teardown: they are minitest's
  # hooks for exactly this, they bracket the user's own setup and teardown, and
  # prepending keeps them ahead of whatever a test defines.
  module CurrentTest
    def before_setup
      super
      Thread.current[:e2e_current_test] = self
    end

    def after_teardown
      Thread.current[:e2e_current_test] = nil
      super
    end
  end

  def self.plugin_should_init(_options)
    Minitest::Test.prepend(CurrentTest)
  end
end

module E2E
  def self.current_test = Thread.current[:e2e_current_test]

  def self.current_test!
    current_test || raise("`should` called outside of a test")
  end
end
