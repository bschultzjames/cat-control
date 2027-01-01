#pragma once
#include <stdbool.h>
#include <stdint.h>

// ---- Scarlett USB control (scarlett.c) ----
bool scar_open(void);                              // finds a 1st-gen 6i6 (1235:8012)
void scar_close(void);
bool scar_set16(int unit, int wValue, int value);
bool scar_set8(int unit, int wValue, int value);
int  scar_get8(int unit, int wValue);              // -1 on error
bool scar_meters(float in6[6], float mix8[8], float pcm12[12]); // linear 0..1
int  scar_sync(void);                              // 1 locked, 0 not, -1 error
bool scar_save(void);                              // store current settings in the unit

// ---- Audio engine (engine.m): headphone EQ and input plug-ins ----
typedef struct { int type; double freq, gain, q; } EQBand; // type 0 peak, 1 low shelf, 2 high shelf
int    eng_start(void);                            // 0 ok, else OSStatus / negative code
void   eng_stop(void);
bool   eng_running(void);
void   eng_set_eq(double preampDB, const EQBand *bands, int count);
void   eng_set_bypass(bool bypass);                // keeps the preamp, so A/B is level matched
double eng_response(double preampDB, const EQBand *bands, int count, double freq, double rate);
void   eng_status(uint64_t *frames, float *inPeak, float *outPeak, double *rate, int *bufferFrames);
bool   eng_device_ok(void);                        // Scarlett still present at the engine's sample rate
double dev_rate(void);                             // current sample rate, 0 if absent
bool   dev_set_rate(double rate);

struct PlugRT;
// Reads one or two recording channels; outR is -1 to sum the result to outL. Channels count from 0.
typedef struct { bool stereo; int outL, outR; int count; struct PlugRT *plug[4]; } PlugChain;
void   eng_set_eq_on(bool on);
void   eng_set_chains(const PlugChain chains[4]);  // one per input channel; returns once the old ones are out of use
void   eng_set_buffer(int frames);                 // takes effect at the next start
int    eng_dropouts(void);
