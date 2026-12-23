/* SPDX-License-Identifier: MPL-2.0 */
/* Functions the unit's glibc 2.15 declares and does not export: a program
   links them statically. They only pass the call on to what it exports. */
#define _GNU_SOURCE 1
#include <pthread.h>
#include <stdlib.h>
#include <sys/stat.h>

extern void *__dso_handle __attribute__((visibility("hidden")));
extern int __cxa_atexit(void (*fn)(void *), void *arg, void *dso);
extern int __register_atfork(void (*prepare)(void), void (*parent)(void), void (*child)(void), void *dso);
extern void __stack_chk_fail(void) __attribute__((noreturn));

int atexit(void (*fn)(void)) {
    return __cxa_atexit((void (*)(void *))(void *)fn, 0, &__dso_handle);
}

int pthread_atfork(void (*prepare)(void), void (*parent)(void), void (*child)(void)) {
    return __register_atfork(prepare, parent, child, &__dso_handle);
}

int stat(const char *path, struct stat *out) {
    return __xstat(_STAT_VER, path, out);
}
int fstat(int fd, struct stat *out) {
    return __fxstat(_STAT_VER, fd, out);
}
int lstat(const char *path, struct stat *out) {
    return __lxstat(_STAT_VER, path, out);
}
int fstatat(int fd, const char *path, struct stat *out, int flags) {
    return __fxstatat(_STAT_VER, fd, path, out, flags);
}
int stat64(const char *path, struct stat64 *out) {
    return __xstat64(_STAT_VER, path, out);
}
int fstat64(int fd, struct stat64 *out) {
    return __fxstat64(_STAT_VER, fd, out);
}
int lstat64(const char *path, struct stat64 *out) {
    return __lxstat64(_STAT_VER, path, out);
}
int fstatat64(int fd, const char *path, struct stat64 *out, int flags) {
    return __fxstatat64(_STAT_VER, fd, path, out, flags);
}
int mknod(const char *path, mode_t mode, dev_t dev) {
    return __xmknod(_MKNOD_VER, path, mode, &dev);
}
int mknodat(int fd, const char *path, mode_t mode, dev_t dev) {
    return __xmknodat(_MKNOD_VER, fd, path, mode, &dev);
}

__attribute__((visibility("hidden"), noreturn)) void __stack_chk_fail_local(void) {
    __stack_chk_fail();
}
