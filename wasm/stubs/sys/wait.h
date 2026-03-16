/*
 * Stub sys/wait.h for WASI
 *
 * WASI doesn't support process management, so we provide empty stubs.
 * Janet's process-related code should be disabled via JANET_NO_PROCESSES.
 */

#ifndef _SYS_WAIT_H
#define _SYS_WAIT_H

#include <sys/types.h>

/* Wait status macros - return 0/false since processes aren't supported */
#define WIFEXITED(status)    1
#define WEXITSTATUS(status)  (status)
#define WIFSIGNALED(status)  0
#define WTERMSIG(status)     0
#define WIFSTOPPED(status)   0
#define WSTOPSIG(status)     0
#define WCOREDUMP(status)    0
#define WIFCONTINUED(status) 0

/* Wait options */
#define WNOHANG    1
#define WUNTRACED  2

/* Stub waitpid - should never be called with JANET_NO_PROCESSES */
static inline pid_t waitpid(pid_t pid, int *status, int options) {
    (void)pid;
    (void)options;
    if (status) *status = 0;
    return -1;  /* Return error - not supported */
}

static inline pid_t wait(int *status) {
    if (status) *status = 0;
    return -1;
}

#endif /* _SYS_WAIT_H */
