#!/usr/bin/env ruby
# Quick test of the janet.wasm with wasmtime-rb

require 'wasmtime'

wasm_path = File.expand_path('wasm/janet.wasm', __dir__)

puts "Loading WASM from: #{wasm_path}"
puts "File size: #{File.size(wasm_path)} bytes"

# Create engine
engine = Wasmtime::Engine.new

# Load module
puts "\nCompiling module..."
wasm_bytes = File.binread(wasm_path)
mod = Wasmtime::Module.new(engine, wasm_bytes)

puts "Module compiled successfully!"

# Create store and linker
puts "\nSetting up linker with WASI and stubs..."

linker = Wasmtime::Linker.new(engine)
Wasmtime::WASI::P1.add_to_linker_sync(linker)

# WASI config
wasi_config = Wasmtime::WasiConfig.new
  .set_stdin_string("")
  .inherit_stdout
  .inherit_stderr

store = Wasmtime::Store.new(engine, wasi_p1_config: wasi_config)

# Define stubs for functions not available in WASI
# tmpfile is deprecated in WASI but Janet's io.c still references it
env_stubs = {
  'tmpfile' => [[], [:i32]],  # () -> FILE* (returns null/0)
}

env_stubs.each do |name, (params, results)|
  begin
    func = Wasmtime::Func.new(store, params, results) do |*args|
      puts "WARNING: env stub '#{name}' called"
      0  # Return NULL for tmpfile
    end
    linker.define(store, "env", name, func)
    puts "  Defined stub: env::#{name}"
  rescue => e
    puts "  Failed to define #{name}: #{e.message}"
  end
end

# Try to instantiate
puts "\nInstantiating module..."
begin
  instance = linker.instantiate(store, mod)
  puts "Instance created!"
rescue Wasmtime::Error => e
  puts "Instantiation failed: #{e.message}"

  # Try to extract what imports are missing
  if e.message.include?("unknown import")
    puts "\nMissing import detected. The WASM needs:"
    puts e.message
  end
  exit 1
end

# Get exports
memory = instance.export("memory")&.to_memory
sandbox_alloc = instance.export("sandbox_alloc")&.to_func
sandbox_eval = instance.export("sandbox_eval")&.to_func
sandbox_result_ptr = instance.export("sandbox_result_ptr")&.to_func
sandbox_result_len = instance.export("sandbox_result_len")&.to_func

puts "\nFunction exports found:"
puts "  memory: #{memory ? 'yes' : 'no'}"
puts "  sandbox_alloc: #{sandbox_alloc ? 'yes' : 'no'}"
puts "  sandbox_eval: #{sandbox_eval ? 'yes' : 'no'}"
puts "  sandbox_result_ptr: #{sandbox_result_ptr ? 'yes' : 'no'}"
puts "  sandbox_result_len: #{sandbox_result_len ? 'yes' : 'no'}"

def run_janet(memory, sandbox_alloc, sandbox_eval, sandbox_result_ptr, sandbox_result_len, code)
  src_bytes = code.encode('utf-8')
  ptr = sandbox_alloc.call(src_bytes.bytesize)
  memory.write(ptr, src_bytes)
  status = sandbox_eval.call(ptr, src_bytes.bytesize)
  result_ptr = sandbox_result_ptr.call
  result_len = sandbox_result_len.call
  result = result_len > 0 ? memory.read(result_ptr, result_len) : ""
  { status: status, result: result }
end

if sandbox_alloc && sandbox_eval && sandbox_result_ptr && sandbox_result_len && memory
  puts "\n=== Running Janet Tests ==="

  tests = [
    ['Simple arithmetic', '(+ 10 20 30)'],
    ['String operations', '(string "Hello, " "World!")'],
    ['List operations', '(length [1 2 3 4 5])'],
    ['Map/reduce', '(reduce + 0 [1 2 3 4 5])'],
    ['Conditional', '(if (> 5 3) "yes" "no")'],
    ['Function definition', '(do (defn square [x] (* x x)) (square 7))'],
    ['Let binding', '(let [x 10 y 20] (+ x y))'],
    ['Struct literal', '(string/format "%j" {:a 1 :b 2})'],
  ]

  all_passed = true
  tests.each do |name, code|
    result = run_janet(memory, sandbox_alloc, sandbox_eval, sandbox_result_ptr, sandbox_result_len, code)
    status_str = result[:status] == 0 ? "OK" : "ERR"
    puts "\n#{name}:"
    puts "  Code:   #{code}"
    puts "  Status: #{status_str} (#{result[:status]})"
    puts "  Result: #{result[:result]}"
    all_passed = false if result[:status] != 0
  end

  puts "\n" + "=" * 40
  if all_passed
    puts "All tests passed!"
  else
    puts "Some tests failed (see above)"
  end
else
  puts "\nMissing required exports!"
end
