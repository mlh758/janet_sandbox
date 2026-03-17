/*
 * wasmtime_glue.c - Janet WASM interface for Wasmtime (WASI-based)
 *
 * This provides a simple interface for evaluating Janet code from Ruby via Wasmtime.
 * Results are returned via a buffer (sandbox_result_ptr/len), formatted as strings
 * or using Janet's %j format for other types.
 *
 * Two-phase evaluation:
 *   1. sandbox_setup(preamble) - Initialize VM, run setup code (no fuel limit needed)
 *   2. sandbox_eval_user(code) - Evaluate user code (with fuel limit)
 *
 * Build: ./build.sh (requires wasi-sdk, see WASM_CAVEATS.md)
 */

#include <stdlib.h>
#include <string.h>
#include <stdio.h>

/* Include Janet header AFTER stdlib to avoid macro conflicts */
#include "janet.h"

/* Forward declaration for JSON module registration */
extern void janet_lib_json(JanetTable *env);

/* Result buffer for returning data to host */
static char *result_buffer = NULL;
static size_t result_len = 0;

/* Persistent environment for two-phase evaluation */
static JanetTable *current_env = NULL;

/* Exported: Allocate memory for input data */
__attribute__((export_name("sandbox_alloc")))
void *sandbox_alloc(size_t size) {
    return malloc(size);
}

/* Exported: Free allocated memory */
__attribute__((export_name("sandbox_free")))
void sandbox_free(void *ptr) {
    free(ptr);
}

/* Exported: Get pointer to result buffer */
__attribute__((export_name("sandbox_result_ptr")))
void *sandbox_result_ptr(void) {
    return result_buffer;
}

/* Exported: Get length of result */
__attribute__((export_name("sandbox_result_len")))
size_t sandbox_result_len(void) {
    return result_len;
}

/* Internal: Set the result buffer */
static void set_result(const char *data, size_t len) {
    if (result_buffer) {
        free(result_buffer);
    }
    result_buffer = malloc(len + 1);
    if (result_buffer) {
        memcpy(result_buffer, data, len);
        result_buffer[len] = '\0';
        result_len = len;
    } else {
        result_len = 0;
    }
}

/* Internal: Set error result as JSON */
static void set_error(const char *error_msg) {
    /* Escape the error message for JSON */
    size_t msg_len = strlen(error_msg);
    size_t escaped_capacity = msg_len * 2 + 64;
    char *escaped = malloc(escaped_capacity);
    if (!escaped) {
        set_result("{\"error\":\"memory allocation failed\"}", 36);
        return;
    }

    size_t j = 0;
    for (size_t i = 0; i < msg_len && j < escaped_capacity - 2; i++) {
        char c = error_msg[i];
        if (c == '"' || c == '\\') {
            escaped[j++] = '\\';
            escaped[j++] = c;
        } else if (c == '\n') {
            escaped[j++] = '\\';
            escaped[j++] = 'n';
        } else if (c == '\r') {
            escaped[j++] = '\\';
            escaped[j++] = 'r';
        } else if (c == '\t') {
            escaped[j++] = '\\';
            escaped[j++] = 't';
        } else if ((unsigned char)c >= 32) {
            escaped[j++] = c;
        }
    }
    escaped[j] = '\0';

    char *json = malloc(j + 32);
    if (json) {
        sprintf(json, "{\"error\":\"%s\"}", escaped);
        set_result(json, strlen(json));
        free(json);
    }
    free(escaped);
}

/*
 * Exported: Evaluate Janet source code
 *
 * Parameters:
 *   source_ptr - Pointer to Janet source code in WASM memory
 *   source_len - Length of source code in bytes
 *
 * Returns:
 *   0 on success, non-zero on error
 *
 * After calling, use sandbox_result_ptr() and sandbox_result_len() to get the result.
 * - If the result is a string or buffer, it's returned directly
 * - Otherwise, it's formatted using Janet's %j (JSON-like) format
 *
 * Note: The json module is NOT available in janet_core_env(). Use
 * (string/format "%j" value) for JSON-like output, which is built-in.
 */
__attribute__((export_name("sandbox_eval")))
int sandbox_eval(const char *source_ptr, size_t source_len) {
    /* Initialize Janet VM */
    janet_init();

    /* Get core environment */
    JanetTable *env = janet_core_env(NULL);

    /* Register JSON module */
    janet_lib_json(env);

    /* Create a null-terminated copy of the source */
    char *source = malloc(source_len + 1);
    if (!source) {
        set_error("Failed to allocate memory for source");
        janet_deinit();
        return 1;
    }
    memcpy(source, source_ptr, source_len);
    source[source_len] = '\0';

    /* Evaluate the source */
    Janet result;
    int status = janet_dostring(env, source, "eval", &result);
    free(source);

    if (status != 0) {
        /* Evaluation failed - try to get error info */
        set_error("Janet evaluation failed");
        janet_deinit();
        return status;
    }

    /*
     * The result should be a string (from json/encode).
     * If it's already a string, use it directly.
     * Otherwise, encode it as Janet's %j format (JSON-like).
     */
    if (janet_checktype(result, JANET_STRING)) {
        const uint8_t *str = janet_unwrap_string(result);
        int32_t len = janet_string_length(str);
        set_result((const char *)str, (size_t)len);
    } else if (janet_checktype(result, JANET_BUFFER)) {
        JanetBuffer *buf = janet_unwrap_buffer(result);
        set_result((const char *)buf->data, (size_t)buf->count);
    } else {
        /* Not a string - format it as JSON */
        JanetBuffer *buf = janet_buffer(256);
        janet_formatb(buf, "%j", result);  /* %j = JSON-like format */
        set_result((const char *)buf->data, (size_t)buf->count);
    }

    janet_deinit();
    return 0;
}

/*
 * Exported: Setup phase - initialize VM and run preamble code.
 *
 * This runs WITHOUT fuel limits (called before fuel is set).
 * Use this to:
 *   - Remove blocked symbols
 *   - Inject context data
 *   - Load DSL code
 *
 * Parameters:
 *   preamble_ptr - Pointer to Janet preamble code in WASM memory
 *   preamble_len - Length of preamble code in bytes
 *
 * Returns:
 *   0 on success, non-zero on error
 */
__attribute__((export_name("sandbox_setup")))
int sandbox_setup(const char *preamble_ptr, size_t preamble_len) {
    /* Initialize Janet VM */
    janet_init();

    /* Get core environment and save it */
    current_env = janet_core_env(NULL);

    /* Register JSON module */
    janet_lib_json(current_env);

    /* If there's preamble code, run it */
    if (preamble_len > 0) {
        char *preamble = malloc(preamble_len + 1);
        if (!preamble) {
            set_error("Failed to allocate memory for preamble");
            janet_deinit();
            current_env = NULL;
            return 1;
        }
        memcpy(preamble, preamble_ptr, preamble_len);
        preamble[preamble_len] = '\0';

        Janet result;
        int status = janet_dostring(current_env, preamble, "setup", &result);
        free(preamble);

        if (status != 0) {
            set_error("Preamble evaluation failed");
            janet_deinit();
            current_env = NULL;
            return status;
        }
    }

    return 0;
}

/*
 * Exported: User code phase - evaluate user code with fuel limits.
 *
 * Must be called after sandbox_setup(). This is where fuel limits apply.
 * After this call completes, the VM is deinitialized.
 *
 * Parameters:
 *   source_ptr - Pointer to user Janet code in WASM memory
 *   source_len - Length of source code in bytes
 *
 * Returns:
 *   0 on success, non-zero on error
 */
__attribute__((export_name("sandbox_eval_user")))
int sandbox_eval_user(const char *source_ptr, size_t source_len) {
    if (!current_env) {
        set_error("sandbox_setup must be called before sandbox_eval_user");
        return 1;
    }

    /* Create a null-terminated copy of the source */
    char *source = malloc(source_len + 1);
    if (!source) {
        set_error("Failed to allocate memory for source");
        janet_deinit();
        current_env = NULL;
        return 1;
    }
    memcpy(source, source_ptr, source_len);
    source[source_len] = '\0';

    /* Evaluate the user source */
    Janet result;
    int status = janet_dostring(current_env, source, "eval", &result);
    free(source);

    if (status != 0) {
        set_error("Janet evaluation failed");
        janet_deinit();
        current_env = NULL;
        return status;
    }

    /*
     * The result should be a string (from json/encode).
     * If it's already a string, use it directly.
     * Otherwise, encode it as Janet's %j format (JSON-like).
     */
    if (janet_checktype(result, JANET_STRING)) {
        const uint8_t *str = janet_unwrap_string(result);
        int32_t len = janet_string_length(str);
        set_result((const char *)str, (size_t)len);
    } else if (janet_checktype(result, JANET_BUFFER)) {
        JanetBuffer *buf = janet_unwrap_buffer(result);
        set_result((const char *)buf->data, (size_t)buf->count);
    } else {
        /* Not a string - format it as JSON */
        JanetBuffer *buf = janet_buffer(256);
        janet_formatb(buf, "%j", result);
        set_result((const char *)buf->data, (size_t)buf->count);
    }

    janet_deinit();
    current_env = NULL;
    return 0;
}

/*
 * Exported: Initialize Janet (optional, for persistent environments)
 * Note: sandbox_eval already calls init/deinit, so this is only needed
 * if you want to keep the VM alive between calls.
 */
__attribute__((export_name("sandbox_init")))
void sandbox_init(void) {
    janet_init();
}

/*
 * Exported: Deinitialize Janet
 */
__attribute__((export_name("sandbox_deinit")))
void sandbox_deinit(void) {
    janet_deinit();
    current_env = NULL;
}
