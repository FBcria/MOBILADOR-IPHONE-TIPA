#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef double IOHIDFloat;
typedef uint32_t IOHIDEventField;

#define FF_WEAK __attribute__((weak_import))

enum { kIOHIDEventTypeDigitizer = 11 };

enum {
    kIOHIDDigitizerEventRange    = 0x00000001,
    kIOHIDDigitizerEventTouch    = 0x00000002,
    kIOHIDDigitizerEventPosition = 0x00000004,
    kIOHIDDigitizerEventStart    = 0x00000020,
};

#define kIOHIDEventFieldDigitizer (kIOHIDEventTypeDigitizer << 16)
enum {
    kIOHIDEventFieldDigitizerX = kIOHIDEventFieldDigitizer | 0,
    kIOHIDEventFieldDigitizerY,
    kIOHIDEventFieldDigitizerZ,
    kIOHIDEventFieldDigitizerButtonMask,
    kIOHIDEventFieldDigitizerType,
    kIOHIDEventFieldDigitizerIndex,
    kIOHIDEventFieldDigitizerIdentity,
    kIOHIDEventFieldDigitizerEventMask,
    kIOHIDEventFieldDigitizerRange,
    kIOHIDEventFieldDigitizerTouch,
    kIOHIDEventFieldDigitizerPressure,
    kIOHIDEventFieldDigitizerAuxiliaryPressure,
    kIOHIDEventFieldDigitizerTwist,
    kIOHIDEventFieldDigitizerRotation,
    kIOHIDEventFieldDigitizerIsDisplayIntegrated,
    kIOHIDEventFieldDigitizerCollection,
    kIOHIDEventFieldDigitizerMajorRadius,
    kIOHIDEventFieldDigitizerMinorRadius,
};

enum { kIOHIDEventSystemClientTypeMonitor = 1 };

IOHIDEventSystemClientRef IOHIDEventSystemClientCreateWithType(CFAllocatorRef a, int type, CFDictionaryRef props) FF_WEAK;
void IOHIDEventSystemClientDispatchEvent(IOHIDEventSystemClientRef c, IOHIDEventRef e) FF_WEAK;
void IOHIDEventSystemClientScheduleWithRunLoop(IOHIDEventSystemClientRef c, CFRunLoopRef r, CFStringRef m) FF_WEAK;
void IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef c, CFDictionaryRef matching) FF_WEAK;
CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef c) FF_WEAK;
CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef s, CFStringRef key) FF_WEAK;

IOHIDEventRef IOHIDEventCreateDigitizerEvent(CFAllocatorRef a, uint64_t ts, uint32_t type,
    uint32_t index, uint32_t identity, uint32_t eventMask, uint32_t buttonMask,
    IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat pressure, IOHIDFloat twist,
    boolean_t range, boolean_t displayIntegrated, uint32_t options) FF_WEAK;
IOHIDEventRef IOHIDEventCreateDigitizerFingerEvent(CFAllocatorRef a, uint64_t ts,
    uint32_t index, uint32_t identity, uint32_t eventMask, uint32_t buttonMask,
    IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat pressure, IOHIDFloat twist,
    boolean_t range, boolean_t displayIntegrated, uint32_t options) FF_WEAK;
void IOHIDEventAppendEvent(IOHIDEventRef parent, IOHIDEventRef child) FF_WEAK;
void IOHIDEventSetIntegerValue(IOHIDEventRef e, IOHIDEventField f, int v) FF_WEAK;
void IOHIDEventSetFloatValue(IOHIDEventRef e, IOHIDEventField f, IOHIDFloat v) FF_WEAK;
void IOHIDEventSetSenderID(IOHIDEventRef e, uint64_t sid) FF_WEAK;

int32_t SBSProcessIDForDisplayIdentifier(CFStringRef id) FF_WEAK;
int32_t SBSLaunchApplicationWithIdentifier(CFStringRef id, Boolean suspended) FF_WEAK;
