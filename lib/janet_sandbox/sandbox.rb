# frozen_string_literal: true

module JanetSandbox
  class Sandbox
    # @param engine [Engine] The parent engine
    # @param fuel [Integer, nil] Override fuel limit
    # @param dsls [Array<Symbol>, nil] DSLs to inject (nil uses config defaults)
    def initialize(engine:, fuel: nil, dsls: nil)
      @engine = engine
      @config = engine.config
      @fuel   = fuel || @config.fuel_limit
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
      # Set up WASI (Janet needs basic I/O even if sandboxed)
      wasi_config = Wasmtime::WasiConfig.new
        .set_stdin_string("")
        .inherit_stdout  # For debugging; could capture instead
        .inherit_stderr

      # Create store with large limits for setup phase (will be reset for user code)
      store = Wasmtime::Store.new(@engine.wasm_engine, wasi_p1_config: wasi_config)
      store.set_fuel(10_000_000_000) # 10 billion for setup - effectively unlimited
      store.set_epoch_deadline(1_000_000) if @config.epoch_deadline # High deadline for setup

      # Create linker and add WASI
      linker = Wasmtime::Linker.new(@engine.wasm_engine)
      Wasmtime::WASI::P1.add_to_linker_sync(linker)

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
      sandbox_setup      = instance.export("sandbox_setup").to_func
      sandbox_eval_user  = instance.export("sandbox_eval_user").to_func
      sandbox_result_ptr = instance.export("sandbox_result_ptr").to_func
      sandbox_result_len = instance.export("sandbox_result_len").to_func

      # Phase 1: Setup (runs without fuel limit)
      # This initializes the VM, loads DSLs, injects context, removes blocked symbols
      preamble = build_preamble(context)
      preamble_bytes = preamble.encode("utf-8")
      preamble_ptr = sandbox_alloc.call(preamble_bytes.bytesize)
      memory.write(preamble_ptr, preamble_bytes)

      setup_status = sandbox_setup.call(preamble_ptr, preamble_bytes.bytesize)
      if setup_status != 0
        handle_error(memory, sandbox_result_ptr, sandbox_result_len, setup_status)
      end

      # Phase 2: User code evaluation (runs with fuel limit)
      # Allocate and write user code before setting fuel limit
      user_code = build_user_code(source)
      user_bytes = user_code.encode("utf-8")
      user_ptr = sandbox_alloc.call(user_bytes.bytesize)
      memory.write(user_ptr, user_bytes)

      # NOW set execution limits - only the eval itself is restricted
      store.set_fuel(@fuel)
      if @config.epoch_deadline
        store.set_epoch_deadline(@config.epoch_deadline)
      end

      status = sandbox_eval_user.call(user_ptr, user_bytes.bytesize)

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
      elsif e.message.include?("epoch") || e.message.include?("interrupt")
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

    def handle_error(memory, result_ptr_func, result_len_func, status)
      result_ptr = result_ptr_func.call
      result_len = result_len_func.call
      raw_json = memory.read(result_ptr, result_len)
      begin
        error_data = JSON.parse(raw_json, symbolize_names: true)
        raise EvaluationError.new(janet_error: error_data[:error] || "Unknown error")
      rescue JSON::ParserError
        raise EvaluationError.new(janet_error: "Evaluation failed with status #{status}")
      end
    end

    # Build the preamble code that runs WITHOUT fuel limits.
    # This sets up the environment: blocked symbols, context, DSLs.
    def build_preamble(context)
      parts = []

      # 1. Remove blocked symbols from environment
      if @config.blocked_symbols.any?
        symbols = @config.blocked_symbols.map { |s| "'#{s}" }.join(" ")
        parts << <<~JANET
          (each sym [#{symbols}]
            (put (curenv) sym nil))
        JANET
      end

      # 2. Inject context as `ctx` variable
      context_json = context.to_json
      parts << "(def ctx (json/decode `#{escape_janet_long_string(context_json)}` true))"

      # 3. Inject enabled DSLs
      dsl_list = effective_dsls
      if dsl_list.any?
        parts << "# ---- DSL MODULES ----"
        dsl_list.each do |dsl_name|
          parts << "# DSL: #{dsl_name}"
          parts << @config.dsl_source(dsl_name)
        end
        parts << "# ---- END DSL MODULES ----"
      end

      parts.join("\n\n")
    end

    # Build the user code that runs WITH fuel limits.
    # This is just the user's source wrapped to capture and encode the result.
    def build_user_code(user_source)
      <<~JANET
        (def __user_result__ (do
        #{user_source}
        ))
        (json/encode __user_result__)
      JANET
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
      Result.new(raw: data)
    rescue JSON::ParserError => e
      raise ResultError, "Failed to parse Janet result as JSON: #{e.message}"
    end
  end
end
