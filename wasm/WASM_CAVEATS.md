# Janet WASM Build Caveats

This document records the compromises and workarounds required to build Janet as a WASM module that works with the `wasmtime-rb` Ruby gem.

## Prerequisites

### wasi-sdk Installation

The build requires [wasi-sdk](https://github.com/WebAssembly/wasi-sdk), a complete toolchain for building WASI (WebAssembly System Interface) modules.

```bash
# Download from https://github.com/WebAssembly/wasi-sdk/releases
# Example for version 31 on x86_64 Linux:
curl -LO https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-31/wasi-sdk-31.0-x86_64-linux.tar.gz
tar xzf wasi-sdk-31.0-x86_64-linux.tar.gz -C ~/

# Set environment variable (or add to your shell profile)
export WASI_SDK_PATH="$HOME/wasi-sdk-31.0-x86_64-linux"
```

The `nix develop` shell sets this automatically if wasi-sdk is installed at `~/wasi-sdk-31.0-x86_64-linux`.

## Compromises and Workarounds

### 1. setjmp/longjmp Stub Implementation

**Problem:** Janet uses `setjmp`/`longjmp` for error handling (panics, assertions, etc.). wasi-sdk 31+ implements these using the WASM Exception Handling proposal, which requires compiling with `-mllvm -wasm-enable-sjlj`.

**Issue:** The `wasmtime-rb` gem (v42.0.1) does not expose the `wasm_exceptions` configuration option, so it cannot load WASM modules that use exception handling.

**Workaround:** We provide a stub `setjmp.h` in `wasm/stubs/` that:

- Makes `setjmp` always return 0 (simulating the initial call)
- Makes `longjmp` call `abort()`

**Consequences:**

- Normal Janet evaluation works correctly
- **Janet runtime errors (panics) will cause the WASM module to abort** instead of returning an error gracefully
- The Ruby side will see a `Wasmtime::Trap` exception instead of a structured error response
- This is acceptable for sandboxed evaluation where errors should terminate execution anyway

**Future fix:** When `wasmtime-rb` adds support for `wasm_exceptions: true` in engine configuration, we can:

1. Remove the stub `setjmp.h`
2. Add `-mllvm -wasm-enable-sjlj` back to the build
3. Get proper error propagation from Janet

### 2. Missing POSIX Headers

**Problem:** Janet's amalgamated source includes several POSIX headers that don't exist in WASI.

**Workaround:** Stub headers provided in `wasm/stubs/`:

- `sys/wait.h` - Process wait functions (not used with `JANET_NO_PROCESSES`)
- `spawn.h` - Process spawning (not used with `JANET_NO_PROCESSES`)

These are included via `-isystem "${STUBS_DIR}"` before the WASI sysroot.

### 3. tmpfile() Not Available in WASI

**Problem:** Janet's `io.c` references `tmpfile()` which is deprecated/unavailable in WASI.

**Workaround:** The Ruby test harness provides a stub import:

```ruby
linker.define(store, "env", "tmpfile", func_returning_null)
```

This returns NULL, which Janet handles gracefully (temp file creation fails).

### 4. Disabled Janet Features

The following Janet features are disabled via compile-time defines to reduce dependencies and attack surface:

| Define                     | Effect                                   |
| -------------------------- | ---------------------------------------- |
| `JANET_SINGLE_THREADED`    | Use `exit()` instead of `pthread_exit()` |
| `JANET_NO_NET`             | Disable networking                       |
| `JANET_NO_PROCESSES`       | Disable process spawning                 |
| `JANET_NO_DYNAMIC_MODULES` | Disable native module loading            |
| `JANET_REDUCED_OS`         | Minimal OS interface                     |
| `JANET_NO_PTHREADS`        | Disable threading                        |
| `JANET_NO_EV`              | Disable event loop                       |
| `JANET_NO_ASSEMBLER`       | Disable inline assembler                 |
| `JANET_NO_FFI`             | Disable foreign function interface       |
| `JANET_NO_UMASK`           | Disable umask                            |
| `JANET_NO_SYMLINKS`        | Disable symlink operations               |
| `JANET_NO_REALPATH`        | Disable realpath (limited in WASI)       |

### 5. JSON Encoding

**Clarification:** The glue code comments mention `json/encode`, but the actual implementation uses Janet's built-in `%j` format specifier via `janet_formatb()`. This is part of Janet's core and does **not** require the json module.

- If the evaluated expression returns a string, it's used directly
- Otherwise, `%j` formatting produces a JSON-like representation
- The `json` module (`json/encode`, `json/decode`) is **not** available in the core environment

To use actual JSON, you can either:

1. Use `(string/format "%j" value)` for output (built-in)
2. Import the json module if available in your Janet build

## Alternative Approaches Considered

### Emscripten

Emscripten has a software-based setjmp/longjmp implementation that doesn't require WASM exception handling. However:

- Emscripten is primarily browser-focused
- It adds `env::invoke_*` imports that require additional stubs
- wasi-sdk is cleaner for server-side WASI runtimes

### Older wasi-sdk Versions

Earlier wasi-sdk versions (pre-20) may have had different setjmp implementations, but:

- They lack other improvements and bug fixes
- The stub approach is more maintainable

## Testing

After building, test with:

```bash
ruby test_wasm.rb
```

All arithmetic, string operations, list operations, conditionals, function definitions, and struct formatting should work correctly.
