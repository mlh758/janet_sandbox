/*
 * Stub spawn.h for WASI
 *
 * WASI doesn't support process spawning.
 * Janet's spawn code should be disabled via JANET_NO_PROCESSES and JANET_REDUCED_OS.
 */

#ifndef _SPAWN_H
#define _SPAWN_H

#include <sys/types.h>

/* Spawn file actions - opaque type */
typedef struct {
    int dummy;
} posix_spawn_file_actions_t;

/* Spawn attributes - opaque type */
typedef struct {
    int dummy;
} posix_spawnattr_t;

/* All spawn functions return error (not supported) */
static inline int posix_spawn(pid_t *pid, const char *path,
    const posix_spawn_file_actions_t *actions,
    const posix_spawnattr_t *attrp,
    char *const argv[], char *const envp[]) {
    (void)pid; (void)path; (void)actions; (void)attrp; (void)argv; (void)envp;
    return -1;
}

static inline int posix_spawnp(pid_t *pid, const char *file,
    const posix_spawn_file_actions_t *actions,
    const posix_spawnattr_t *attrp,
    char *const argv[], char *const envp[]) {
    (void)pid; (void)file; (void)actions; (void)attrp; (void)argv; (void)envp;
    return -1;
}

static inline int posix_spawn_file_actions_init(posix_spawn_file_actions_t *actions) {
    (void)actions;
    return 0;
}

static inline int posix_spawn_file_actions_destroy(posix_spawn_file_actions_t *actions) {
    (void)actions;
    return 0;
}

static inline int posix_spawn_file_actions_adddup2(posix_spawn_file_actions_t *actions,
    int fd, int newfd) {
    (void)actions; (void)fd; (void)newfd;
    return 0;
}

static inline int posix_spawn_file_actions_addclose(posix_spawn_file_actions_t *actions, int fd) {
    (void)actions; (void)fd;
    return 0;
}

static inline int posix_spawnattr_init(posix_spawnattr_t *attr) {
    (void)attr;
    return 0;
}

static inline int posix_spawnattr_destroy(posix_spawnattr_t *attr) {
    (void)attr;
    return 0;
}

#endif /* _SPAWN_H */
