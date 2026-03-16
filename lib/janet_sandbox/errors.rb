# frozen_string_literal: true

module JanetSandbox
  class Error < StandardError; end

  # Raised when a script exceeds its fuel/time budget
  class TimeoutError < Error
    def initialize(msg = "Script exceeded execution time limit")
      super
    end
  end

  # Raised when a script exceeds memory limits
  class MemoryError < Error
    def initialize(msg = "Script exceeded memory limit")
      super
    end
  end

  # Raised when Janet source fails to compile or evaluate
  class EvaluationError < Error
    attr_reader :janet_error

    def initialize(janet_error:, msg: nil)
      @janet_error = janet_error
      super(msg || "Janet evaluation error: #{janet_error}")
    end
  end

  # Raised when the result doesn't conform to expected shape
  class ResultError < Error; end

  # Raised when sandbox detects a disallowed operation
  class SecurityError < Error; end

  # Raised when a DSL is not found
  class DSLNotFoundError < Error
    def initialize(name)
      super("DSL '#{name}' is not registered. Available DSLs: use JanetSandbox.configuration.dsl_names")
    end
  end
end
