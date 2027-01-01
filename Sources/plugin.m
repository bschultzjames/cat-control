#import "Plugin.h"
#import <AudioUnit/AUCocoaUIView.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreAudioKit/CoreAudioKit.h>

static OSStatus feed(void *ref, AudioUnitRenderActionFlags *fl, const AudioTimeStamp *ts, UInt32 bus, UInt32 n, AudioBufferList *io) {
    PlugRT *p = ref;
    for (UInt32 i = 0; i < io->mNumberBuffers; i++) {
        const float *s = p->src[i < 2 ? i : 1];
        if (!io->mBuffers[i].mData) io->mBuffers[i].mData = (void *)s;
        else memcpy(io->mBuffers[i].mData, s, n * sizeof(float));
        io->mBuffers[i].mDataByteSize = n * sizeof(float);
    }
    return noErr;
}

void plug_render(PlugRT *p, float *l, float *r, UInt32 n, double t) {
    static float inL[PLUG_MAX_FRAMES], inR[PLUG_MAX_FRAMES];   // one audio thread only
    if (n > PLUG_MAX_FRAMES) return;
    memcpy(inL, l, n * 4); memcpy(inR, r, n * 4);
    if (p->ins == 1) for (UInt32 i = 0; i < n; i++) inL[i] = 0.5f * (inL[i] + inR[i]);
    p->src[0] = inL; p->src[1] = inR;
    p->list->mNumberBuffers = p->outs;
    for (int i = 0; i < p->outs; i++) p->list->mBuffers[i] = (AudioBuffer){ 1, n * 4, p->buf[i] };
    AudioTimeStamp ts = { .mSampleTime = t, .mFlags = kAudioTimeStampSampleTimeValid };
    AudioUnitRenderActionFlags fl = 0;
    if (AudioUnitRender(p->au, &fl, &ts, 0, n, p->list)) return;
    const float *a = p->list->mBuffers[0].mData, *b = p->outs > 1 ? p->list->mBuffers[1].mData : a;
    for (UInt32 i = 0; i < n; i++) { l[i] = isfinite(a[i]) ? a[i] : 0; r[i] = isfinite(b[i]) ? b[i] : 0; }
}

@implementation Plugin { PlugRT _rt; BOOL _ready; AUAudioUnit *_v3; }

+ (void)loadType:(UInt32)type subtype:(UInt32)sub manufacturer:(UInt32)man completion:(void (^)(Plugin *, NSString *))done {
    AudioComponentDescription d = { type, sub, man, 0, 0 };
    AudioComponent c = AudioComponentFindNext(NULL, &d);
    if (!c) { done(nil, @"not installed"); return; }
    AudioComponentGetDescription(c, &d);
    void (^finish)(AudioUnit, OSStatus) = ^(AudioUnit au, OSStatus e) {
        if (e || !au) { done(nil, [NSString stringWithFormat:@"couldn't open (error %d)", (int)e]); return; }
        Plugin *p = [Plugin new];
        p->_rt.au = au;
        done(p, nil);
    };
    if (d.componentFlags & (kAudioComponentFlag_IsV3AudioUnit | kAudioComponentFlag_RequiresAsyncInstantiation)) {
        AudioComponentInstantiate(c, kAudioComponentInstantiation_LoadOutOfProcess, ^(AudioUnit au, OSStatus e) {
            dispatch_async(dispatch_get_main_queue(), ^{ finish(au, e); });
        });
    } else {
        AudioUnit au = NULL; OSStatus e = AudioComponentInstanceNew(c, &au);
        finish(au, e);
    }
}
- (instancetype)init {
    if ((self = [super init])) {
        for (int i = 0; i < 2; i++) _rt.buf[i] = calloc(PLUG_MAX_FRAMES, sizeof(float));
        _rt.list = calloc(1, sizeof(AudioBufferList) + sizeof(AudioBuffer));
    }
    return self;
}
- (PlugRT *)rt { return &_rt; }

- (BOOL)prepareAtRate:(double)rate {
    AudioUnit au = _rt.au;
    if (_ready) { AudioUnitUninitialize(au); _ready = NO; }
    UInt32 max = PLUG_MAX_FRAMES;
    AudioUnitSetProperty(au, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &max, sizeof max);
    const int tries[3][2] = { {2, 2}, {1, 2}, {1, 1} };
    for (int t = 0; t < 3; t++) {
        AudioStreamBasicDescription f = { rate, kAudioFormatLinearPCM, kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved, 4, 1, 4, 0, 32, 0 };
        f.mChannelsPerFrame = tries[t][0];
        if (AudioUnitSetProperty(au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &f, sizeof f)) continue;
        f.mChannelsPerFrame = tries[t][1];
        if (AudioUnitSetProperty(au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &f, sizeof f)) continue;
        AURenderCallbackStruct cb = { feed, &_rt };
        if (AudioUnitSetProperty(au, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof cb)) continue;
        if (AudioUnitInitialize(au)) continue;
        _rt.ins = tries[t][0]; _rt.outs = tries[t][1];
        return _ready = YES;
    }
    return NO;
}
- (NSData *)state {
    CFPropertyListRef pl = NULL; UInt32 sz = sizeof pl;
    if (AudioUnitGetProperty(_rt.au, kAudioUnitProperty_ClassInfo, kAudioUnitScope_Global, 0, &pl, &sz) || !pl) return nil;
    return [NSPropertyListSerialization dataWithPropertyList:CFBridgingRelease(pl) format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
}
- (void)setState:(NSData *)data {
    id pl = [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil];
    if (![pl isKindOfClass:NSDictionary.class]) return;
    CFPropertyListRef r = (__bridge CFPropertyListRef)pl;
    AudioUnitSetProperty(_rt.au, kAudioUnitProperty_ClassInfo, kAudioUnitScope_Global, 0, &r, sizeof r);
    AudioUnitParameter all = { _rt.au, kAUParameterListener_AnyParameter, 0, 0 };
    AUParameterListenerNotify(NULL, NULL, &all);   // refresh an open window
}
- (double)latency {
    Float64 v = 0; UInt32 sz = sizeof v;
    return AudioUnitGetProperty(_rt.au, kAudioUnitProperty_Latency, kAudioUnitScope_Global, 0, &v, &sz) ? 0 : v;
}
- (void)makeView:(void (^)(NSView *, NSViewController *))done {
    AudioUnit au = _rt.au;
    UInt32 sz = 0; Boolean w;
    if (!AudioUnitGetPropertyInfo(au, kAudioUnitProperty_CocoaUI, kAudioUnitScope_Global, 0, &sz, &w) && sz >= sizeof(AudioUnitCocoaViewInfo)) {
        AudioUnitCocoaViewInfo *info = calloc(1, sz); NSView *view = nil;
        if (!AudioUnitGetProperty(au, kAudioUnitProperty_CocoaUI, kAudioUnitScope_Global, 0, info, &sz)) {
            NSURL *url = CFBridgingRelease(info->mCocoaAUViewBundleLocation);
            NSString *name = CFBridgingRelease(info->mCocoaAUViewClass[0]);
            Class k = [[NSBundle bundleWithURL:url] classNamed:name];
            if (k) view = [(id<AUCocoaUIBase>)[k new] uiViewForAudioUnit:au withSize:NSMakeSize(800, 500)];
        }
        free(info);
        if (view) { done(view, nil); return; }
    }
    void (^generic)(void) = ^{ done([[AUGenericView alloc] initWithAudioUnit:au], nil); };
    AudioUnitGetPropertyInfo(au, kAudioUnitProperty_RequestViewController, kAudioUnitScope_Global, 0, &sz, &w) ? generic() : ({
        void (^cb)(NSViewController *) = ^(NSViewController *vc) { dispatch_async(dispatch_get_main_queue(), ^{ vc ? done(vc.view, vc) : generic(); }); };
        if (AudioUnitSetProperty(au, kAudioUnitProperty_RequestViewController, kAudioUnitScope_Global, 0, &cb, sizeof cb)) generic();
    });
}
- (void)close {
    if (!_rt.au) return;
    if (_ready) AudioUnitUninitialize(_rt.au);
    AudioComponentInstanceDispose(_rt.au); _rt.au = NULL; _ready = NO;
}
- (void)dealloc { [self close]; for (int i = 0; i < 2; i++) free(_rt.buf[i]); free(_rt.list); }
@end
