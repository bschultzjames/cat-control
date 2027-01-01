// Silent EQ test: records the headphone mix (left) and its EQ'd return on recording channels 1/2.
// Adds inaudible noise (about -85 dBFS) to the headphone mix from DAW 9. Usage: listentest out.f32 [profile.txt]
// With a profile it runs the EQ engine itself, for use while the app's EQ is off.
#include "../Sources/Bridge.h"
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <spawn.h>
extern char**environ;
#define N (48000*4)
static float rec[N][2]; static volatile int n;
static OSStatus io(AudioObjectID a,const AudioTimeStamp*t,const AudioBufferList*in,const AudioTimeStamp*u,AudioBufferList*out,const AudioTimeStamp*v,void*c){
  int ic=in->mBuffers[0].mNumberChannels,f=in->mBuffers[0].mDataByteSize/4/ic;
  for(UInt32 b=0;b<out->mNumberBuffers;b++)memset(out->mBuffers[b].mData,0,out->mBuffers[b].mDataByteSize);
  for(int i=0;i<f&&n<N;i++,n++)memcpy(rec[n],(float*)in->mBuffers[0].mData+i*ic,8);
  int oc=out->mBuffers[0].mNumberChannels;
  if(oc>=12)for(int i=0;i<f;i++)((float*)out->mBuffers[0].mData)[i*oc+8]=1e-4f*(arc4random()/2147483648.0f-1);
  return 0;}
// The engine runs in its own process, as it does in the app.
static int engine(char**v){
  EQBand b[32];int nb=0;double pre=0;
  {char l[200],t[8];FILE*p=fopen(v[2],"r");if(!p)return 2;while(fgets(l,200,p)){EQBand e;
      if(sscanf(l,"Preamp: %lf",&pre)==1)continue;
      if(sscanf(l,"Filter %*d: ON %7s Fc %lf Hz Gain %lf dB Q %lf",t,&e.freq,&e.gain,&e.q)==4){e.type=!strcmp(t,"PK")?0:!strcmp(t,"LSC")?1:2;b[nb++]=e;}}
    fclose(p);eng_set_eq(pre,b,nb);printf("engine start %d, %d bands\n",eng_start(),nb);fflush(stdout);sleep(20);return 0;}
  return 2;}
int main(int c,char**v){
  if(c>2&&!strcmp(v[1],"--engine"))return engine(v);
  if(c<2||!scar_open())return 1;
  AudioObjectPropertyAddress a={kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,0};AudioObjectID ids[64],dev=0;UInt32 z=sizeof ids;AudioObjectGetPropertyData(1,&a,0,0,&z,ids);
  a.mSelector=kAudioObjectPropertyName;for(int i=0;i<z/4;i++){CFStringRef s=0;UInt32 q=8;char b[99]="";AudioObjectGetPropertyData(ids[i],&a,0,0,&q,&s);if(s)CFStringGetCString(s,b,99,kCFStringEncodingUTF8);if(strstr(b,"Scarlett 6i6"))dev=ids[i];}
  scar_set16(0x34,0,20);scar_set16(0x34,1,10);scar_set16(0x3c,(14<<3)+2,0);   // strip 15 (DAW 9) into the headphone mix, left
  pid_t kid=0;
  if(c>2){scar_set16(0x34,4,20);scar_set16(0x34,5,21);if(posix_spawn(&kid,v[0],0,0,(char*[]){v[0],"--engine",v[2],0},environ))return 3;sleep(1);}
  AudioDeviceIOProcID id;AudioDeviceCreateIOProcID(dev,io,0,&id);AudioDeviceStart(dev,id);sleep(5);AudioDeviceStop(dev,id);
  scar_set16(0x3c,(14<<3)+2,-128*256);scar_set16(0x34,0,12);scar_set16(0x34,1,13);
  if(kid){kill(kid,SIGTERM);scar_set16(0x34,4,16);scar_set16(0x34,5,17);}
  FILE*f=fopen(v[1],"wb");fwrite(rec,8,n,f);fclose(f);printf("%d frames\n",n);}
