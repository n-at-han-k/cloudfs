module E2E
  class Should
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

    LITERALS = { :true? => true, :false? => false }.freeze

    OPERATORS = [:<, :>, :<=, :>=, :===].freeze

    instance_methods.each { |name| undef_method(name) if name.match?(/\?|\A\W+\z/) }

    def initialize(object, context)
      @object = object
      @context = context
      @negated = false
    end

    def not(*args, &block)
      @negated = !@negated
      args.empty? ? self : be(*args, &block)
    end

    def be(*args, &block)
      return self if args.empty?

      block ||= args.shift
      satisfy(*args, &block)
    end
    alias a be
    alias an be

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

    def describe(name, args = [])
      call = args.empty? ? name.to_s : "#{name}(#{args.map(&:inspect).join(", ")})"
      "Expected #{@object.inspect}.#{call} to be #{@negated ? "falsey" : "truthy"}."
    end
  end

  class BacktraceFilter < Minitest::BacktraceFilter
    HARNESS = %r{\A#{Regexp.escape(File.expand_path(__dir__))}/}

    def filter(bt)
      lines = super
      scenario = lines.reject { |line| HARNESS.match?(line.to_s) }
      scenario.empty? ? lines : scenario
    end
  end

  def self.where(error)
    location = if error.respond_to?(:location)
                 error.location
               else
                 Minitest.filter_backtrace(error.backtrace).first.to_s
               end
    location.sub(/:in .*\z/, "").delete_prefix("#{Dir.pwd}/")
  end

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
Minitest.backtrace_filter = E2E::BacktraceFilter.new

class Object
  def should(*args, &block) = E2E::Should.new(self, E2E.current_test).be(*args, &block)
end
