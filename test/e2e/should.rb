# frozen_string_literal: true

module E2E
  # `"a".should == "b"`, on top of minitest.
  #
  # The chainable wrapper is scampi's, which is Bacon's: it undefines every
  # operator and predicate on itself so they fall through to `method_missing`,
  # appends a `?` to a bare word so `.should.be.empty` becomes `empty?`, and
  # threads negation through `.not`.
  #
  # What differs is where an assertion lands. Scampi raises its own error
  # against its own counter; this delegates to the running minitest test, so a
  # `should` counts towards the assertion total, fails as a
  # Minitest::Assertion, and — for the handful of comparisons minitest words
  # better than a bare truthy check — reports minitest's message, diff
  # included:
  #
  #   "edited-on-a\n".should == "edited-on-server\n"
  #
  #     --- expected
  #     +++ actual
  #     @@ -1 +1 @@
  #     -"edited-on-server\n"
  #     +"edited-on-a\n"
  #
  # Everything else falls back to calling the predicate and asserting on the
  # result, which is how one wrapper covers every predicate any object has.
  class Should
    # The minitest wordings worth having, with where the wrapped object goes:
    # minitest's argument order is not uniform. assert_equal takes the
    # expectation first, assert_includes the collection first, and
    # assert_respond_to the object first.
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

    # `5.should.be > 3` — minitest states these as `assert_operator`.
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

    # With no arguments a no-op for reading: `.should.be.empty`. With one, a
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

      if (assertion = ASSERTIONS[name])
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

    # In minitest's voice, since a reader sees this next to its own messages.
    def describe(name, args = [])
      call = args.empty? ? name.to_s : "#{name}(#{args.map(&:inspect).join(", ")})"
      "Expected #{@object.inspect}.#{call} to be #{@negated ? "falsey" : "truthy"}."
    end
  end
end

# The predicates the chain above reads as English, from scampi. Without them
# `.should.be.true` and `.should.raise` have nothing to call.
class Object
  def true? = false
  def false? = false

  def should(*args, &block)
    E2E::Should.new(self, E2E.current_test!).be(*args, &block)
  end
end

class TrueClass
  def true? = true
end

class FalseClass
  def false? = true
end

class Numeric
  def close?(to, delta) = (to.to_f - self).abs <= delta.to_f
end

class Proc
  def raise?(*exceptions)
    call
  rescue *(exceptions.empty? ? RuntimeError : exceptions) => e
    e
  else
    false
  end

  def throw?(symbol)
    catch(symbol) do
      call
      return false
    end
    true
  end

  def change?
    before = yield
    call
    before != yield
  end
end
