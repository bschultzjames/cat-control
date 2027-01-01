// Opens a silent audio stream on the Scarlett at a given buffer size. It plays nothing and changes no routing.
#include <CoreAudio/CoreAudio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static OSStatus io(AudioObjectID a,const AudioTimeStamp*t,const AudioBufferList*in,const AudioTimeStamp*u,AudioBufferList*o,const AudioTimeStamp*v,void*c){
 for(UInt32 b=0;b<o->mNumberBuffers;b++)memset(o->mBuffers[b].mData,0,o->mBuffers[b].mDataByteSize);return 0;}
int main(int c,char**v){AudioObjectPropertyAddress a={kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,0};AudioObjectID id[128],d=0;UInt32 z=sizeof id;AudioObjectGetPropertyData(1,&a,0,0,&z,id);
 for(UInt32 i=0;i<z/4;i++){CFStringRef s=0;UInt32 q=sizeof s;a.mSelector=kAudioObjectPropertyName;AudioObjectGetPropertyData(id[i],&a,0,0,&q,&s);char b[99]="";if(s)CFStringGetCString(s,b,99,kCFStringEncodingUTF8);if(strstr(b,"Scarlett 6i6"))d=id[i];}
 if(!d){puts("Scarlett not found");return 1;}
 UInt32 want=atoi(v[1]),got=0,q=4;a.mSelector=kAudioDevicePropertyBufferFrameSize;AudioObjectSetPropertyData(d,&a,0,0,4,&want);AudioObjectGetPropertyData(d,&a,0,0,&q,&got);
 AudioDeviceIOProcID p;AudioDeviceCreateIOProcID(d,io,0,&p);int e=AudioDeviceStart(d,p);if(e)printf("error %d\n",e);if(got!=want)printf("(buffer %u)\n",got);
 sleep(atoi(v[2]));AudioDeviceStop(d,p);AudioDeviceDestroyIOProcID(d,p);return e;}
