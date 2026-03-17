# frozen_string_literal: true

require "json"
require "wasmtime"

require_relative "janet_sandbox/version"
require_relative "janet_sandbox/errors"
require_relative "janet_sandbox/configuration"
require_relative "janet_sandbox/result"
require_relative "janet_sandbox/engine"
require_relative "janet_sandbox/sandbox"
require_relative "janet_sandbox/builtin_dsls"

module JanetSandbox
  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    # Configure the gem:
    #
    #   JanetSandbox.configure do |config|
    #     config.fuel_limit = 200_000
    #
    #     # Register custom DSLs
    #     config.register_dsl(:form_helpers, <<~'JANET')
    #       (defn get-field [name] (get-in ctx [:values (keyword name)]))
    #     JANET
    #
    #     # Enable DSLs by default
    #     config.enable_dsl(:form_helpers)
    #   end
    #
    # @yield [Configuration]
    # @return [Configuration]
    def configure
      yield(configuration) if block_given?
      configuration
    end

    # Reset configuration to defaults (useful for testing).
    #
    # @return [Configuration]
    def reset_configuration!
      @configuration = Configuration.new
      @engine = nil
      @configuration
    end

    # Global engine instance (lazy, thread-safe).
    #
    # @return [Engine]
    def engine
      @engine || @mu.synchronize { @engine ||= Engine.new }
    end

    # Quick evaluation using the global engine.
    #
    # @param source [String] Janet source code
    # @param context [Hash] Context passed to the script as `ctx`
    # @param dsls [Array<Symbol>, nil] DSLs to inject (nil uses defaults)
    # @param opts [Hash] Additional options passed to sandbox
    # @return [Result]
    #
    # @example
    #   result = JanetSandbox.evaluate(
    #     source: '(+ 1 2)',
    #     context: { values: { x: 10 } }
    #   )
    #   result.raw  #=> 3
    #
    # @example With DSLs
    #   result = JanetSandbox.evaluate(
    #     source: '(get-field "name")',
    #     context: { values: { name: "Alice" } },
    #     dsls: [:form_helpers]
    #   )
    def evaluate(source:, context: {}, dsls: nil, **opts)
      engine.evaluate(source: source, context: context, dsls: dsls, **opts)
    end

    # Register a DSL module (convenience method).
    #
    # @param name [Symbol, String] DSL name
    # @param janet_source [String] Janet source code
    # @param description [String] Optional description
    # @return [Configuration]
    def register_dsl(name, janet_source, description: nil)
      configuration.register_dsl(name, janet_source, description: description)
    end

    # Check if a DSL is registered.
    #
    # @param name [Symbol, String] DSL name
    # @return [Boolean]
    def dsl_registered?(name)
      configuration.dsl_registered?(name)
    end

    # List all registered DSL names.
    #
    # @return [Array<Symbol>]
    def dsl_names
      configuration.dsl_names
    end
  end

  @mu = Mutex.new
end

# Load Rails integration if Rails is present
if defined?(Rails::Railtie)
  require_relative "janet_sandbox/rails/railtie"
end
