#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
#include <sys/resource.h>

// Load the actual built bundle, not a second copy of the Swift implementation.
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 3 && argc != 4) { fprintf(stderr, "usage: smoke bundle.saver output.png [--lock]\n"); return 2; }
        if (argc == 4 && strcmp(argv[3], "--lock") == 0) { setenv("CYBERCENTER_PREVIEW_LOCK", "1", 1); }
        [NSApplication sharedApplication];
        NSError *error = nil;
        NSBundle *bundle = [NSBundle bundleWithPath:@(argv[1])];
        if (![bundle loadAndReturnError:&error]) { NSLog(@"Bundle load failed: %@", error); return 1; }
        Class cls = bundle.principalClass;
        if (![cls isSubclassOfClass:ScreenSaverView.class]) { NSLog(@"Invalid principal class"); return 1; }
        NSRect frame = NSMakeRect(0, 0, 1920, 1080);
        ScreenSaverView *view = [[cls alloc] initWithFrame:frame isPreview:YES];
        if (!view) { NSLog(@"Initialization failed"); return 1; }
        [view startAnimation];
        CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        for (int i = 0; i < 35; i++) {
            @autoreleasepool {
                [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0 / 15.0]];
                [view animateOneFrame];
            }
        }
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
            pixelsWide:1920 pixelsHigh:1080 bitsPerSample:8 samplesPerPixel:4
            hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
        [view drawRect:frame];
        [NSGraphicsContext restoreGraphicsState];
        if (argc == 4 && strcmp(argv[3], "--lock") == 0) {
            double spread = 0; NSUInteger samples = 0;
            for (NSInteger y = 100; y < 980; y += 16) {
                for (NSInteger x = 740; x < 1180; x += 16) {
                    NSColor *c = [[rep colorAtX:x y:y] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
                    double lo = MIN(c.redComponent, MIN(c.greenComponent, c.blueComponent));
                    double hi = MAX(c.redComponent, MAX(c.greenComponent, c.blueComponent));
                    spread += hi - lo; samples++;
                }
            }
            double average = spread / MAX(samples, 1);
            printf("Locked center mean RGB channel spread: %.5f\n", average);
            if (average > 0.02) { NSLog(@"Locked center did not desaturate"); return 1; }
        }
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (![png writeToFile:@(argv[2]) atomically:YES]) { NSLog(@"PNG write failed"); return 1; }
        [view stopAnimation];
        // Exercise resize, stop/start and a tiny settings preview.
        view.frame = NSMakeRect(0, 0, 320, 180);
        [view startAnimation];
        [view animateOneFrame];
        [view stopAnimation];
        struct rusage usage; getrusage(RUSAGE_SELF, &usage);
        printf("PASS actual bundle load, 35 live frames, PNG, restart and resize; %.2fs; peak RSS %.1f MiB\n",
            CFAbsoluteTimeGetCurrent() - start, usage.ru_maxrss / 1048576.0);
    }
    return 0;
}
