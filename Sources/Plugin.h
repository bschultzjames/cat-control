#pragma once
#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>

NS_ASSUME_NONNULL_BEGIN
/// The part of a plug-in the audio thread uses.
typedef struct PlugRT {
    AudioUnit au;
    int ins, outs;            // channel counts it accepted
    const float *src[2];      // input for the current block
    float *buf[2];
    AudioBufferList *list;
} PlugRT;
#define PLUG_MAX_FRAMES 4096
/// Processes a stereo block in place. On failure the audio passes through untouched.
void plug_render(PlugRT *p, float *l, float *r, UInt32 frames, double sampleTime);

/// One hosted Audio Unit effect. Use from the main thread.
@interface Plugin : NSObject
+ (void)loadType:(UInt32)type subtype:(UInt32)sub manufacturer:(UInt32)man completion:(void (^)(Plugin *_Nullable plugin, NSString *_Nullable error))done;
- (BOOL)prepareAtRate:(double)rate;       // must not be in use by the engine
- (nullable NSData *)state;
- (void)setState:(nonnull NSData *)data;
- (double)latency;                        // seconds
- (void)makeView:(void (^)(NSView * view, NSViewController *_Nullable controller))done;
- (nonnull PlugRT *)rt;
- (void)close;                            // must not be in use by the engine
@end
NS_ASSUME_NONNULL_END
