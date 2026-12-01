# frozen_string_literal: true

require "helper"

# The suite's own test of the `should` plugin: the whole surface scampi
# documents, and the three things that make it a minitest plugin rather than a
# reimplementation — a failure is a Minitest::Assertion, it carries minitest's
# message, and it counts towards the assertion total.
class ShouldTest < Minitest::Test
  def test_equality_and_matching
    "hello world".should == "hello world"
    "hello world".should.equal "hello world"
    "hello world".should =~ /hello/
    "hello world".should.match(/hello/)
  end

  def test_negation
    "hello world".should.not == "goodbye"
    "hello world".should.not.match(/goodbye/)
    [1].should.not.be.empty
  end

  def test_predicates
    [].should.be.empty
    nil.should.be.nil
    true.should.be.true
    false.should.be.false
    1.should.be.odd
  end

  def test_type_checks
    "hello".should.be.kind_of String
    "hello".should.be.instance_of String
    "hello".should.respond_to :upcase
  end

  def test_identity
    string = "hello"
    string.should.be.identical_to string
    string.should.be.same_as string
  end

  def test_comparisons
    5.should.be > 3
    5.should.be >= 5
    3.should.be < 5
    5.should.be <= 5
  end

  def test_collections
    [1, 2, 3].should.include 2
    { "a" => 1 }.should.include "a"
  end

  def test_numeric_closeness
    3.14.should.be.close 3.1, 0.05
  end

  def test_custom_matchers
    palindrome = ->(object) { object == object.reverse }
    "racecar".should.be.a palindrome
  end

  def test_satisfy
    10.should.satisfy { |n| n.even? }
  end

  def test_raises_and_throws
    -> { raise "boom" }.should.raise
    -> { raise "boom" }.should.raise(RuntimeError)
    -> { 1 + 1 }.should.not.raise
    -> { throw :halt }.should.throw(:halt)
  end

  def test_detects_change
    counter = 0
    -> { counter += 1 }.should.change { counter }
  end

  # The point of binding to minitest rather than keeping scampi's own counter.
  def test_a_failure_is_a_minitest_assertion_with_minitest_wording
    error = assert_raises(Minitest::Assertion) do
      "edited-on-a\n".should == "edited-on-server\n"
    end
    assert_includes error.message, "--- expected"
    assert_includes error.message, "+++ actual"

    error = assert_raises(Minitest::Assertion) { [1].should.be.empty }
    assert_equal "Expected [1] to be empty.", error.message

    error = assert_raises(Minitest::Assertion) { 1.should.be.even }
    assert_equal "Expected 1.even? to be truthy.", error.message

    error = assert_raises(Minitest::Assertion) { 2.should.not.be.even }
    assert_equal "Expected 2.even? to be falsey.", error.message
  end

  def test_should_counts_towards_the_assertion_total
    before = assertions
    "a".should == "a"
    "b".should == "b"
    assert_equal before + 2, assertions
  end

  # There is no global current test in minitest 6, so `should` has to be told
  # which test it belongs to, and says so when it cannot find one.
  def test_should_outside_a_test_says_so
    thread = Thread.new do
      Thread.current.report_on_exception = false
      "a".should == "a"
    end
    error = assert_raises(RuntimeError) { thread.join }
    assert_includes error.message, "outside of a test"
  end
end
