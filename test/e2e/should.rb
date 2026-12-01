# frozen_string_literal: true

# `"a".should == "b"`.
#
# Scampi's (and Bacon's) method API, with minitest doing the asserting. Every
# `should` ends in a call on the running minitest test, so it counts towards
# the assertion total, fails as a Minitest::Assertion, and carries minitest's
# own message — including its diff:
#
#   "edited-on-a\n".should == "edited-on-server\n"
#
#     --- expected
#     +++ actual
#     @@ -1 +1 @@
#     -"edited-on-server\n"
#     +"edited-on-a\n"
#
# There is no gem for this. bacon has the syntax and is unmaintained, minitest
# 6 dropped the Object monkeypatch that made `x.must_equal y` work in favour of
# `_(x).must_equal y`, and rspec-expectations' `:should` syntax means bringing
# rspec along.
module E2E
  class Should
    # Where the wrapped object goes in minitest's call. Its argument order is
    # not uniform: assert_equal takes the expectation first, assert_includes
    # the collection first, assert_respond_to the object first.
    ASSERTIONS = {
      :== => [:assert_equal, :refute_equal, :expected_first],
      :=~ => [:assert_match, :refute_match, :expected_first],
      :equal? => [:assert_same, :refute_same, :expected_first],
      :kind_of? => [:assert_kind_of, :refute_kind_of, :expected_first],
      :instance_of? => [:assert_instance_of, :refute_instance_of, :expected_first],
      :include? => [:assert_includes, :refute_includes, :target_first],
      :respond_to? => [:assert_respond_to, :refute_respond_to, :target_first],
      :empty? => [:assert_empty, :refute_empty, :target_only],
      :nil? => [:assert_nil, :refute_nil, :target_only]
    }.freeze

    # `.should.be.true` and `.should.be.false` answer about the object itself,
    # so they are resolved here rather than sent to it.
    LITERALS = { :true? => true, :false? => false }.freeze

    # `5.should.be > 3` — minitest states these as assert_operator.
    OPERATORS = [:<, :>, :<=, :>=, :===].freeze

    # Operators and predicates have to miss for method_missing to see them.
    instance_methods.each { |name| undef_method(name) if name.match?(/\?|\A\W+\z/) }

    def initialize(object, context)
      @object = object
      @context = context
      @negated = false
    end

    # `.should.not == x`, and `.should.not.be.empty`.
    def not(*args, &block)
      @negated = !@negated
      args.empty? ? self : be(*args, &block)
    end

    # With no arguments, reads as English: `.should.be.empty`. With one, a
    # custom matcher: `.should.be(palindrome)`.
    def be(*args, &block)
      return self if args.empty?

      block ||= args.shift
      satisfy(*args, &block)
    end
    alias a be
    alias an be

    # The general case: the block has to hold for the wrapped object.
    def satisfy(message = nil, &block)
      result = yield(@object)
      @context.assert(@negated ^ !!result, message || describe(:satisfy))
      result
    end

    def equal(value) = self == value
    def match(value) = self =~ value
    def identical_to(value) = equal?(value)
    alias same_as identical_to

    def flunk(reason = "Flunked") = @context.flunk(reason)

    private

    def method_missing(name, *args, &block)
      # A bare word is a predicate: `.should.be.empty` means `empty?`.
      name = :"#{name}?" if name.match?(/\w\z/)

      if LITERALS.key?(name)
        @context.__send__(@negated ? :refute_same : :assert_same, LITERALS[name], @object)
      elsif (assertion = ASSERTIONS[name])
        delegate(assertion, args)
      elsif OPERATORS.include?(name)
        @context.__send__(@negated ? :refute_operator : :assert_operator,
                          @object, name, args.first)
      else
        satisfy(describe(name, args)) { |object| object.__send__(name, *args, &block) }
      end
    end

    def respond_to_missing?(_name, _include_private = false) = true

    def delegate(assertion, args)
      assert, refute, order = assertion
      target = case order
               when :expected_first then [args.first, @object]
               when :target_first then [@object, args.first]
               else [@object]
               end
      @context.__send__(@negated ? refute : assert, *target)
    end

    # In minitest's voice, since a reader sees this beside its own messages.
    def describe(name, args = [])
      call = args.empty? ? name.to_s : "#{name}(#{args.map(&:inspect).join(", ")})"
      "Expected #{@object.inspect}.#{call} to be #{@negated ? "falsey" : "truthy"}."
    end
  end

  # minitest 6 has no global "current test" — `_(x).must_equal` carries the
  # test along in the Expectation it returns. A bare `should` on Object has
  # nowhere to carry one, so the running test is recorded for its duration.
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

  def self.current_test
    Thread.current[:e2e_current_test] || raise("`should` called outside of a test")
  end
end

Minitest::Test.prepend(E2E::CurrentTest)

class Object
  def should(*args, &block) = E2E::Should.new(self, E2E.current_test).be(*args, &block)
end
