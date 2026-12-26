// Loaded into the old Tuck or the new one: writes to $READY when the program first waits for something to do.
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/time.h>
static void waits(CFRunLoopObserverRef o, CFRunLoopActivity a, void *i) {
    struct timeval t; gettimeofday(&t, 0);
    FILE *f = fopen(getenv("READY"), "w"); fprintf(f, "%.3f\n", t.tv_sec * 1e3 + t.tv_usec / 1e3); fclose(f);
}
__attribute__((constructor)) static void start(void) {
    CFRunLoopAddObserver(CFRunLoopGetMain(), CFRunLoopObserverCreate(0, kCFRunLoopBeforeWaiting, false, 0, waits, 0), kCFRunLoopCommonModes);
}
