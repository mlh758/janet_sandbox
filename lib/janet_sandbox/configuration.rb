# frozen_string_literal: true

module JanetSandbox
  class Configuration
    # Fuel units for Wasmtime (higher = more computation allowed)
    # Only applies to user code execution, not setup/initialization
    attr_accessor :fuel_limit

    # Maximum WASM linear memory in bytes (default 4MB)
    attr_accessor :memory_limit

    # Maximum size of result JSON in bytes
    attr_accessor :max_result_size

    # Path to the janet.wasm binary
    attr_accessor :wasm_path

    # Additional Janet bindings to remove from the environment
    attr_accessor :blocked_symbols

    # DSLs enabled by default for all evaluations
    attr_accessor :default_dsls

    # Epoch interval in milliseconds for wall-clock timeouts (default 100ms)
    # Set to nil to disable epoch-based interruption
    attr_accessor :epoch_interval

    # Number of epoch intervals before timeout (default 10 = ~1 second with 100ms interval)
    # Only applies to user code execution, not setup/initialization
    attr_accessor :epoch_deadline

    def initialize
      @fuel_limit      = 100_000
      @memory_limit    = 4 * 1024 * 1024  # 4MB
      @max_result_size = 64 * 1024        # 64KB
      @epoch_interval  = 100              # 100ms
      @epoch_deadline  = 10               # 10 intervals = ~1 second
      @wasm_path       = File.expand_path("../../wasm/janet.wasm", __dir__)
      @blocked_symbols = %w[
        os/execute os/spawn os/exit os/shell
        file/open file/read file/write file/seek file/close file/temp
        net/connect net/listen net/accept net/server net/read net/write
        native require import
        eval compile load-image make-image
        debug/stack debug/break debug/step
      ]
      @dsl_modules  = {}
      @default_dsls = []
    end

    # Register a named DSL module with Janet source code.
    #
    # @param name [Symbol, String] Unique identifier for this DSL
    # @param janet_source [String] Janet source code defining functions/macros
    # @param description [String] Optional description for documentation
    # @return [self]
    #
    # @example
    #   config.register_dsl(:form_helpers, <<~'JANET')
    #     (defn get-field [name]
    #       (get-in ctx [:values (keyword name)]))
    #   JANET
    def register_dsl(name, janet_source, description: nil)
      @dsl_modules[name.to_sym] = {
        source: janet_source,
        description: description
      }
      self
    end

    # Unregister a DSL module.
    #
    # @param name [Symbol, String] The DSL to remove
    # @return [self]
    def unregister_dsl(name)
      @dsl_modules.delete(name.to_sym)
      @default_dsls.delete(name.to_sym)
      self
    end

    # Check if a DSL is registered.
    #
    # @param name [Symbol, String] The DSL name
    # @return [Boolean]
    def dsl_registered?(name)
      @dsl_modules.key?(name.to_sym)
    end

    # Get the Janet source for a registered DSL.
    #
    # @param name [Symbol, String] The DSL name
    # @return [String] Janet source code
    # @raise [DSLNotFoundError] if DSL is not registered
    def dsl_source(name)
      sym = name.to_sym
      raise DSLNotFoundError, name unless @dsl_modules.key?(sym)

      @dsl_modules[sym][:source]
    end

    # Get all registered DSL names.
    #
    # @return [Array<Symbol>]
    def dsl_names
      @dsl_modules.keys
    end

    # Get DSL info (source + description).
    #
    # @param name [Symbol, String] The DSL name
    # @return [Hash] with :source and :description keys
    def dsl_info(name)
      sym = name.to_sym
      raise DSLNotFoundError, name unless @dsl_modules.key?(sym)

      @dsl_modules[sym].dup
    end

    # Enable a DSL by default for all evaluations.
    #
    # @param name [Symbol, String] The DSL to enable
    # @return [self]
    def enable_dsl(name)
      sym = name.to_sym
      raise DSLNotFoundError, name unless @dsl_modules.key?(sym)

      @default_dsls << sym unless @default_dsls.include?(sym)
      self
    end

    # Disable a DSL from default evaluations.
    #
    # @param name [Symbol, String] The DSL to disable
    # @return [self]
    def disable_dsl(name)
      @default_dsls.delete(name.to_sym)
      self
    end

    # Get combined Janet source for multiple DSLs.
    #
    # @param names [Array<Symbol, String>] DSL names to combine
    # @return [String] Combined Janet source
    def combined_dsl_source(names)
      names.map { |n| dsl_source(n) }.join("\n\n")
    end

    def validate!
      unless File.exist?(@wasm_path)
        raise Error, "Janet WASM binary not found at #{@wasm_path}. " \
                     "Run `rake janet_sandbox:build_wasm` or set " \
                     "JanetSandbox.configuration.wasm_path"
      end
      raise Error, "fuel_limit must be positive" unless @fuel_limit.positive?
      raise Error, "memory_limit must be positive" unless @memory_limit.positive?
    end
  end
end
