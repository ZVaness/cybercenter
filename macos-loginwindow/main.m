#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
#import <CoreGraphics/CoreGraphics.h>
#import <os/log.h>
#import <unistd.h>

static BOOL sessionAllowsBackground(NSDictionary *session, uid_t uid, NSString *lastUser, NSString *target) {
    NSNumber *sessionUID = session[(__bridge NSString *)kCGSessionUserIDKey];
    NSNumber *console = session[(__bridge NSString *)kCGSessionOnConsoleKey];
    NSNumber *loginDone = session[(__bridge NSString *)kCGSessionLoginDoneKey];
    return uid == 0 && [sessionUID isKindOfClass:NSNumber.class] && sessionUID.unsignedIntValue == 0 &&
        [console isKindOfClass:NSNumber.class] && console.boolValue &&
        [loginDone isKindOfClass:NSNumber.class] && !loginDone.boolValue && [lastUser isEqual:target];
}

// A real renderer in the system LoginWindow session. It draws no clock,
// password field or other authentication UI, and accepts no input.
@interface BackgroundWindow : NSWindow
@end
@implementation BackgroundWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface LoginBackground : NSObject <NSApplicationDelegate>
@property NSMutableArray<NSWindow *> *windows;
@property Class saverClass;
@property NSTimer *timer;
@property NSDictionary *configuration;
@end

@implementation LoginBackground
- (BOOL)eligible {
    NSDictionary *session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
    NSDictionary *login = [NSDictionary dictionaryWithContentsOfFile:@"/Library/Preferences/com.apple.loginwindow.plist"];
    return sessionAllowsBackground(session, getuid(), login[@"lastUserName"], self.configuration[@"TargetAccount"]);
}
- (void)hide {
    for (NSWindow *window in self.windows) {
        [(ScreenSaverView *)window.contentView stopAnimation];
        [window orderOut:nil];
    }
    [self.windows removeAllObjects];
}
- (void)reconcile {
    if (![self eligible]) { if (self.windows.count) [self hide]; return; }
    if (self.windows.count == NSScreen.screens.count) return;
    [self hide];
    for (NSScreen *screen in NSScreen.screens) {
        NSWindow *window = [[BackgroundWindow alloc] initWithContentRect:screen.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.canBecomeVisibleWithoutLogin = YES;
        window.ignoresMouseEvents = YES;
        window.hidesOnDeactivate = NO;
        window.canHide = NO;
        window.hasShadow = NO;
        // Above desktop wallpaper, below ordinary/system sign-in windows.
        window.level = NSNormalWindowLevel - 1;
        window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
        ScreenSaverView *view = [[self.saverClass alloc] initWithFrame:NSMakeRect(0, 0, screen.frame.size.width, screen.frame.size.height) isPreview:NO];
        if (!view) { os_log_error(OS_LOG_DEFAULT, "Cybercenter prelogin renderer initialization failed"); continue; }
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        window.contentView = view;
        [self.windows addObject:window];
        [view startAnimation];
        [window orderFrontRegardless];
    }
    os_log(OS_LOG_DEFAULT, "Cybercenter live prelogin background windows ordered below native sign-in UI");
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.windows = [NSMutableArray array];
    [self reconcile];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(reconcile) userInfo:nil repeats:YES];
}
- (void)applicationWillTerminate:(NSNotification *)notification { [self hide]; }
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL check = argc == 2 && strcmp(argv[1], "--check") == 0;
        if (!check && getuid() != 0) { fprintf(stderr, "Run only as a system LoginWindow agent; use --check for a nonprivileged renderer test.\n"); return 78; }
        NSString *resources = NSBundle.mainBundle.resourcePath;
        NSDictionary *configuration = [NSDictionary dictionaryWithContentsOfFile:[resources stringByAppendingPathComponent:@"Configuration.plist"]];
        if (![configuration[@"TargetAccount"] isKindOfClass:NSString.class] || ![configuration[@"TelemetryHome"] hasPrefix:@"/Users/"]) return 78;
        setenv("CYBERCENTER_PRELOGIN", "1", 1);
        setenv("CYBERCENTER_TELEMETRY_HOME", [configuration[@"TelemetryHome"] fileSystemRepresentation], 1);
        if (check) setenv("CYBERCENTER_PREVIEW_LOCK", "1", 1);
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSBundle *saver = [NSBundle bundleWithPath:[NSBundle.mainBundle.builtInPlugInsPath stringByAppendingPathComponent:@"Cybercenter.saver"]];
        NSError *error = nil;
        if (![saver loadAndReturnError:&error] || ![saver.principalClass isSubclassOfClass:ScreenSaverView.class]) {
            fprintf(stderr, "Cannot load bundled renderer: %s\n", error.localizedDescription.UTF8String); return 1;
        }
        if (check) {
            NSDictionary *session = @{(__bridge NSString *)kCGSessionUserIDKey:@0, (__bridge NSString *)kCGSessionOnConsoleKey:@YES, (__bridge NSString *)kCGSessionLoginDoneKey:@NO};
            if (!sessionAllowsBackground(session, 0, @"target", @"target") ||
                sessionAllowsBackground(session, 501, @"target", @"target") ||
                sessionAllowsBackground(session, 0, @"other", @"target") ||
                sessionAllowsBackground(nil, 0, @"target", @"target")) return 1;
            for (NSString *key in session) {
                NSMutableDictionary *unknown = [session mutableCopy];
                [unknown removeObjectForKey:key];
                if (sessionAllowsBackground(unknown, 0, @"target", @"target")) return 1;
            }
            NSMutableDictionary *unlocked = [session mutableCopy];
            unlocked[(__bridge NSString *)kCGSessionLoginDoneKey] = @YES;
            if (sessionAllowsBackground(unlocked, 0, @"target", @"target")) return 1;
            puts("PASS system LoginWindow scope; reject user, unknown, unlocked and other-account states");
            ScreenSaverView *view = [[saver.principalClass alloc] initWithFrame:NSMakeRect(0, 0, 1920, 1080) isPreview:YES];
            if (!view) return 1;
            [view startAnimation];
            for (int i = 0; i < 15; i++) {
                [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0 / 15.0]];
                [view animateOneFrame];
            }
            [view stopAnimation];
            puts("PASS bundled live renderer initialization, animation and cleanup; no system window displayed");
            return 0;
        }
        LoginBackground *delegate = [LoginBackground new];
        delegate.saverClass = saver.principalClass;
        delegate.configuration = configuration;
        NSApp.delegate = delegate;
        [NSApp run];
    }
    return 0;
}
