# frozen_string_literal: true

module JanetSandbox
  class Sandbox
    # @param engine [Engine] The parent engine
    # @param fuel [Integer, nil] Override fuel limit
    # @param memory [Integer, nil] Override memory limit (not currently used)
    # @param dsls [Array<Symbol>, nil] DSLs to inject (nil uses config defaults)
    def initialize(engine:, fuel: nil, memory: nil, dsls: nil)
      @engine = engine
      @config = engine.config
      @fuel   = fuel || @config.fuel_limit
      @memory = memory || @config.memory_limit
      @dsls   = dsls
    end

    # Evaluate Janet source code in a sandboxed environment.
    #
    # @param source [String] Janet source code
    # @param context [Hash] The context passed to the script as `ctx`.
    #   Structure is up to your DSL, but commonly: { values: {}, user: {}, meta: {} }
    # @return [Result] Parsed result from the Janet script
    # @raise [TimeoutError] if fuel is exhausted
    # @raise [MemoryError] if memory limit exceeded
    # @raise [EvaluationError] if the script errors
    def evaluate(source:, context: {})
      # Create a new store with fuel limit
      store = Wasmtime::Store.new(@engine.wasm_engine)
      store.set_fuel(@fuel)

      # Set up WASI (Janet needs basic I/O even if sandboxed)
      wasi_config = Wasmtime::WasiConfig.new
        .set_stdin_string("")
        .inherit_stdout  # For debugging; could capture instead
        .inherit_stderr

      # Create linker and add WASI
      linker = Wasmtime::Linker.new(@engine.wasm_engine)
      Wasmtime::WASI::P1.add_to_linker_sync(linker)

      # Create store with WASI config
      store = Wasmtime::Store.new(@engine.wasm_engine, wasi_p1_config: wasi_config)
      store.set_fuel(@fuel)

      # Define stubs for functions not available in WASI
      # tmpfile is deprecated in WASI but Janet's io.c still references it
      tmpfile_stub = Wasmtime::Func.new(store, [], [:i32]) { 0 }
      linker.define(store, "env", "tmpfile", tmpfile_stub)

      # Instantiate the module
      instance = linker.instantiate(store, @engine.wasm_module)

      # Get memory export
      memory = instance.export("memory").to_memory

      # Get function exports
      sandbox_alloc      = instance.export("sandbox_alloc").to_func
      sandbox_eval       = instance.export("sandbox_eval").to_func
      sandbox_result_ptr = instance.export("sandbox_result_ptr").to_func
      sandbox_result_len = instance.export("sandbox_result_len").to_func

      # Build the full Janet source with sandbox preamble
      full_source = build_source(source, context)
      src_bytes = full_source.encode("utf-8")

      # Allocate memory for source in WASM
      ptr = sandbox_alloc.call(src_bytes.bytesize)

      # Write source into WASM linear memory
      memory.write(ptr, src_bytes)

      # Run evaluation
      status = sandbox_eval.call(ptr, src_bytes.bytesize)

      # Get result
      result_ptr = sandbox_result_ptr.call
      result_len = sandbox_result_len.call

      if result_len > @config.max_result_size
        raise ResultError, "Result exceeds maximum size " \
          "(#{result_len} > #{@config.max_result_size})"
      end

      # Read result from WASM memory
      raw_json = memory.read(result_ptr, result_len)

      # Check for evaluation errors
      if status != 0
        begin
          error_data = JSON.parse(raw_json, symbolize_names: true)
          raise EvaluationError.new(janet_error: error_data[:error] || "Unknown error")
        rescue JSON::ParserError
          raise EvaluationError.new(janet_error: "Evaluation failed with status #{status}")
        end
      end

      parse_result(raw_json)

    rescue Wasmtime::Trap => e
      if e.message.include?("fuel") || e.message.include?("out of fuel")
        raise TimeoutError
      elsif e.message.include?("memory")
        raise MemoryError
      else
        raise EvaluationError.new(janet_error: e.message)
      end
    end

    private

    def effective_dsls
      @dsls || @config.default_dsls
    end

    def build_source(user_source, context)
      parts = []

      # 1. Sandbox restrictions (Janet's built-in sandbox function)
      # Note: These flags may not all be available depending on Janet build
      flags = @config.sandbox_flags.map { |f| ":#{f}" }.join(" ")
      parts << "(sandbox #{flags})" unless @config.sandbox_flags.empty?

      # 2. Remove blocked symbols from environment
      if @config.blocked_symbols.any?
        symbols = @config.blocked_symbols.map { |s| "'#{s}" }.join(" ")
        parts << <<~JANET
          (each sym [#{symbols}]
            (put (curenv) sym nil))
        JANET
      end

      # 3. Inject context as `ctx` variable
      context_json = context.to_json
      parts << "(def ctx (json/decode `#{escape_janet_long_string(context_json)}` true))"

      # 4. Inject enabled DSLs
      dsl_list = effective_dsls
      if dsl_list.any?
        parts << "# ---- DSL MODULES ----"
        dsl_list.each do |dsl_name|
          parts << "# DSL: #{dsl_name}"
          parts << @config.dsl_source(dsl_name)
        end
        parts << "# ---- END DSL MODULES ----"
      end

      # 5. User source (wrapped to capture result)
      parts << "# ---- USER CODE ----"
      parts << "(def __user_result__ (do\n#{user_source}\n))"
      parts << "# ---- END USER CODE ----"

      # 6. Encode result as JSON string
      # This is what gets returned to Ruby
      parts << "(json/encode __user_result__)"

      parts.join("\n\n")
    end

    def escape_janet_long_string(str)
      # Janet long strings use backticks. If the JSON contains backticks,
      # we need to use a multi-backtick long string.
      if str.include?("`")
        # Count max consecutive backticks and use one more
        max_ticks = str.scan(/`+/).map(&:length).max || 0
        delimiter = "`" * (max_ticks + 1)
        "#{delimiter}#{str}#{delimiter}"
      else
        str
      end
    end

    def parse_result(raw_json)
      data = JSON.parse(raw_json, symbolize_names: true)

      # If the result is a hash with our expected keys, use structured Result
      if data.is_a?(Hash)
        Result.new(
          visibility: data[:visibility] || {},
          validation: data[:validation] || {},
          computed:   data[:computed]   || {},
          raw:        data
        )
      else
        # For non-hash results, wrap in raw
        Result.new(
          visibility: {},
          validation: {},
          computed:   {},
          raw:        data
        )
      end
    rescue JSON::ParserError => e
      raise ResultError, "Failed to parse Janet result as JSON: #{e.message}"
    end
  end
end
