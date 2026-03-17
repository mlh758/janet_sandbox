# frozen_string_literal: true

require "spec_helper"
require "wasmtime"

# Low-level WASM interface tests
# These test the raw WASM exports directly, bypassing the JanetSandbox Ruby API
RSpec.describe "Janet WASM Module" do
  let(:wasm_path) { File.expand_path("../wasm/janet.wasm", __dir__) }

  before do
    skip "janet.wasm not available" unless File.exist?(wasm_path)

    engine = Wasmtime::Engine.new
    wasm_bytes = File.binread(wasm_path)
    mod = Wasmtime::Module.new(engine, wasm_bytes)

    linker = Wasmtime::Linker.new(engine)
    Wasmtime::WASI::P1.add_to_linker_sync(linker)

    wasi_config = Wasmtime::WasiConfig.new
      .set_stdin_string("")
      .inherit_stdout
      .inherit_stderr

    @store = Wasmtime::Store.new(engine, wasi_p1_config: wasi_config)

    # Define stubs for functions not available in WASI
    func = Wasmtime::Func.new(@store, [], [:i32]) { |*_args| 0 }
    linker.define(@store, "env", "tmpfile", func)

    instance = linker.instantiate(@store, mod)

    @memory = instance.export("memory")&.to_memory
    @sandbox_alloc = instance.export("sandbox_alloc")&.to_func
    @sandbox_eval = instance.export("sandbox_eval")&.to_func
    @sandbox_result_ptr = instance.export("sandbox_result_ptr")&.to_func
    @sandbox_result_len = instance.export("sandbox_result_len")&.to_func
  end

  def run_janet(code)
    src_bytes = code.encode("utf-8")
    ptr = @sandbox_alloc.call(src_bytes.bytesize)
    @memory.write(ptr, src_bytes)
    status = @sandbox_eval.call(ptr, src_bytes.bytesize)
    result_ptr = @sandbox_result_ptr.call
    result_len = @sandbox_result_len.call
    result = result_len > 0 ? @memory.read(result_ptr, result_len) : ""
    { status: status, result: result }
  end

  describe "WASM exports" do
    it "exports memory" do
      expect(@memory).not_to be_nil
    end

    it "exports sandbox_alloc" do
      expect(@sandbox_alloc).not_to be_nil
    end

    it "exports sandbox_eval" do
      expect(@sandbox_eval).not_to be_nil
    end

    it "exports sandbox_result_ptr" do
      expect(@sandbox_result_ptr).not_to be_nil
    end

    it "exports sandbox_result_len" do
      expect(@sandbox_result_len).not_to be_nil
    end
  end

  describe "Janet evaluation" do
    it "evaluates simple arithmetic" do
      result = run_janet("(+ 10 20 30)")
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("60")
    end

    it "evaluates string operations" do
      result = run_janet('(string "Hello, " "World!")')
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("Hello, World!")
    end

    it "evaluates list operations" do
      result = run_janet("(length [1 2 3 4 5])")
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("5")
    end

    it "evaluates map/reduce" do
      result = run_janet("(reduce + 0 [1 2 3 4 5])")
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("15")
    end

    it "evaluates conditionals" do
      result = run_janet('(if (> 5 3) "yes" "no")')
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("yes")
    end

    it "evaluates function definitions" do
      result = run_janet("(do (defn square [x] (* x x)) (square 7))")
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("49")
    end

    it "evaluates let bindings" do
      result = run_janet("(let [x 10 y 20] (+ x y))")
      expect(result[:status]).to eq(0)
      expect(result[:result]).to eq("30")
    end

    it "evaluates struct literals" do
      result = run_janet('(string/format "%j" {:a 1 :b 2})')
      expect(result[:status]).to eq(0)
      expect(result[:result]).to include(":a")
      expect(result[:result]).to include(":b")
    end
  end

  describe "error handling" do
    it "returns non-zero status for syntax errors" do
      result = run_janet("(+ 1 2")  # Missing closing paren
      expect(result[:status]).not_to eq(0)
      expect(result[:result]).to include("error")
    end
  end

  describe "sandbox restrictions" do
    let(:readme_path) { File.expand_path("../README.md", __dir__) }

    it "blocks slurp file reading" do
      result = run_janet("(slurp #{readme_path.inspect})")
      expect(result[:status]).not_to eq(0)
    rescue Wasmtime::Trap
      # WASM trap also means the operation is blocked
    end

    it "blocks file/open" do
      result = run_janet("(file/open #{readme_path.inspect} :r)")
      # file/open returns nil on failure rather than raising an error
      expect(result[:status] != 0 || result[:result] == "nil").to be true
    rescue Wasmtime::Trap
      # WASM trap also means the operation is blocked
    end

    it "blocks file/read" do
      result = run_janet("(file/read (file/open #{readme_path.inspect} :r) :all)")
      expect(result[:status]).not_to eq(0)
    rescue Wasmtime::Trap
      # WASM trap also means the operation is blocked
    end

    it "blocks net/connect" do
      result = run_janet('(net/connect "example.com" "80")')
      expect(result[:status]).not_to eq(0)
    rescue Wasmtime::Trap, Wasmtime::Error
      # Trap or error means the operation is blocked
    end

    it "blocks net/listen" do
      result = run_janet('(net/listen "127.0.0.1" "8080")')
      expect(result[:status]).not_to eq(0)
    rescue Wasmtime::Trap, Wasmtime::Error
      # Trap or error means the operation is blocked
    end
  end
end
