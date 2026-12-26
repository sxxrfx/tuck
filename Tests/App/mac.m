// Small things that the app's tests and measure.py need from macOS. With "-" it stays, reads its words from the input as lines of JSON, and ends each answer with a line of its own.
//   paint PNG RECT…            for each "x,y,w,h" of a picture: its most common colour, and how much of it has another one in percent; for "x,y,w,h,RRGGBB" how much has that colour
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
//   focus [CODE]               the process that has the keyboard; with a key, the one that gets it with ⌃⌥⇧⌘ held, or 0 if a shortcut took it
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
static UInt32 held(UInt32 f) { return (f & 0x100000 ? cmdKey : 0) | (f & 0x20000 ? shiftKey : 0) | (f & 0x80000 ? optionKey : 0) | (f & 0x40000 ? controlKey : 0); }
static int came;
static EventHotKeyRef heard;
static OSStatus hear(EventHandlerCallRef next, EventRef e, void *x) { came++; return noErr; }
static void hearAlso(int code, unsigned long flags) {
    static EventTypeSpec kind = {kEventClassKeyboard, kEventHotKeyPressed}; static EventHandlerRef ear; EventHotKeyID name = {'test', 1};
    if (!ear) InstallEventHandler(GetEventDispatcherTarget(), hear, 1, &kind, 0, &ear);
    if (heard) UnregisterEventHotKey(heard);
    came = 0;
    RegisterEventHotKey(code, held((UInt32)flags), name, GetEventDispatcherTarget(), 0, &heard);
}
static void rest(double ms, int enough) {
    for (double end = now() + ms; now() < end && came < enough;) { EventRef e; if (ReceiveNextEvent(0, 0, (end - now()) / 1e3, true, &e) == noErr) { SendEventToEventTarget(e, GetEventDispatcherTarget()); ReleaseEvent(e); } }
}

static int keyboard, sent;
static CGEventRef went(CGEventTapProxy p, CGEventType t, CGEventRef e, void *x) {
    if (CGEventGetIntegerValueField(e, kCGKeyboardEventKeycode) == sent) { keyboard = (int)CGEventGetIntegerValueField(e, kCGEventTargetUnixProcessID); CFRunLoopStop(CFRunLoopGetMain()); }
    return e;
}

static void paint(NSBitmapImageRep *all, const char *where) {
    int x, y, w, h, scale = (int)all.pixelsWide / 640; char want[8] = "";
    sscanf(where, "%d,%d,%d,%d,%6s", &x, &y, &w, &h, want);
    static int count[1 << 15]; memset(count, 0, sizeof count);
    long wanted = strtol(want, 0, 16); int near = 0, total = 0, most = 0, last = 0;
    for (int j = y * scale; j < (y + h) * scale; j++) for (int i = x * scale; i < (x + w) * scale; i++, total++) {
        unsigned char *p = all.bitmapData + j * all.bytesPerRow + i * all.samplesPerPixel;
        near += abs(p[0] - (int)(wanted >> 16)) + abs(p[1] - (int)(wanted >> 8 & 255)) + abs(p[2] - (int)(wanted & 255)) < 24;
        int sort = p[0] >> 3 << 10 | p[1] >> 3 << 5 | p[2] >> 3;
        if (++count[sort] > count[most]) { most = sort; last = p[0] << 16 | p[1] << 8 | p[2]; }
    }
    if (want[0]) printf("%.2f\n", near * 100.0 / total); else printf("%06x %.2f\n", last, 100 - count[most] * 100.0 / total);
}

static int once(int n, char **v) { @autoreleasepool {
    NSString *what = @(v[1]);
    int pid = n > 2 ? atoi(v[2]) : 0;
    if ([what isEqual:@"paint"]) {
        NSBitmapImageRep *file = [NSBitmapImageRep imageRepWithContentsOfFile:@(v[2])];
        NSBitmapImageRep *all = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:0 pixelsWide:file.pixelsWide pixelsHigh:file.pixelsHigh bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        all = [all bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:all];
        [file drawInRect:NSMakeRect(0, 0, file.pixelsWide, file.pixelsHigh)];
        [NSGraphicsContext.currentContext flushGraphics];
        for (int i = 3; i < n; i++) paint(all, v[i]);
    } else if ([what isEqual:@"locked"]) {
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
        else if (n > 3) { [b clearContents]; if (v[3][0]) [b setString:@(v[3]) forType:NSPasteboardTypeString]; if (n > 4) [b setString:@"" forType:@"org.nspasteboard.ConcealedType"]; }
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
        sent = n > 2 ? pid : 113; keyboard = 0;
        CFMachPortRef tap = CGEventTapCreate(kCGAnnotatedSessionEventTap, kCGTailAppendEventTap, kCGEventTapOptionListenOnly, CGEventMaskBit(kCGEventKeyDown), went, 0);
        if (!tap) { printf("not allowed\n"); return 2; }
        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(0, tap, 0);
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CGEventSourceRef s = CGEventSourceCreate(kCGEventSourceStatePrivate);
        for (int down = 1; down >= 0; down--) { CGEventRef e = CGEventCreateKeyboardEvent(s, sent, down); CGEventSetFlags(e, n > 2 ? 0x1e0000 : 0x9e0000); CGEventPost(kCGHIDEventTap, e); }
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, n > 2 ? .2 : 1, false);
        CFMachPortInvalidate(tap); CFRelease(source); CFRelease(tap);
        printf("%d\n", keyboard);
    } else if ([what isEqual:@"hold"]) {
        EventHotKeyRef key; EventHotKeyID id = {'hold', 1};
        printf("%d\n", RegisterEventHotKey(pid, held((UInt32)strtoul(v[3], 0, 16)), id, GetApplicationEventTarget(), kEventHotKeyExclusive, &key)); fflush(stdout);
        sleep(60);
    } else if ([what isEqual:@"layouts"]) {
        for (id s in CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)@{(__bridge id)kTISPropertyInputSourceType: (__bridge id)kTISTypeKeyboardLayout}, true))) printf("%s\n", [(__bridge NSString *)TISGetInputSourceProperty((__bridge TISInputSourceRef)s, kTISPropertyInputSourceID) UTF8String]);
    }
    return 0;
} }

int main(int n, char **v) {
    if (strcmp(v[1], "-")) return once(n, v);
    char *line = 0; size_t room = 0; ssize_t got;
    while ((got = getline(&line, &room, stdin)) > 0) @autoreleasepool {
        NSArray *words = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:line length:got] options:0 error:0];
        char *all[words.count + 1]; int count = 1;
        for (NSString *word in words) all[count++] = (char *)word.UTF8String;
        printf("\n\1%d\n", once(count, all)); fflush(stdout);
    }
    return 0;
}
