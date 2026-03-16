# frozen_string_literal: true

module JanetSandbox
  # The Engine manages the Wasmtime engine and compiled module.
  # It is expensive to create and should be shared (it is thread-safe).
  # Typically you'll have one Engine per application.
  class Engine
    attr_reader :config

    def initialize(config = nil)
      @config = config || JanetSandbox.configuration
      @config.validate!
      @mu = Mutex.new

      # The Wasmtime engine is thread-safe and should be reused
      # Enable fuel consumption for execution limits
      @wasm_engine = Wasmtime::Engine.new(consume_fuel: true)

      # Compile the module once (expensive operation)
      wasm_bytes = File.binread(@config.wasm_path)
      @wasm_module = Wasmtime::Module.new(@wasm_engine, wasm_bytes)
    end

    # Create a new Sandbox instance for evaluation.
    # Each sandbox gets its own Wasmtime store (isolated memory + fuel).
    #
    # @param overrides [Hash] Override fuel:, memory:, dsls: for this sandbox
    # @return [Sandbox]
    def sandbox(**overrides)
      Sandbox.new(engine: self, **overrides)
    end

    # Convenience: evaluate a script directly.
    #
    # @param source [String] Janet source code
    # @param context [Hash] Context passed to the script as `ctx`
    # @param dsls [Array<Symbol>, nil] DSLs to inject (nil uses defaults)
    # @param overrides [Hash] Additional sandbox options
    # @return [Result]
    def evaluate(source:, context: {}, dsls: nil, **overrides)
      sandbox(dsls: dsls, **overrides).evaluate(source: source, context: context)
    end

    # Access internals for Sandbox to use
    # @api private
    attr_reader :wasm_engine, :wasm_module
  end
end
