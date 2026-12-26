// Put into Tuck by features.py: when it starts itself over, writes down whether its lock is free at that moment.
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/file.h>
#include <unistd.h>

static int over(const char *program, char *const *words) {
    char path[2000];
    snprintf(path, sizeof path, "%s/running", getenv("TUCK_TEST"));
    int lock = open(path, O_RDWR), last = 0;
    while (words[last + 1]) last++;
    FILE *out = fopen(getenv("OVER"), "a");
    fprintf(out, "%s %s\n", words[last], lock < 0 ? "none" : flock(lock, LOCK_EX | LOCK_NB) ? "held" : "free");
    fclose(out);
    if (lock >= 0) close(lock);
    return execv(program, words);
}
__attribute__((used, section("__DATA,__interpose"))) static const void *swap[] = {over, execv};
