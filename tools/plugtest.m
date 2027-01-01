// Loads one Audio Unit effect, runs audio through it and makes its window view (never shown).
// Usage: plugtest list | plugtest "part of name"
#import "../Sources/Plugin.h"
#import <AVFoundation/AVFoundation.h>
int main(int c, char **v) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    NSArray *all = [AVAudioUnitComponentManager.sharedAudioUnitComponentManager componentsPassingTest:^BOOL(AVAudioUnitComponent *x, BOOL *s) {
        UInt32 t = x.audioComponentDescription.componentType; return t == kAudioUnitType_Effect || t == kAudioUnitType_MusicEffect; }];
    NSString *q = @(v[1]);
    for (AVAudioUnitComponent *x in all) {
        BOOL arm = [x.availableArchitectures containsObject:@(NSBundleExecutableArchitectureARM64)];
        if ([q isEqual:@"list"]) { printf("%s%s | %s\n", arm ? "" : "[Intel] ", x.name.UTF8String, x.manufacturerName.UTF8String); continue; }
        if (![x.name localizedCaseInsensitiveContainsString:q]) continue;
        AudioComponentDescription d = x.audioComponentDescription;
        [Plugin loadType:d.componentType subtype:d.componentSubType manufacturer:d.componentManufacturer completion:^(Plugin *p, NSString *e) {
            if (!p) { printf("%s: LOAD FAILED %s\n", x.name.UTF8String, e.UTF8String); exit(1); }
            if (![p prepareAtRate:48000]) { printf("%s: PREPARE FAILED\n", x.name.UTF8String); exit(1); }
            NSData *s = [p state]; if (s) [p setState:s];
            static float l[64], r[64]; double in = 0, out = 0, worst = 0, ph = 0;
            for (int b = 0; b < 1500; b++) {
                for (int i = 0; i < 64; i++) { l[i] = r[i] = 0.1f * sin(ph); ph += 2 * M_PI * 220 / 48000; in += l[i] * l[i]; }
                CFTimeInterval t = CACurrentMediaTime(); plug_render([p rt], l, r, 64, b * 64.0); t = CACurrentMediaTime() - t;
                if (b > 200 && t > worst) worst = t;
                for (int i = 0; i < 64; i++) out += l[i] * l[i];
            }
            [p makeView:^(NSView *view, NSViewController *vc) {
                printf("%s: ok %din/%dout, level change %+.1f dB, slowest block %.2f of 1.33 ms, latency %.1f ms, state %lu KB, window %.0fx%.0f\n", x.name.UTF8String, [p rt]->ins, [p rt]->outs,
                       10 * log10(out / in + 1e-12), worst * 1000, [p latency] * 1000, s.length / 1024, view.frame.size.width, view.frame.size.height);
                fflush(stdout); _exit(0);
            }];
        }];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:15]];
        printf("%s: TIMED OUT\n", x.name.UTF8String); _exit(2);
    }
} return 0; }
