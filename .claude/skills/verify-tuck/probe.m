// Loaded into the old Tuck or the new one: presses the pocket, a text's key or Esc from inside when told to, and writes to $PROBE when it did.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import <sys/time.h>
static NSStatusItem *item; static FILE *out;
static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec * 1e3 + t.tv_usec / 1e3; }
static void say(const char *w, double t) { fprintf(out, "%s %.3f\n", w, t); fflush(out); }
static NSPanel *panel(void) { for (NSWindow *w in NSApp.windows) if ([w isKindOfClass:NSPanel.class] && [w.title isEqual:@"Tuck"]) return (NSPanel *)w; return nil; }
static void key(unsigned short code, NSString *c) {
    NSPanel *p = panel();
    [p sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:p.windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code]];
}
static void told(CFNotificationCenterRef c, void *o, CFNotificationName n, const void *x, CFDictionaryRef d) {
    NSString *w = (__bridge NSString *)n; BOOL isNew = [panel() respondsToSelector:@selector(pressPocket)];
    if ([w hasSuffix:@".open"]) {
        double t = now();
        if (isNew) [panel() performSelector:@selector(pressPocket)]; else [NSApp sendAction:item.button.action to:item.button.target from:item.button];
        say("open", t);
    }
    if ([w hasSuffix:@".copy"]) {
        if (!isNew) key(125, @"\uF701"); // The old one needs a row first.
        double t = now(); if (isNew) key(21, @"4"); else key(36, @"\r"); say("copy", t);
    }
    if ([w hasSuffix:@".close"]) key(53, @"\e");
}
__attribute__((constructor)) static void start(void) {
    out = fopen(getenv("PROBE"), "a");
    Method m = class_getInstanceMethod(NSStatusBar.class, @selector(statusItemWithLength:)); NSStatusItem *(*was)(id, SEL, CGFloat) = (void *)method_getImplementation(m);
    method_setImplementation(m, imp_implementationWithBlock(^(id me, CGFloat l) { return item = was(me, @selector(statusItemWithLength:), l); }));
    if (getenv("TUCK_DEMO_DIR")) { // The old one can't hide by itself.
        Method l = class_getInstanceMethod(NSPanel.class, @selector(setLevel:)); void (*set)(id, SEL, NSInteger) = (void *)method_getImplementation(l);
        method_setImplementation(l, imp_implementationWithBlock(^(id me, NSInteger x) { set(me, @selector(setLevel:), kCGDesktopIconWindowLevel); }));
    }
    for (NSString *w in @[@"open", @"copy", @"close"]) CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), 0, told, (__bridge CFStringRef)[NSString stringWithFormat:@"tuck.%s.%@", getenv("PROBE_NAME"), w], 0, CFNotificationSuspensionBehaviorDeliverImmediately);
}
