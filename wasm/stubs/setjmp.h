/*
 * Stub setjmp.h for WASI without exception handling
 *
 * This provides a minimal setjmp/longjmp that doesn't actually save/restore
 * state. Janet uses these for error handling - without real implementations,
 * errors will cause abort() instead of propagating properly.
 *
 * This is a workaround until wasmtime-rb supports WASM exception handling.
 */

#ifndef _SETJMP_H
#define _SETJMP_H

#ifdef __cplusplus
extern "C" {
#endif

/* jmp_buf is just a placeholder - we don't actually save state */
typedef int jmp_buf[1];
typedef int sigjmp_buf[1];

/* setjmp always returns 0 (as if first call) */
#define setjmp(env) 0
#define _setjmp(env) 0
#define sigsetjmp(env, savemask) 0

/* longjmp will abort since we can't actually jump */
#include <stdlib.h>

static inline _Noreturn void longjmp(jmp_buf env, int val) {
    (void)env;
    (void)val;
    abort();
}

static inline _Noreturn void _longjmp(jmp_buf env, int val) {
    (void)env;
    (void)val;
    abort();
}

static inline _Noreturn void siglongjmp(sigjmp_buf env, int val) {
    (void)env;
    (void)val;
    abort();
}

#ifdef __cplusplus
}
#endif

#endif /* _SETJMP_H */
