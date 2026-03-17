#!/bin/bash
#
# Build janet.wasm for use with Wasmtime (Ruby gem)
#
# This script builds Janet as a WASI module that can be loaded by the
# wasmtime Ruby gem.
#
# Prerequisites:
#   - wasi-sdk installed (set WASI_SDK_PATH or use nix develop)
#
# Usage:
#   ./build.sh                           # Build with wasi-sdk
#   JANET_VERSION=1.35.0 ./build.sh      # Specific Janet version

set -euo pipefail

JANET_VERSION="${JANET_VERSION:-1.41.2}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
JANET_DIR="${BUILD_DIR}/janet"
STUBS_DIR="${SCRIPT_DIR}/stubs"

# Find wasi-sdk
if [[ -z "${WASI_SDK_PATH:-}" ]]; then
    # Try common locations
    if [[ -d "$HOME/wasi-sdk-31.0-x86_64-linux" ]]; then
        WASI_SDK_PATH="$HOME/wasi-sdk-31.0-x86_64-linux"
    else
        echo "ERROR: WASI_SDK_PATH not set and wasi-sdk not found."
        echo "       Install wasi-sdk and set WASI_SDK_PATH, or run from 'nix develop'."
        exit 1
    fi
fi

CC="${WASI_SDK_PATH}/bin/clang"

if [[ ! -x "${CC}" ]]; then
    echo "ERROR: wasi-sdk clang not found at ${CC}"
    exit 1
fi

echo "==> Building janet.wasm v${JANET_VERSION}"
echo "    Using wasi-sdk: ${WASI_SDK_PATH}"

# Create build directory
mkdir -p "${BUILD_DIR}"
mkdir -p "${JANET_DIR}"

# Download Janet source if needed
if [[ ! -f "${JANET_DIR}/janet.c" ]]; then
    echo "==> Downloading Janet ${JANET_VERSION}..."

    if [[ "$JANET_VERSION" == "latest" ]]; then
        BASE_URL="https://github.com/janet-lang/janet/releases/latest/download"
    else
        BASE_URL="https://github.com/janet-lang/janet/releases/download/v${JANET_VERSION}"
    fi

    curl -sfL -o "${JANET_DIR}/janet.c" "${BASE_URL}/janet.c"
    curl -sfL -o "${JANET_DIR}/janet.h" "${BASE_URL}/janet.h"

    echo "    Downloaded janet.c and janet.h"
fi

# Copy our glue code and JSON module
cp "${SCRIPT_DIR}/wasmtime_glue.c" "${BUILD_DIR}/wasmtime_glue.c"
cp "${SCRIPT_DIR}/json.c" "${BUILD_DIR}/json.c"

# Build with clang targeting WASI
cd "${BUILD_DIR}"

echo "==> Compiling with clang --target=wasm32-wasi..."

# Janet feature flags for WASM build
# See: https://github.com/janet-lang/janet/blob/master/src/conf/janetconf.h
JANET_DEFINES=(
    -DJANET_SINGLE_THREADED  # Use exit() instead of pthread_exit()
    -DJANET_NO_NET           # Disable networking
    -DJANET_NO_PROCESSES     # Disable process spawning
    -DJANET_NO_DYNAMIC_MODULES  # Disable native modules
    -DJANET_REDUCED_OS       # Minimal OS interface
    -DJANET_NO_PTHREADS      # Disable threading
    -DJANET_NO_EV            # Disable event loop (uses signals)
    -DJANET_NO_ASSEMBLER     # Disable assembler
    -DJANET_NO_FFI           # Disable FFI
    -DJANET_NO_UMASK         # Disable umask
    -DJANET_NO_SYMLINKS      # Disable symlinks (not supported in WASI)
    -DJANET_NO_REALPATH      # Disable realpath (limited in WASI)
    -D_WASI_EMULATED_SIGNAL  # Enable minimal signal emulation
)

"${CC}" \
    -isystem "${STUBS_DIR}" \
    -O2 \
    "${JANET_DEFINES[@]}" \
    -I "${JANET_DIR}" \
    -fno-exceptions \
    -Wl,--export=sandbox_alloc \
    -Wl,--export=sandbox_free \
    -Wl,--export=sandbox_eval \
    -Wl,--export=sandbox_setup \
    -Wl,--export=sandbox_eval_user \
    -Wl,--export=sandbox_result_ptr \
    -Wl,--export=sandbox_result_len \
    -Wl,--export=sandbox_init \
    -Wl,--export=sandbox_deinit \
    -Wl,--export=memory \
    -Wl,--no-entry \
    -Wl,--allow-undefined \
    "${JANET_DIR}/janet.c" \
    wasmtime_glue.c \
    json.c \
    -lwasi-emulated-signal \
    -o janet.wasm

# Move to final location
mv janet.wasm "${SCRIPT_DIR}/janet.wasm"

# Report success
WASM_SIZE=$(du -h "${SCRIPT_DIR}/janet.wasm" | cut -f1)
echo ""
echo "==> Build successful!"
echo "    Output: ${SCRIPT_DIR}/janet.wasm (${WASM_SIZE})"
echo ""
echo "    Exports:"
echo "      - sandbox_alloc(size) -> ptr"
echo "      - sandbox_free(ptr)"
echo "      - sandbox_setup(preamble_ptr, preamble_len) -> status"
echo "      - sandbox_eval_user(source_ptr, source_len) -> status"
echo "      - sandbox_eval(source_ptr, source_len) -> status  [legacy]"
echo "      - sandbox_result_ptr() -> ptr"
echo "      - sandbox_result_len() -> len"

# Cleanup (optional)
# rm -rf "${BUILD_DIR}"
