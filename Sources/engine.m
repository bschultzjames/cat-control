// Headphone EQ. The Scarlett loops the headphone mix back to the Mac on recording
// channels 5/6; this equalises it and plays it on DAW 11/12, which then feed the headphones.
// Input plug-ins: recording channels 1-4 are processed and returned on DAW 5-8,
// plus DAW 3/4 and 9/10 for the right side of a mono input with stereo output.
// Everything shares one IOProc, because two in one process overwrite each other's output.
#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stdatomic.h>
#include <fenv.h>
#include <unistd.h>
#include "Bridge.h"
#import "Plugin.h"

#define MAXB 32
#define SLOTS 8
typedef struct { double b0, b1, b2, a1, a2; } BQ;
typedef struct { int n; double pre; BQ q[MAXB]; } Coefs;

static Coefs slots[SLOTS];
static _Atomic int slot;
static _Atomic bool bypass;
static EQBand cur[MAXB]; static int curN; static double curPre;
static double z[2][MAXB][2];
static AudioObjectID scarID;
static AudioDeviceIOProcID procID;
static double rate = 48000;
static UInt32 bufFrames;
static _Atomic uint64_t frames;
static _Atomic float inPk, outPk;

static _Atomic bool eqOn;
typedef struct { PlugChain c[4]; } Rack;
static Rack racks[SLOTS];
static _Atomic int rack;
static _Atomic uint64_t blocks;
static _Atomic int drops;
static UInt32 wantFrames = 64;
static double sampleTime;

static BQ design(EQBand e, double fs) { // RBJ cookbook, as AutoEQ / Equalizer APO use
    double A = pow(10, e.gain / 40), w = 2 * M_PI * fmin(e.freq, fs * 0.49) / fs;
    double c = cos(w), al = sin(w) / (2 * fmax(e.q, 0.05)), b0, b1, b2, a0, a1, a2;
    if (e.type == 0) {
        b0 = 1 + al*A; b1 = -2*c; b2 = 1 - al*A; a0 = 1 + al/A; a1 = -2*c; a2 = 1 - al/A;
    } else {
        double s = e.type == 1 ? 1 : -1, k = 2 * sqrt(A) * al;
        b0 = A*((A+1) - s*(A-1)*c + k); b1 = s*2*A*((A-1) - s*(A+1)*c); b2 = A*((A+1) - s*(A-1)*c - k);
        a0 = (A+1) + s*(A-1)*c + k;     a1 = -s*2*((A-1) + s*(A+1)*c);  a2 = (A+1) + s*(A-1)*c - k;
    }
    return (BQ){ b0/a0, b1/a0, b2/a0, a1/a0, a2/a0 };
}
static void publish(void) {
    int s = (atomic_load(&slot) + 1) % SLOTS;
    slots[s].n = curN; slots[s].pre = pow(10, curPre / 20);
    for (int i = 0; i < curN; i++) slots[s].q[i] = design(cur[i], rate);
    atomic_store(&slot, s);
}
void eng_set_eq(double pre, const EQBand *b, int n) {
    curN = n > MAXB ? MAXB : n; curPre = pre;
    for (int i = 0; i < curN; i++) cur[i] = b[i];
    publish();
}
void eng_set_bypass(bool b) { atomic_store(&bypass, b); }
double eng_response(double pre, const EQBand *b, int n, double f, double fs) {
    double db = pre, w = 2 * M_PI * f / fs;
    for (int i = 0; i < n; i++) {
        BQ q = design(b[i], fs);
        double nr = q.b0 + q.b1*cos(w) + q.b2*cos(2*w), ni = q.b1*sin(w) + q.b2*sin(2*w);
        double dr = 1 + q.a1*cos(w) + q.a2*cos(2*w),    di = q.a1*sin(w) + q.a2*sin(2*w);
        db += 10 * log10((nr*nr + ni*ni) / (dr*dr + di*di));
    }
    return db;
}

static OSStatus render(AudioObjectID d, const AudioTimeStamp *now, const AudioBufferList *in,
                       const AudioTimeStamp *it, AudioBufferList *out, const AudioTimeStamp *ot, void *ctx) {
    for (UInt32 i = 0; i < out->mNumberBuffers; i++) memset(out->mBuffers[i].mData, 0, out->mBuffers[i].mDataByteSize);
    if (!in->mNumberBuffers || !out->mNumberBuffers) return 0;
    const AudioBuffer *t = &in->mBuffers[0];
    AudioBuffer *o = &out->mBuffers[0];
    int ic = t->mNumberChannels, oc = o->mNumberChannels;
    if (!t->mData || ic < 6 || oc < 12) return 0;
    UInt32 n = MIN(t->mDataByteSize / (4 * ic), o->mDataByteSize / (4 * oc));
    float *id = t->mData, *od = o->mData;
    fesetenv(FE_DFL_DISABLE_DENORMS_ENV);
    static float L[PLUG_MAX_FRAMES], R[PLUG_MAX_FRAMES];
    const Rack *k = &racks[atomic_load(&rack)];
    for (int ch = 0; ch < 4 && n <= PLUG_MAX_FRAMES; ch++) {
        const PlugChain *pc = &k->c[ch];
        if (!pc->count) continue;
        int other = pc->stereo ? ch + 1 : ch;
        for (UInt32 f = 0; f < n; f++) { L[f] = id[f * ic + ch]; R[f] = id[f * ic + other]; }
        for (int i = 0; i < pc->count; i++) plug_render(pc->plug[i], L, R, n, sampleTime);
        for (UInt32 f = 0; f < n; f++) {
            float l = fmaxf(-1, fminf(1, pc->outR < 0 ? 0.5f * (L[f] + R[f]) : L[f]));
            od[f * oc + pc->outL] = l;
            if (pc->outR >= 0) od[f * oc + pc->outR] = fmaxf(-1, fminf(1, R[f]));
        }
    }
    sampleTime += n;
    atomic_fetch_add(&blocks, 1);
    if (!atomic_load(&eqOn)) { atomic_fetch_add(&frames, n); return 0; }
    const Coefs *c = &slots[atomic_load(&slot)];
    bool by = atomic_load(&bypass);
    float ip = 0, op = 0;
    for (UInt32 f = 0; f < n; f++) for (int ch = 0; ch < 2; ch++) {
        float raw = ((float *)t->mData)[f * ic + 4 + ch];
        double dry = raw * c->pre, x = dry;
        for (int i = 0; i < c->n; i++) {
            const BQ *q = &c->q[i]; double *s = z[ch][i];
            double y = q->b0 * x + s[0];
            s[0] = q->b1 * x - q->a1 * y + s[1] + 1e-20;
            s[1] = q->b2 * x - q->a2 * y;
            x = y;
        }
        float y = fmaxf(-1, fminf(1, by ? dry : x));
        ((float *)o->mData)[f * oc + 10 + ch] = y;
        ip = fmaxf(ip, fabsf(raw)); op = fmaxf(op, fabsf(y));
    }
    atomic_store(&inPk, fmaxf(ip, atomic_load(&inPk) * 0.97f));
    atomic_store(&outPk, fmaxf(op, atomic_load(&outPk) * 0.97f));
    atomic_fetch_add(&frames, n);
    return 0;
}

static OSStatus get(AudioObjectID o, AudioObjectPropertySelector s, void *v, UInt32 sz) {
    AudioObjectPropertyAddress a = { s, kAudioObjectPropertyScopeGlobal, 0 };
    return AudioObjectGetPropertyData(o, &a, 0, NULL, &sz, v);
}
static AudioObjectID findScarlett(void) {
    AudioObjectPropertyAddress a = { kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, 0 };
    AudioObjectID ids[128]; UInt32 sz = sizeof ids;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &sz, ids)) return 0;
    for (UInt32 i = 0; i < sz / sizeof ids[0]; i++) {
        CFStringRef n = NULL; UInt32 tr = 0;
        get(ids[i], kAudioDevicePropertyTransportType, &tr, sizeof tr);
        if (tr != kAudioDeviceTransportTypeUSB || get(ids[i], kAudioObjectPropertyName, &n, sizeof n) || !n) continue;
        bool hit = [(__bridge NSString *)n containsString:@"Scarlett 6i6"];
        CFRelease(n);
        if (hit) return ids[i];
    }
    return 0;
}
void eng_set_eq_on(bool on) { atomic_store(&eqOn, on); }
void eng_set_buffer(int f) { wantFrames = f; }
int eng_dropouts(void) { return atomic_load(&drops); }
void eng_set_chains(const PlugChain c[4]) {
    int s = (atomic_load(&rack) + 1) % SLOTS;
    memcpy(racks[s].c, c, sizeof racks[s].c);
    atomic_store(&rack, s);
    uint64_t b = atomic_load(&blocks);   // wait for the audio thread to move on, so removed plug-ins can be closed
    for (int i = 0; i < 100 && procID && atomic_load(&blocks) < b + 2; i++) usleep(2000);
}
static OSStatus overload(AudioObjectID o, UInt32 n, const AudioObjectPropertyAddress *a, void *c) { atomic_fetch_add(&drops, 1); return 0; }
static const AudioObjectPropertyAddress overAddr = { kAudioDeviceProcessorOverload, kAudioObjectPropertyScopeGlobal, 0 };
bool eng_running(void) { return procID != NULL; }
bool eng_device_ok(void) {
    AudioObjectID d = findScarlett(); double r = 0;
    if (!d || d != scarID) return false;
    get(d, kAudioDevicePropertyNominalSampleRate, &r, sizeof r);
    return r == rate;
}
void eng_status(uint64_t *f, float *i, float *o, double *r, int *b) {
    *f = atomic_load(&frames); *i = atomic_load(&inPk); *o = atomic_load(&outPk); *r = rate; *b = bufFrames;
}
void eng_stop(void) {
    if (procID) { AudioObjectRemovePropertyListener(scarID, &overAddr, overload, NULL); AudioDeviceStop(scarID, procID); AudioDeviceDestroyIOProcID(scarID, procID); procID = NULL; }
    atomic_store(&inPk, 0); atomic_store(&outPk, 0);
}
int eng_start(void) {
    eng_stop();
    scarID = findScarlett();
    if (!scarID) return -1;
    get(scarID, kAudioDevicePropertyNominalSampleRate, &rate, sizeof rate);
    // Fewer channels exist at high sample rates.
    AudioObjectPropertyAddress sa = { kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeOutput, 0 };
    UInt32 ss = 0; int outs = 0;
    if (!AudioObjectGetPropertyDataSize(scarID, &sa, 0, NULL, &ss) && ss) {
        AudioBufferList *l = malloc(ss);
        if (!AudioObjectGetPropertyData(scarID, &sa, 0, NULL, &ss, l) && l->mNumberBuffers) outs = l->mBuffers[0].mNumberChannels;
        free(l);
    }
    if (outs < 12) return -3;
    UInt32 want = wantFrames; // applies to this app only
    AudioObjectPropertyAddress ba = { kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, 0 };
    AudioObjectSetPropertyData(scarID, &ba, 0, NULL, sizeof want, &want);
    get(scarID, kAudioDevicePropertyBufferFrameSize, &bufFrames, sizeof bufFrames);
    memset(z, 0, sizeof z); publish();
    OSStatus e = AudioDeviceCreateIOProcID(scarID, render, NULL, &procID);
    if (e) { procID = NULL; return e; }
    atomic_store(&drops, 0);
    AudioObjectAddPropertyListener(scarID, &overAddr, overload, NULL);
    e = AudioDeviceStart(scarID, procID);
    if (e) eng_stop();
    return e;
}

double dev_rate(void) {
    AudioObjectID d = findScarlett(); double r = 0;
    if (d) get(d, kAudioDevicePropertyNominalSampleRate, &r, sizeof r);
    return r;
}
bool dev_set_rate(double r) {
    AudioObjectID d = findScarlett();
    AudioObjectPropertyAddress a = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, 0 };
    return d && AudioObjectSetPropertyData(d, &a, 0, NULL, sizeof r, &r) == noErr;
}
