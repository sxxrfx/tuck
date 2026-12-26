// Loaded into the real program. Counts every step that changes the disk inside $STEP_HOME, and at step $STEP_AT does $STEP_DO:
//   kill   ends the program before the step          half   writes half of the bytes, then ends it
//   full   this step and all later ones fail, as on a full disk; deleting still works
//   stop   pauses the program until SIGCONT
// Without STEP_AT it writes the names of all steps to $STEP_LOG.
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

static int count, ours[256];

static int in(const char *path) { const char *home = getenv("STEP_HOME"); return home && path && !strncmp(path, home, strlen(home)); }

/// 1 when the step has to fail.
static int step(const char *what, const char *path) {
    int now = ++count, at = getenv("STEP_AT") ? atoi(getenv("STEP_AT")) : 0;
    const char *how = getenv("STEP_DO"), *log = getenv("STEP_LOG");
    if (log) {
        char line[1200];
        int size = snprintf(line, sizeof line, "%d %s %s\n", now, what, path ? strrchr(path, '/') + 1 : ""), file = open(log, O_WRONLY | O_CREAT | O_APPEND, 0600);
        write(file, line, size);
        close(file);
    }
    if (!at || !how) return 0;
    if (now == at && !strcmp(how, "kill")) kill(getpid(), SIGKILL);
    if (now == at && !strcmp(how, "stop")) kill(getpid(), SIGSTOP);
    if (now >= at && !strcmp(how, "full") && strcmp(what, "unlink")) { errno = ENOSPC; return 1; }
    return 0;
}

static int my_open(const char *path, int flags, ...) {
    va_list more; va_start(more, flags); int mode = flags & O_CREAT ? va_arg(more, int) : 0; va_end(more);
    int changes = in(path) && flags & (O_CREAT | O_WRONLY | O_RDWR);
    if (changes && step("open", path)) return -1;
    int file = open(path, flags, mode);
    if (file >= 0 && file < 256) ours[file] = in(path);
    return file;
}
static ssize_t my_write(int file, const void *bytes, size_t size) {
    if (file < 3 || file > 255 || !ours[file]) return write(file, bytes, size);
    if (step("write", 0)) return -1;
    if (getenv("STEP_DO") && !strcmp(getenv("STEP_DO"), "half") && count == atoi(getenv("STEP_AT"))) { write(file, bytes, size / 2); kill(getpid(), SIGKILL); }
    return write(file, bytes, size);
}
static int my_fcntl(int file, int what, ...) {
    va_list more; va_start(more, what); void *arg = va_arg(more, void *); va_end(more);
    if ((what == F_FULLFSYNC || what == F_BARRIERFSYNC) && step("sync", 0)) return -1;
    return fcntl(file, what, arg);
}
static int my_rename(const char *from, const char *to) { return in(to) && step("rename", to) ? -1 : rename(from, to); }
static int my_renamex(const char *from, const char *to, unsigned flags) { return in(to) && step(flags & RENAME_SWAP ? "swap" : "rename", to) ? -1 : renamex_np(from, to, flags); }
static int my_unlink(const char *path) { return in(path) && step("unlink", path) ? -1 : unlink(path); }
static int my_mkdir(const char *path, mode_t mode) { return in(path) && step("mkdir", path) ? -1 : mkdir(path, mode); }
static int my_flock(int file, int how) { int answer = flock(file, how); if (!answer && how & LOCK_EX) step("locked", 0); return answer; }

#define INSTEAD(new, old) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } swap_##old = {(const void *)new, (const void *)old};
INSTEAD(my_open, open) INSTEAD(my_write, write) INSTEAD(my_fcntl, fcntl) INSTEAD(my_rename, rename)
INSTEAD(my_renamex, renamex_np) INSTEAD(my_unlink, unlink) INSTEAD(my_mkdir, mkdir) INSTEAD(my_flock, flock)
