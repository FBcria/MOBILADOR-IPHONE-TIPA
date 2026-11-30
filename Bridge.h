#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef double IOHIDFloat;
typedef uint32_t IOHIDEventField;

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
};

enum { kIOHIDEventSystemClientTypeMonitor = 1 };

IOHIDEventSystemClientRef IOHIDEventSystemClientCreateWithType(CFAllocatorRef a, int type, CFDictionaryRef props);
void IOHIDEventSystemClientDispatchEvent(IOHIDEventSystemClientRef c, IOHIDEventRef e);
void IOHIDEventSystemClientScheduleWithRunLoop(IOHIDEventSystemClientRef c, CFRunLoopRef r, CFStringRef m);

IOHIDEventRef IOHIDEventCreateDigitizerEvent(CFAllocatorRef a, uint64_t ts, uint32_t type,
    uint32_t index, uint32_t identity, uint32_t eventMask, uint32_t buttonMask,
    IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat pressure, IOHIDFloat twist,
    boolean_t range, boolean_t displayIntegrated, uint32_t options);
IOHIDEventRef IOHIDEventCreateDigitizerFingerEvent(CFAllocatorRef a, uint64_t ts,
    uint32_t index, uint32_t identity, uint32_t eventMask, uint32_t buttonMask,
    IOHIDFloat x, IOHIDFloat y, IOHIDFloat z, IOHIDFloat pressure, IOHIDFloat twist,
    boolean_t range, boolean_t displayIntegrated, uint32_t options);
void IOHIDEventAppendEvent(IOHIDEventRef parent, IOHIDEventRef child);
void IOHIDEventSetIntegerValue(IOHIDEventRef e, IOHIDEventField f, int v);
void IOHIDEventSetSenderID(IOHIDEventRef e, uint64_t sid);

int32_t SBSProcessIDForDisplayIdentifier(CFStringRef id);
int32_t SBSLaunchApplicationWithIdentifier(CFStringRef id, Boolean suspended);
