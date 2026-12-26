// Small things that drive.py needs to know from macOS.
//   locked                     1 or 0, and for how many seconds nobody touched the Mac
//   use PID                    memory in KB, processor time in ms, wake-ups by timers, wake-ups by interrupts
//   born PID                   when it started, in ms since 1970
//   board NAME [TEXT [private]]  what a named clipboard holds, or put a text on it
//   post CODE FLAGS TIMES [count]  a real key press for the whole Mac; count: a shortcut, prints how many macOS passed on
//   quick MS CODE              F14 and a while later a key, all with ⌃⌥⇧⌘ held; prints 1 if macOS passed F14 on
//   windows PID                its windows on the screen: x y width height layer number
//   seen PID SECONDS           waits for a window on the screen, prints when it came
//   flip PID WHAT SECONDS      sends WHAT to probe.m, prints when a window came or went
//   changed NAME WHAT SECONDS  sends WHAT to probe.m, prints when the clipboard changed
//   press PID CODE FLAGS SECONDS  a real key press; prints when it was sent and when a window came or went
//   copied NAME COUNT SECONDS  waits until a clipboard changed after COUNT, prints when
//   count NAME                 how often a clipboard changed
//   front                      the app in front
//   ax PID [NAME [bar]]        what VoiceOver finds; with a name, presses it, or only the one in the menu bar
//   focus                      the process that has the keyboard
//   hold CODE FLAGS            keeps a shortcut for itself until it is killed
//   layouts                    the keyboard layouts that come with macOS
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <notify.h>
#include <sys/time.h>

static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec * 1e3 + t.tv_usec / 1e3; }
static NSArray *windows(int pid) {
    NSMutableArray *mine = [NSMutableArray new];
    for (NSDictionary *w in CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, 0))) if ([w[@"kCGWindowOwnerPID"] intValue] == pid) [mine addObject:w];
    return mine;
}
static BOOL isOpen(int pid) { @autoreleasepool { for (NSDictionary *w in windows(pid)) if ([w[@"kCGWindowBounds"][@"Width"] intValue] > 200) return YES; return NO; } }
static id value(AXUIElementRef e, CFStringRef name) { CFTypeRef v = 0; AXUIElementCopyAttributeValue(e, name, &v); return CFBridgingRelease(v); }
static BOOL walk(AXUIElementRef e, NSString *press, int depth) {
    id label = value(e, CFSTR("AXDescription")), title = value(e, CFSTR("AXTitle")), said = value(e, CFSTR("AXValue"));
    NSString *name = [label length] ? label : [title length] ? title : [said isKindOfClass:NSString.class] ? said : @"";
    if (!press) printf("%*s%s “%s” %s\n", depth * 2, "", [value(e, CFSTR("AXRole")) UTF8String], name.UTF8String, [said isKindOfClass:NSNumber.class] ? [[said description] UTF8String] : "");
    else if ([name isEqual:press] && ![value(e, CFSTR("AXRole")) isEqual:@"AXStaticText"]) { printf("%d\n", AXUIElementPerformAction(e, kAXPressAction)); return YES; }
    for (id child in value(e, CFSTR("AXChildren"))) if (walk((__bridge AXUIElementRef)child, press, depth + 1)) return YES;
    return NO;
}

// macOS loses some posted presses on a busy Mac. So the tool listens to its own shortcut too, and says how many came.
static int came;
static OSStatus hear(EventHandlerCallRef next, EventRef e, void *x) { came++; return noErr; }
static void hearAlso(int code, unsigned long flags) {
    static EventTypeSpec kind = {kEventClassKeyboard, kEventHotKeyPressed}; EventHotKeyRef key; EventHotKeyID name = {'test', 1};
    InstallEventHandler(GetEventDispatcherTarget(), hear, 1, &kind, 0, 0);
    RegisterEventHotKey(code, (flags & 0x100000 ? cmdKey : 0) | (flags & 0x20000 ? shiftKey : 0) | (flags & 0x80000 ? optionKey : 0) | (flags & 0x40000 ? controlKey : 0), name, GetEventDispatcherTarget(), 0, &key);
}
static void rest(double ms, int enough) {
    for (double end = now() + ms; now() < end && came < enough;) { EventRef e; if (ReceiveNextEvent(0, 0, (end - now()) / 1e3, true, &e) == noErr) { SendEventToEventTarget(e, GetEventDispatcherTarget()); ReleaseEvent(e); } }
}

static int keyboard;
static CGEventRef went(CGEventTapProxy p, CGEventType t, CGEventRef e, void *x) {
    if (CGEventGetIntegerValueField(e, kCGKeyboardEventKeycode) == 113) { keyboard = (int)CGEventGetIntegerValueField(e, kCGEventTargetUnixProcessID); CFRunLoopStop(CFRunLoopGetMain()); }
    return e;
}

int main(int n, char **v) { @autoreleasepool {
    NSString *what = @(v[1]);
    int pid = n > 2 ? atoi(v[2]) : 0;
    if ([what isEqual:@"locked"]) {
        NSDictionary *s = CFBridgingRelease(CGSessionCopyCurrentDictionary());
        printf("%d %d\n", [s[@"CGSSessionScreenIsLocked"] intValue], (int)CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateHIDSystemState, kCGAnyInputEventType));
    } else if ([what isEqual:@"use"]) {
        struct rusage_info_v4 r; proc_pid_rusage(pid, RUSAGE_INFO_V4, (void *)&r);
        mach_timebase_info_data_t t; mach_timebase_info(&t);
        printf("%lld %.3f %lld %lld\n", r.ri_phys_footprint / 1024, (r.ri_user_time + r.ri_system_time) * (double)t.numer / t.denom / 1e6, r.ri_pkg_idle_wkups, r.ri_interrupt_wkups);
    } else if ([what isEqual:@"born"]) {
        struct proc_bsdinfo b; proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &b, sizeof b);
        printf("%.3f\n", b.pbi_start_tvsec * 1e3 + b.pbi_start_tvusec / 1e3);
    } else if ([what isEqual:@"board"] || [what isEqual:@"count"] || [what isEqual:@"copied"]) {
        NSPasteboard *b = [NSPasteboard pasteboardWithName:@(v[2])];
        if ([what isEqual:@"count"]) printf("%ld\n", b.changeCount);
        else if ([what isEqual:@"copied"]) { double end = now() + atof(v[4]) * 1e3; while (b.changeCount <= atol(v[3]) || ![b stringForType:NSPasteboardTypeString]) if (now() > end) return 1; printf("%.3f\n", now()); }
        else if (n > 3) { [b clearContents]; [b setString:@(v[3]) forType:NSPasteboardTypeString]; if (n > 4) [b setString:@"" forType:@"org.nspasteboard.ConcealedType"]; }
        else { NSData *j = [NSJSONSerialization dataWithJSONObject:@{@"types": b.types ?: @[], @"text": [b stringForType:NSPasteboardTypeString] ?: @""} options:0 error:0]; fwrite(j.bytes, 1, j.length, stdout); }
    } else if ([what isEqual:@"post"]) {
        CGEventSourceRef s = CGEventSourceCreate(kCGEventSourceStatePrivate);
        int times = n > 4 ? atoi(v[4]) : 1; BOOL counts = n > 5;
        if (counts) hearAlso(pid, strtoul(v[3], 0, 16));
        for (int i = 0; i < times; i++) for (int down = 1; down >= 0; down--) {
            CGEventRef e = CGEventCreateKeyboardEvent(s, pid, down); CGEventSetFlags(e, strtoul(v[3], 0, 16));
            if (down) printf("%.3f\n", now());
            CGEventPost(kCGHIDEventTap, e);
            usleep(20000);
        }
        fflush(stdout);
        if (counts) { rest(1000, times); printf("%d\n", came); } else usleep(250000); // A press is lost when the program that posted it ends at once.
    } else if ([what isEqual:@"quick"]) {
        CGEventSourceRef s = CGEventSourceCreate(kCGEventSourceStatePrivate);
        int keys[] = {107, atoi(v[3])};
        hearAlso(107, 0x9e0000);
        for (int i = 0; i < 4; i++) {
            CGEventRef e = CGEventCreateKeyboardEvent(s, keys[i % 2], i < 2); CGEventSetFlags(e, i % 2 ? 0x1e0000 : 0x9e0000);
            CGEventPost(kCGHIDEventTap, e);
            usleep(i ? 20000 : pid * 1000);
        }
        rest(1000, 1); usleep(100000); printf("%d\n", came);
    } else if ([what isEqual:@"windows"]) {
        for (NSDictionary *w in windows(pid)) printf("%d %d %d %d %d %d\n", [w[@"kCGWindowBounds"][@"X"] intValue], [w[@"kCGWindowBounds"][@"Y"] intValue], [w[@"kCGWindowBounds"][@"Width"] intValue], [w[@"kCGWindowBounds"][@"Height"] intValue], [w[@"kCGWindowLayer"] intValue], [w[@"kCGWindowNumber"] intValue]);
    } else if ([what isEqual:@"seen"]) {
        double end = now() + atof(v[3]) * 1e3;
        while (1) { @autoreleasepool { for (NSDictionary *w in windows(pid)) if ([w[@"kCGWindowBounds"][@"Width"] intValue] > 300) { printf("%.3f\n", now()); return 0; } } if (now() > end) return 1; usleep(200); }
    } else if ([what isEqual:@"flip"]) {
        BOOL was = isOpen(pid); double end = now() + atof(v[4]) * 1e3; notify_post(v[3]);
        while (isOpen(pid) == was) if (now() > end) return 1;
        printf("%.3f\n", now());
    } else if ([what isEqual:@"changed"]) {
        NSPasteboard *b = [NSPasteboard pasteboardWithName:@(v[2])]; NSInteger was = b.changeCount; double end = now() + atof(v[4]) * 1e3; notify_post(v[3]);
        while (b.changeCount == was) if (now() > end) return 1;
        printf("%.3f\n", now());
    } else if ([what isEqual:@"press"]) {
        CGEventSourceRef s = CGEventSourceCreate(kCGEventSourceStatePrivate); CGEventRef e[2];
        for (int i = 0; i < 2; i++) { e[i] = CGEventCreateKeyboardEvent(s, atoi(v[3]), !i); CGEventSetFlags(e[i], strtoul(v[4], 0, 16)); }
        BOOL was = isOpen(pid); double end = now() + atof(v[5]) * 1e3, sent = now(); CGEventPost(kCGHIDEventTap, e[0]);
        while (isOpen(pid) == was && now() < end);
        double seen = now(); CGEventPost(kCGHIDEventTap, e[1]); usleep(20000);
        if (seen >= end) return 1;
        printf("%.3f %.3f\n", sent, seen);
    } else if ([what isEqual:@"front"]) {
        printf("%s\n", NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.UTF8String);
    } else if ([what isEqual:@"ax"]) {
        if (!AXIsProcessTrusted()) { printf("not allowed\n"); return 2; }
        AXUIElementRef app = AXUIElementCreateApplication(pid);
        NSMutableArray *all = [NSMutableArray arrayWithArray:value(app, CFSTR("AXWindows")) ?: @[]];
        id bar = value(app, CFSTR("AXExtrasMenuBar"));
        if (n > 4) [all removeAllObjects]; // The panel is called Tuck too.
        if (bar) [all addObject:bar];
        for (id w in all) if (walk((__bridge AXUIElementRef)w, n > 3 ? @(v[3]) : nil, 0)) return 0;
        return n > 3;
    } else if ([what isEqual:@"focus"]) {
        // Sends ⌃⌥⇧⌘F15, which does nothing anywhere, and reads from it to which process macOS gave it. Accessibility can't say it for every app.
        CFMachPortRef tap = CGEventTapCreate(kCGAnnotatedSessionEventTap, kCGTailAppendEventTap, kCGEventTapOptionListenOnly, CGEventMaskBit(kCGEventKeyDown), went, 0);
        if (!tap) { printf("not allowed\n"); return 2; }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(0, tap, 0), kCFRunLoopCommonModes);
        CGEventSourceRef s = CGEventSourceCreate(kCGEventSourceStatePrivate);
        for (int down = 1; down >= 0; down--) { CGEventRef e = CGEventCreateKeyboardEvent(s, 113, down); CGEventSetFlags(e, 0x9e0000); CGEventPost(kCGHIDEventTap, e); }
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1, false);
        printf("%d\n", keyboard);
    } else if ([what isEqual:@"hold"]) {
        UInt32 f = strtoul(v[3], 0, 16), held = (f & 0x100000 ? cmdKey : 0) | (f & 0x20000 ? shiftKey : 0) | (f & 0x80000 ? optionKey : 0) | (f & 0x40000 ? controlKey : 0);
        EventHotKeyRef key; EventHotKeyID id = {'hold', 1};
        printf("%d\n", RegisterEventHotKey(pid, held, id, GetApplicationEventTarget(), kEventHotKeyExclusive, &key)); fflush(stdout);
        sleep(60);
    } else if ([what isEqual:@"layouts"]) {
        for (id s in CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)@{(__bridge id)kTISPropertyInputSourceType: (__bridge id)kTISTypeKeyboardLayout}, true))) printf("%s\n", [(__bridge NSString *)TISGetInputSourceProperty((__bridge TISInputSourceRef)s, kTISPropertyInputSourceID) UTF8String]);
    }
    return 0;
} }
