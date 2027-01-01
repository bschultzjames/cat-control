// Control protocol for the 1st-gen Scarlett 6i6. Unit/selector numbers follow
// the Linux driver (sound/usb/mixer_scarlett.c) and were checked on hardware.
#include "Bridge.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>

static IOUSBDeviceInterface320 **dev;

static int xfer(int type, int req, int wValue, int unit, void *buf, int len) {
    if (!dev) return -1;
    IOUSBDevRequestTO r = {0};
    r.bmRequestType = type; r.bRequest = req;
    r.wValue = wValue; r.wIndex = unit << 8;
    r.wLength = len; r.pData = buf;
    r.noDataTimeout = 500; r.completionTimeout = 500;
    return (*dev)->DeviceRequestTO(dev, &r) == kIOReturnSuccess ? (int)r.wLenDone : -1;
}

static void put(CFMutableDictionaryRef m, CFStringRef k, int v) {
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &v);
    CFDictionarySetValue(m, k, n); CFRelease(n);
}

bool scar_open(void) {
    if (dev) return true;
    CFMutableDictionaryRef m = IOServiceMatching("IOUSBHostDevice");
    put(m, CFSTR("idVendor"), 0x1235); put(m, CFSTR("idProduct"), 0x8012);
    io_service_t s = IOServiceGetMatchingService(0, m);
    if (!s) return false;
    IOCFPlugInInterface **plug = NULL; SInt32 score;
    IOReturn e = IOCreatePlugInInterfaceForService(s, kIOUSBDeviceUserClientTypeID,
                                                   kIOCFPlugInInterfaceID, &plug, &score);
    IOObjectRelease(s);
    if (e || !plug) return false;
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID320), (LPVOID *)&dev);
    IODestroyPlugInInterface(plug);
    return dev != NULL;
}
void scar_close(void) { if (dev) { (*dev)->Release(dev); dev = NULL; } }

bool scar_set16(int unit, int wValue, int value) {
    uint8_t b[2] = { value & 0xff, (value >> 8) & 0xff };
    return xfer(0x21, 1, wValue, unit, b, 2) == 2;
}
bool scar_set8(int unit, int wValue, int value) {
    uint8_t b = value; return xfer(0x21, 1, wValue, unit, &b, 1) == 1;
}
int scar_get8(int unit, int wValue) {
    uint8_t b[2] = {0}; return xfer(0xA1, 1, wValue, unit, b, 2) < 1 ? -1 : b[0];
}
static bool meter(int which, float *out, int n) {
    uint8_t b[36] = {0};
    if (xfer(0xA1, 3, which, 0x3c, b, n * 2) < 0) return false;
    for (int i = 0; i < n; i++) out[i] = (b[2*i] | b[2*i+1] << 8) / 65535.0f;
    return true;
}
bool scar_meters(float a[6], float m[8], float p[12]) {
    return meter(0, a, 6) && meter(1, m, 8) && meter(3, p, 12);
}
int scar_sync(void) { uint8_t b = 0; return xfer(0xA1, 3, 2, 0x3c, &b, 1) < 1 ? -1 : b; }
bool scar_save(void) { uint8_t b = 0xa5; return xfer(0x21, 3, 0x5a, 0x3c, &b, 1) == 1; }
