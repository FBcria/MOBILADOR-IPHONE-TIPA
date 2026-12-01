#import "FFCore.h"
#import "FFLog.h"
#import "FFOverlay.h"
#import <QuartzCore/QuartzCore.h>
#import <GameController/GCMouse.h>
#import <GameController/GCKeyboard.h>
#import <sys/types.h>
#import <stdlib.h>
#import <string.h>
#import <dlfcn.h>
#import <objc/message.h>

/* libproc.h nao existe neste SDK. As duas funcoes vivem em libSystem,
   que ja esta linkada: declaradas aqui em vez de importar o header. */
#define FF_PROC_ALL_PIDS 1
extern int proc_listpids(uint32_t type, uint32_t typeinfo, void *buffer, int buffersize);
extern int proc_name(int pid, void *buffer, uint32_t buffersize);

/// Fornecida normalmente pela compiler-rt; o LLD nao a resolve aqui.
int __isPlatformVersionAtLeast(uint32_t major, uint32_t minor, uint32_t patch, uint32_t platform);

int __isPlatformVersionAtLeast(uint32_t major, uint32_t minor, uint32_t patch, uint32_t platform) {
    (void)platform;
    NSOperatingSystemVersion v = [NSProcessInfo processInfo].operatingSystemVersion;
    if (v.majorVersion != (NSInteger)major) return v.majorVersion > (NSInteger)major;
    if (v.minorVersion != (NSInteger)minor) return v.minorVersion > (NSInteger)minor;
    return v.patchVersion >= (NSInteger)patch;
}

static inline uint64_t ff_now(void) {
    return (uint64_t)(CACurrentMediaTime() * 1000000000.0);
}

typedef IOHIDEventSystemClientRef (*PFNCreate)(CFAllocatorRef, int, CFDictionaryRef);
typedef void (*PFNDispatch)(IOHIDEventSystemClientRef, IOHIDEventRef);
typedef void (*PFNSchedule)(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
typedef void (*PFNSetMatching)(IOHIDEventSystemClientRef, CFDictionaryRef);
typedef CFArrayRef (*PFNCopyServices)(IOHIDEventSystemClientRef);
typedef CFTypeRef (*PFNServiceProp)(IOHIDServiceClientRef, CFStringRef);
typedef IOHIDEventRef (*PFNCollection)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    uint32_t, uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
    boolean_t, boolean_t, uint32_t);
typedef IOHIDEventRef (*PFNFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
    boolean_t, boolean_t, uint32_t);
typedef void (*PFNAppend)(IOHIDEventRef, IOHIDEventRef);
typedef void (*PFNSetInt)(IOHIDEventRef, IOHIDEventField, int);
typedef void (*PFNSetFloat)(IOHIDEventRef, IOHIDEventField, IOHIDFloat);
typedef void (*PFNSetSender)(IOHIDEventRef, uint64_t);
typedef int32_t (*PFNSBSPid)(CFStringRef);
typedef int32_t (*PFNSBSLaunch)(CFStringRef, Boolean);

static PFNCreate       pCreate;
static PFNDispatch     pDispatch;
static PFNSchedule     pSchedule;
static PFNSetMatching  pSetMatching;
static PFNCopyServices pCopyServices;
static PFNServiceProp  pServiceProp;
static PFNCollection   pCollection;
static PFNFinger       pFinger;
static PFNAppend       pAppend;
static PFNSetInt       pSetInt;
static PFNSetFloat     pSetFloat;
static PFNSetSender    pSetSender;
static PFNSBSPid       pSBSProcessID;
static PFNSBSLaunch    pSBSLaunch;

static void *gIOKit;
static void *gSBS;

static uint64_t gRealSenderID = 0;

/* dlsym(RTLD_DEFAULT) so ve framework JA carregado. IOKit e SpringBoardServices
   nao estao, entao o handle vem de dlopen. */
static void ff_resolve(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gIOKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
        gSBS = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_NOW);

        if (gIOKit) {
            pCreate       = (PFNCreate)dlsym(gIOKit, "IOHIDEventSystemClientCreateWithType");
            pDispatch     = (PFNDispatch)dlsym(gIOKit, "IOHIDEventSystemClientDispatchEvent");
            pSchedule     = (PFNSchedule)dlsym(gIOKit, "IOHIDEventSystemClientScheduleWithRunLoop");
            pSetMatching  = (PFNSetMatching)dlsym(gIOKit, "IOHIDEventSystemClientSetMatching");
            pCopyServices = (PFNCopyServices)dlsym(gIOKit, "IOHIDEventSystemClientCopyServices");
            pServiceProp  = (PFNServiceProp)dlsym(gIOKit, "IOHIDServiceClientCopyProperty");
            pCollection   = (PFNCollection)dlsym(gIOKit, "IOHIDEventCreateDigitizerEvent");
            pFinger       = (PFNFinger)dlsym(gIOKit, "IOHIDEventCreateDigitizerFingerEvent");
            pAppend       = (PFNAppend)dlsym(gIOKit, "IOHIDEventAppendEvent");
            pSetInt       = (PFNSetInt)dlsym(gIOKit, "IOHIDEventSetIntegerValue");
            pSetFloat     = (PFNSetFloat)dlsym(gIOKit, "IOHIDEventSetFloatValue");
            pSetSender    = (PFNSetSender)dlsym(gIOKit, "IOHIDEventSetSenderID");
        }
        if (gSBS) {
            pSBSProcessID = (PFNSBSPid)dlsym(gSBS, "SBSProcessIDForDisplayIdentifier");
            pSBSLaunch    = (PFNSBSLaunch)dlsym(gSBS, "SBSLaunchApplicationWithIdentifier");
        }
        FFLog(@"resolve iokit=%p sbs=%p create=%p finger=%p sbsPid=%p",
              gIOKit, gSBS, pCreate, pFinger, pSBSProcessID);
    });
}

static uint64_t ff_real_sender(void) {
    if (gRealSenderID) return gRealSenderID;
    if (!pCreate || !pSetMatching || !pCopyServices || !pServiceProp) return 0;

    IOHIDEventSystemClientRef c = pCreate(kCFAllocatorDefault,
                                          kIOHIDEventSystemClientTypeMonitor, NULL);
    if (!c) return 0;

    NSDictionary *match = @{ @"PrimaryUsagePage": @(0x0D), @"PrimaryUsage": @(0x04) };
    pSetMatching(c, (__bridge CFDictionaryRef)match);

    CFArrayRef svcs = pCopyServices(c);
    if (svcs) {
        for (CFIndex i = 0; i < CFArrayGetCount(svcs) && !gRealSenderID; i++) {
            IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(svcs, i);
            CFTypeRef v = pServiceProp(s, CFSTR("SenderID"));
            if (v) {
                if (CFGetTypeID(v) == CFNumberGetTypeID()) {
                    int64_t n = 0;
                    CFNumberGetValue((CFNumberRef)v, kCFNumberSInt64Type, &n);
                    if (n) gRealSenderID = (uint64_t)n;
                }
                CFRelease(v);
            }
        }
        CFRelease(svcs);
    }
    FFLog(@"senderID real = 0x%llx", gRealSenderID);
    return gRealSenderID;
}

#pragma mark - Geometria

CGRect FFChipRect(NSUInteger i) {
    return CGRectMake(8 + i * 86.0, 3.0, 80.0, 20.0);
}
NSUInteger FFChipCount(void) { return 4; }

CGRect FFBallRect(CGPoint c) {
    return CGRectMake(c.x - 24, c.y - 24, 48, 48);
}

CGRect FFPanelRect(void) {
    CGSize s = [FFDevice size];
    CGFloat w = MIN(430.0, s.width - 60.0);
    CGFloat h = 226.0;
    return CGRectMake((s.width - w) / 2.0, (s.height - h) / 2.0, w, h);
}

CGRect FFCloseRect(void) {
    CGRect p = FFPanelRect();
    return CGRectMake(CGRectGetMaxX(p) - 44, CGRectGetMinY(p) + 6, 36, 36);
}

CGRect FFKeyMarkerRect(CGPoint c) {
    return CGRectMake(c.x - 19, c.y - 19, 38, 38);
}

CGRect FFDeleteBadge(CGPoint c) {
    return CGRectMake(c.x + 8, c.y - 27, 18, 18);
}

CGPoint FFJoySlot(CGPoint c, NSUInteger i) {
    CGFloat d = 40;
    switch (i) {
        case 0: return CGPointMake(c.x, c.y - d);
        case 1: return CGPointMake(c.x, c.y + d);
        case 2: return CGPointMake(c.x - d, c.y);
        default: return CGPointMake(c.x + d, c.y);
    }
}

CGRect FFJoySlotRect(CGPoint c, NSUInteger i) {
    CGPoint p = FFJoySlot(c, i);
    return CGRectMake(p.x - 17, p.y - 17, 34, 34);
}

CGRect FFPaletteRect(void) {
    CGSize s = [FFDevice size];
    return CGRectMake(8, s.height - 106, s.width - 16, 98);
}

CGRect FFPaletteItemRect(NSUInteger i) {
    CGRect p = FFPaletteRect();
    CGFloat w = (p.size.width - 40) / 4.0;
    return CGRectMake(p.origin.x + 8 + i * (w + 8), p.origin.y + 8, w, p.size.height - 16);
}

CGRect FFMapChipRect(NSUInteger i) {
    CGSize s = [FFDevice size];
    CGFloat w = 84;
    return CGRectMake(s.width - 8 - (4 - i) * (w + 6) + 6, 6, w, 26);
}

#pragma mark - Orientacao

static BOOL gLandscape = NO;

@implementation FFOrientation
+ (UIInterfaceOrientationMask)mask {
    return gLandscape
        ? (UIInterfaceOrientationMaskLandscapeLeft | UIInterfaceOrientationMaskLandscapeRight)
        : UIInterfaceOrientationMaskPortrait;
}
+ (void)setLandscape:(BOOL)on { gLandscape = on; }
@end

#pragma mark - Marker

@implementation FFMarker
- (instancetype)init {
    if ((self = [super init])) {
        _uid = [NSUUID UUID].UUIDString;
        _radius = 0.055;
        _slots = @[@0x1A, @0x16, @0x04, @0x07];
    }
    return self;
}
- (CGPoint)center {
    CGSize s = [FFDevice size];
    return CGPointMake(self.x * s.width, self.y * s.height);
}
- (NSDictionary *)dict {
    return @{ @"uid": self.uid, @"type": @(self.type), @"key": @(self.key),
              @"slots": self.slots ?: @[], @"label": self.label ?: @"",
              @"x": @(self.x), @"y": @(self.y), @"r": @(self.radius),
              @"locked": @(self.locked) };
}
+ (instancetype)fromDict:(NSDictionary *)d {
    FFMarker *m = [FFMarker new];
    m.uid = d[@"uid"];
    m.type = [d[@"type"] integerValue];
    m.key = [d[@"key"] integerValue];
    if ([d[@"slots"] count] == 4) m.slots = d[@"slots"];
    m.label = d[@"label"];
    m.x = [d[@"x"] doubleValue];
    m.y = [d[@"y"] doubleValue];
    m.radius = [d[@"r"] doubleValue];
    m.locked = [d[@"locked"] boolValue];
    return m;
}
+ (NSString *)titleForType:(FFMarkerType)t {
    switch (t) {
        case FFMarkerTypeKey: return @"TECLA";
        case FFMarkerTypeJoystick: return @"ANALÓGICO";
        case FFMarkerTypeFire: return @"TIRO";
        case FFMarkerTypeSight: return @"MIRA";
        default: return @"FPS";
    }
}
@end

#pragma mark - Profile

static const NSInteger kProfileVersion = 2;

@implementation FFProfile

+ (NSString *)path {
    return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0]
            stringByAppendingPathComponent:@"profile.json"];
}

+ (instancetype)loadSaved {
    NSData *d = [NSData dataWithContentsOfFile:[self path]];
    if (!d) return nil;
    NSDictionary *j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    if (!j) return nil;

    /* Perfil gravado antes da troca de enum fica com os tipos trocados. */
    if ([j[@"v"] integerValue] != kProfileVersion) {
        FFLog(@"perfil antigo (v%@), resetando", j[@"v"]);
        return nil;
    }

    FFProfile *p = [FFProfile new];
    p.markers = [NSMutableArray array];
    for (NSDictionary *md in j[@"markers"]) [p.markers addObject:[FFMarker fromDict:md]];
    p.sensitivity = [j[@"sensitivity"] doubleValue] ?: 1.0;
    p.fpsKey = [j[@"fpsKey"] integerValue];
    p.ballX = [j[@"ballX"] doubleValue] ?: 0.08;
    p.ballY = [j[@"ballY"] doubleValue] ?: 0.82;
    p.invertX = [j[@"invertX"] boolValue];
    p.invertY = [j[@"invertY"] boolValue];
    return p;
}

+ (instancetype)shared {
    static FFProfile *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        FFProfile *loaded = [self loadSaved];
        p = loaded ?: [self makeDefault];
    });
    return p;
}

+ (instancetype)makeDefault {
    FFProfile *p = [FFProfile new];
    p.markers = [NSMutableArray array];
    p.sensitivity = 1.0;
    p.fpsKey = 0x06;
    p.ballX = 0.08;
    p.ballY = 0.82;

    FFMarker *stick = [FFMarker new];
    stick.type = FFMarkerTypeJoystick;
    stick.label = @"ANALÓGICO";
    stick.slots = @[@0x1A, @0x16, @0x04, @0x07];
    stick.x = 0.106; stick.y = 0.797; stick.radius = 0.115;
    [p.markers addObject:stick];

    FFMarker *fire = [FFMarker new];
    fire.type = FFMarkerTypeFire;
    fire.label = @"TIRO";
    fire.key = -1;
    fire.locked = YES;
    fire.x = 0.880; fire.y = 0.780; fire.radius = 0.055;
    [p.markers addObject:fire];

    FFMarker *aim = [FFMarker new];
    aim.type = FFMarkerTypeSight;
    aim.label = @"MIRA";
    aim.key = -2;
    aim.locked = YES;
    aim.x = 0.760; aim.y = 0.840; aim.radius = 0.050;
    [p.markers addObject:aim];

    FFMarker *fps = [FFMarker new];
    fps.type = FFMarkerTypeFPS;
    fps.label = @"FPS";
    fps.x = 0.500; fps.y = 0.480; fps.radius = 0.360;
    [p.markers addObject:fps];

    void (^add)(NSInteger, NSString *, CGFloat, CGFloat, CGFloat) =
    ^(NSInteger k, NSString *l, CGFloat x, CGFloat y, CGFloat r) {
        FFMarker *m = [FFMarker new];
        m.type = FFMarkerTypeKey;
        m.key = k; m.label = l; m.x = x; m.y = y; m.radius = r;
        [p.markers addObject:m];
    };
    add(0x2C, @"PULO",       0.945, 0.640, 0.050);
    add(0x1B, @"AGACHAR",    0.945, 0.760, 0.050);
    add(0x0D, @"RECARREGAR", 0.700, 0.640, 0.050);
    add(0x08, @"MAPA",       0.900, 0.130, 0.040);
    return p;
}

- (void)save {
    NSMutableArray *arr = [NSMutableArray array];
    for (FFMarker *m in self.markers) [arr addObject:[m dict]];
    NSDictionary *j = @{ @"v": @(kProfileVersion), @"markers": arr,
                         @"sensitivity": @(self.sensitivity),
                         @"fpsKey": @(self.fpsKey), @"ballX": @(self.ballX),
                         @"ballY": @(self.ballY), @"invertX": @(self.invertX),
                         @"invertY": @(self.invertY) };
    [[NSJSONSerialization dataWithJSONObject:j options:0 error:nil] writeToFile:[FFProfile path] atomically:YES];
}
@end

#pragma mark - Device

@implementation FFDevice
+ (CGSize)size {
    CGSize b = [UIScreen mainScreen].bounds.size;
    return CGSizeMake(MAX(b.width, b.height), MIN(b.width, b.height));
}
+ (CGFloat)scale { return [UIScreen mainScreen].scale; }
@end

#pragma mark - Humanizer

@implementation FFHumanizer
+ (CGPoint)jitter:(CGPoint)p {
    return CGPointMake(p.x + (CGFloat)random() / RAND_MAX - 0.6,
                       p.y + (CGFloat)random() / RAND_MAX - 0.6);
}
+ (CGFloat)pressure { return 0.72f + 0.28f * ((CGFloat)random() / RAND_MAX); }
@end

#pragma mark - TouchInjector

@implementation FFTouchInjector {
    IOHIDEventSystemClientRef _client;
    NSMutableDictionary<NSNumber *, NSValue *> *_live;
    NSLock *_lock;
}

+ (instancetype)shared {
    static FFTouchInjector *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FFTouchInjector new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _live = [NSMutableDictionary dictionary];
        _lock = [NSLock new];
        ff_resolve();
        ff_real_sender();
        if (pCreate) {
            _client = pCreate(kCFAllocatorDefault, kIOHIDEventSystemClientTypeMonitor, NULL);
            if (_client && pSchedule)
                pSchedule(_client, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        }
        FFLog(@"injector client=%p sender=0x%llx ready=%d", _client, gRealSenderID, [self ready]);
    }
    return self;
}

- (BOOL)ready { return _client != NULL && pFinger != NULL && pDispatch != NULL; }
- (uint64_t)senderID { return gRealSenderID; }

- (uint64_t)senderFor:(int)fid {
    if (gRealSenderID) return gRealSenderID;
    return 0x0000000C00000000ULL | 0x80000000ULL | (uint64_t)fid;
}

- (IOHIDEventRef)fingerWithID:(int)fid point:(CGPoint)p mask:(uint32_t)mask down:(BOOL)down {
    if (!pFinger) return NULL;
    CGPoint n = CGPointMake(p.x * [FFDevice scale], p.y * [FFDevice scale]);
    IOHIDEventRef f = pFinger(kCFAllocatorDefault, ff_now(), fid, fid, mask, 0,
        n.x, n.y, 0, [FFHumanizer pressure], 0, down, true, 0);
    if (!f) return NULL;
    if (pSetInt) pSetInt(f, kIOHIDEventFieldDigitizerIsDisplayIntegrated, 1);
    if (pSetFloat) {
        pSetFloat(f, kIOHIDEventFieldDigitizerMajorRadius, 0.05);
        pSetFloat(f, kIOHIDEventFieldDigitizerMinorRadius, 0.05);
    }
    if (pSetSender) pSetSender(f, [self senderFor:fid]);
    return f;
}

- (void)apply:(NSDictionary<NSNumber *, NSValue *> *)desired {
    [_lock lock];
    if (!_client || !pDispatch || !pCollection) { [_lock unlock]; return; }

    NSMutableArray *remove = [NSMutableArray array];
    NSMutableArray *add = [NSMutableArray array];
    NSMutableArray *move = [NSMutableArray array];
    for (NSNumber *k in desired) { if (!_live[k]) [add addObject:k]; else [move addObject:k]; }
    for (NSNumber *k in _live) { if (!desired[k]) [remove addObject:k]; }
    if (!remove.count && !add.count && !move.count) { [_lock unlock]; return; }

    IOHIDEventRef col = pCollection(kCFAllocatorDefault, ff_now(),
        kIOHIDEventTypeDigitizer, 0, 0, kIOHIDDigitizerEventPosition, 0, 0, 0, 0, 0, 0,
        false, true, 0);
    if (!col) { [_lock unlock]; return; }
    if (pSetInt) {
        pSetInt(col, kIOHIDEventFieldDigitizerIsDisplayIntegrated, 1);
        pSetInt(col, kIOHIDEventFieldDigitizerCollection, 1);
    }

    for (NSNumber *k in add) {
        CGPoint p = [desired[k] CGPointValue];
        uint32_t mask = kIOHIDDigitizerEventPosition | kIOHIDDigitizerEventRange |
                        kIOHIDDigitizerEventTouch | kIOHIDDigitizerEventStart;
        IOHIDEventRef f = [self fingerWithID:k.intValue point:p mask:mask down:YES];
        if (f && pAppend) pAppend(col, f);
        _live[k] = desired[k];
    }
    for (NSNumber *k in move) {
        CGPoint p = [desired[k] CGPointValue];
        IOHIDEventRef f = [self fingerWithID:k.intValue point:p
                                        mask:kIOHIDDigitizerEventPosition down:YES];
        if (f && pAppend) pAppend(col, f);
        _live[k] = desired[k];
    }
    for (NSNumber *k in remove) {
        CGPoint p = [_live[k] CGPointValue];
        uint32_t mask = kIOHIDDigitizerEventRange | kIOHIDDigitizerEventTouch;
        IOHIDEventRef f = [self fingerWithID:k.intValue point:p mask:mask down:NO];
        if (f && pAppend) pAppend(col, f);
        [_live removeObjectForKey:k];
    }

    if (pSetSender) pSetSender(col, [self senderFor:0]);
    pDispatch(_client, col);
    [_lock unlock];
}

- (void)releaseAll {
    [_lock lock];
    for (NSNumber *k in [_live allKeys]) {
        CGPoint p = [_live[k] CGPointValue];
        uint32_t mask = kIOHIDDigitizerEventRange | kIOHIDDigitizerEventTouch;
        IOHIDEventRef f = [self fingerWithID:k.intValue point:p mask:mask down:NO];
        if (f && _client && pDispatch) pDispatch(_client, f);
    }
    [_live removeAllObjects];
    [_lock unlock];
}
@end

#pragma mark - InputMonitor

@implementation FFInputMonitor

+ (instancetype)shared {
    static FFInputMonitor *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FFInputMonitor new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        @try {
            NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
            [nc addObserver:self selector:@selector(mouseConnected:)
                       name:GCMouseDidConnectNotification object:nil];
            [nc addObserver:self selector:@selector(mouseDisconnected:)
                       name:GCMouseDidDisconnectNotification object:nil];
            [nc addObserver:self selector:@selector(keyboardConnected:)
                       name:GCKeyboardDidConnectNotification object:nil];

            for (GCMouse *m in [GCMouse mice]) [self attachMouse:m];
            GCMouse *cur = [GCMouse current];
            if (cur) [self attachMouse:cur];
            GCKeyboard *k = [GCKeyboard coalescedKeyboard];
            if (k) [self attachKeyboard:k];
            FFLog(@"inputMonitor ok");
        } @catch (NSException *e) {
            FFLog(@"EXC inputMonitor: %@", e.reason);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
            } @catch (NSException *e) { FFLog(@"EXC discovery: %@", e.reason); }
        });
    }
    return self;
}

- (void)mouseConnected:(NSNotification *)n {
    if ([n.object isKindOfClass:[GCMouse class]]) [self attachMouse:(GCMouse *)n.object];
}

- (void)mouseDisconnected:(NSNotification *)n {
    if (![n.object isKindOfClass:[GCMouse class]]) return;
    GCMouse *m = (GCMouse *)n.object;
    m.mouseInput.mouseMovedHandler = nil;
    m.mouseInput.leftButton.valueChangedHandler = nil;
    m.mouseInput.rightButton.valueChangedHandler = nil;
    m.mouseInput.middleButton.valueChangedHandler = nil;
}

- (void)keyboardConnected:(NSNotification *)n {
    if ([n.object isKindOfClass:[GCKeyboard class]]) [self attachKeyboard:(GCKeyboard *)n.object];
}

- (void)attachMouse:(GCMouse *)m {
    __weak typeof(self) w = self;
    m.mouseInput.mouseMovedHandler = ^(GCMouseInput *i, float dx, float dy) {
        if (w.onMouseMove) w.onMouseMove(dx, dy);
    };
    m.mouseInput.leftButton.valueChangedHandler = ^(GCControllerButtonInput *b, float v, BOOL p) {
        if (w.onMouseButton) w.onMouseButton(-1, p);
    };
    m.mouseInput.rightButton.valueChangedHandler = ^(GCControllerButtonInput *b, float v, BOOL p) {
        if (w.onMouseButton) w.onMouseButton(-2, p);
    };
    m.mouseInput.middleButton.valueChangedHandler = ^(GCControllerButtonInput *b, float v, BOOL p) {
        if (w.onMouseButton) w.onMouseButton(-3, p);
    };
}

- (void)attachKeyboard:(GCKeyboard *)k {
    __weak typeof(self) w = self;
    k.keyboardInput.keyChangedHandler = ^(GCKeyboardInput *i, GCControllerButtonInput *b, GCKeyCode c, BOOL p) {
        if (w.onKey) w.onKey((NSInteger)c, p);
    };
}
@end

#pragma mark - MappingEngine

@implementation FFMappingEngine {
    NSMutableSet<NSNumber *> *_keys;
    NSMutableSet<NSNumber *> *_buttons;
    CGPoint _cursor;
    BOOL _fps;
    CGPoint _fpsAccum;
    NSTimer *_timer;
    NSLock *_lock;
    BOOL _running;
    BOOL _capturing;
    FFMarkerType _captureType;
    NSInteger _captureStep;
    BOOL _dragBall;
    BOOL _mapping;
    BOOL _palette;
    FFMarkerType _newType;
    NSString *_dragUID;
    CGPoint _dragOffset;
}

+ (instancetype)shared {
    static FFMappingEngine *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FFMappingEngine new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _keys = [NSMutableSet set];
        _buttons = [NSMutableSet set];
        _lock = [NSLock new];
        _newType = FFMarkerTypeKey;
        _cursor = CGPointMake([FFDevice size].width / 2, [FFDevice size].height / 2);
        FFInputMonitor *m = [FFInputMonitor shared];
        __weak typeof(self) w = self;
        m.onMouseMove = ^(CGFloat dx, CGFloat dy) { [w moved:dx :dy]; };
        m.onMouseButton = ^(NSInteger b, BOOL p) { [w button:b pressed:p]; };
        m.onKey = ^(NSInteger k, BOOL p) { [w key:k pressed:p]; };
        FFLog(@"mappingEngine ok");
    }
    return self;
}

- (CGPoint)cursor { return _cursor; }
- (BOOL)fpsMode { return _fps; }
- (BOOL)running { return _running; }
- (BOOL)capturing { return _capturing; }
- (FFMarkerType)capturingType { return _captureType; }
- (NSInteger)capturingStep { return _captureStep; }
- (BOOL)mapping { return _mapping; }
- (BOOL)paletteOpen { return _palette; }
- (FFMarkerType)newType { return _newType; }

- (void)resetCursor {
    [_lock lock];
    _cursor = CGPointMake([FFDevice size].width / 2, [FFDevice size].height / 2);
    [_lock unlock];
    [[FFOverlay shared] setNeedsFrame];
}

- (void)start {
    if (_running) return;
    _running = YES;
    _capturing = NO;
    _mapping = NO;
    _palette = NO;
    _dragUID = nil;
    _fps = NO;
    [self resetCursor];

    /* Unica fonte da verdade do painel: o start abre, o failStart/stop fecham. */
    [FFProfile shared].panelOpen = YES;
    [[FFProfile shared] save];
    [[FFOverlay shared] setNeedsFrame];

    _timer = [NSTimer timerWithTimeInterval:1.0 / 60.0 repeats:YES block:^(NSTimer *t) { [self tick]; }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    FFLog(@"engine start");
}

- (void)stop {
    _running = NO;
    _capturing = NO;
    _dragBall = NO;
    _mapping = NO;
    _palette = NO;
    _dragUID = nil;
    [_timer invalidate]; _timer = nil;
    [[FFTouchInjector shared] releaseAll];
    [_keys removeAllObjects]; [_buttons removeAllObjects]; _fps = NO;
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"engine stop");
}

- (void)beginCaptureFor:(FFMarkerType)type {
    [_lock lock];
    _capturing = YES;
    _captureType = type;
    _captureStep = 0;
    [_lock unlock];
    [[FFOverlay shared] setNeedsFrame];
}

- (void)cancelCapture {
    [_lock lock];
    _capturing = NO;
    [_lock unlock];
    [[FFOverlay shared] setNeedsFrame];
}

- (void)enterMapping {
    [_lock lock];
    _mapping = YES;
    _palette = NO;
    _fps = NO;
    _dragUID = nil;
    _dragBall = NO;
    [_lock unlock];
    [[FFProfile shared] setPanelOpen:NO];
    [[FFProfile shared] save];
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"mapping ON");
}

- (void)exitMapping {
    [_lock lock];
    _mapping = NO;
    _palette = NO;
    _dragUID = nil;
    [_lock unlock];
    [[FFProfile shared] save];
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"mapping OFF");
}

- (void)resetProfile {
    [_lock lock];
    [FFProfile shared].markers = [[FFProfile makeDefault] markers];
    [[FFProfile shared] save];
    [_lock unlock];
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"profile reset");
}

- (void)tick {
    if (!_running) return;
    [_lock lock];
    NSDictionary *d = [self desiredTouches];
    [_lock unlock];
    [[FFTouchInjector shared] apply:d];
    if (self.onFrame) self.onFrame();
}

- (NSDictionary<NSNumber *, NSValue *> *)desiredTouches {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    if (_mapping) return out;

    FFProfile *p = [FFProfile shared];
    CGSize s = [FFDevice size];
    NSInteger idx = 0;

    for (FFMarker *m in p.markers) {
        idx++;
        switch (m.type) {
            case FFMarkerTypeJoystick: {
                CGFloat vx = 0, vy = 0;
                NSArray *sl = m.slots;
                if (sl.count == 4) {
                    if ([_keys containsObject:sl[0]]) vy -= 1;
                    if ([_keys containsObject:sl[1]]) vy += 1;
                    if ([_keys containsObject:sl[2]]) vx -= 1;
                    if ([_keys containsObject:sl[3]]) vx += 1;
                }
                if (vx || vy) {
                    CGFloat len = hypot(vx, vy);
                    CGFloat r = m.radius * s.width;
                    CGPoint c = [m center];
                    out[@(100 + idx)] = [NSValue valueWithCGPoint:
                        CGPointMake(c.x + vx / len * r, c.y + vy / len * r)];
                }
                break;
            }
            case FFMarkerTypeKey:
                if ([_keys containsObject:@(m.key)])
                    out[@(200 + idx)] = [NSValue valueWithCGPoint:[m center]];
                break;
            case FFMarkerTypeFire:
                if ([_buttons containsObject:@(-1)])
                    out[@(300 + idx)] = [NSValue valueWithCGPoint:[m center]];
                break;
            case FFMarkerTypeSight:
                if ([_buttons containsObject:@(-2)])
                    out[@(400 + idx)] = [NSValue valueWithCGPoint:[m center]];
                break;
            case FFMarkerTypeFPS:
                if (_fps) {
                    CGFloat r = m.radius * s.width;
                    CGPoint c = [m center];
                    if (hypot(_fpsAccum.x, _fpsAccum.y) > r) _fpsAccum = CGPointZero;
                    out[@(500 + idx)] = [NSValue valueWithCGPoint:
                        CGPointMake(c.x + _fpsAccum.x, c.y + _fpsAccum.y)];
                }
                break;
        }
    }

    if (!_fps && !p.panelOpen && !_dragBall && [_buttons containsObject:@(-1)])
        out[@9] = [NSValue valueWithCGPoint:[FFHumanizer jitter:_cursor]];

    return out;
}

- (NSInteger)chipAt:(CGPoint)p {
    CGRect panel = FFPanelRect();
    for (NSUInteger i = 0; i < FFChipCount(); i++) {
        CGRect cr = FFChipRect(i);
        CGRect abs = CGRectMake(cr.origin.x + CGRectGetMinX(panel) - 8,
                                cr.origin.y + CGRectGetMinY(panel) + 40,
                                cr.size.width, cr.size.height);
        if (CGRectContainsPoint(CGRectInset(abs, -2, -2), p)) return (NSInteger)i;
    }
    return -1;
}

- (UIInterfaceOrientation)orientation {
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]])
            return ((UIWindowScene *)s).interfaceOrientation;
    }
    return UIInterfaceOrientationLandscapeRight;
}

- (FFMarker *)markerAt:(CGPoint)p badge:(BOOL *)badge {
    for (FFMarker *m in [FFProfile shared].markers) {
        CGPoint c = [m center];
        if (CGRectContainsPoint(CGRectInset(FFDeleteBadge(c), -3, -3), p)) {
            if (badge) *badge = YES;
            return m;
        }
        if (m.type == FFMarkerTypeJoystick) {
            if (hypot(p.x - c.x, p.y - c.y) <= 62) return m;
            continue;
        }
        if (m.type == FFMarkerTypeFPS) {
            if (hypot(p.x - c.x, p.y - c.y) <= m.radius * [FFDevice size].width) return m;
            continue;
        }
        if (CGRectContainsPoint(CGRectInset(FFKeyMarkerRect(c), -6, -6), p)) return m;
    }
    return nil;
}

- (void)placeMarkerAt:(CGPoint)p {
    FFMarker *m = [FFMarker new];
    m.type = _newType;
    m.locked = NO;
    switch (_newType) {
        case FFMarkerTypeJoystick:
            m.label = @"ANALÓGICO"; m.radius = 0.115; break;
        case FFMarkerTypeFire:
            m.label = @"TIRO"; m.key = -1; m.radius = 0.055; m.locked = YES; break;
        case FFMarkerTypeSight:
            m.label = @"MIRA"; m.key = -2; m.radius = 0.050; m.locked = YES; break;
        default:
            m.label = @"TECLA"; m.radius = 0.050; break;
    }
    CGSize s = [FFDevice size];
    m.x = MIN(MAX(p.x, 24), s.width - 24) / s.width;
    m.y = MIN(MAX(p.y, 24), s.height - 24) / s.height;
    [[FFProfile shared].markers addObject:m];
    [[FFProfile shared] save];
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"place %ld", (long)_newType);
}

- (void)mappingButton:(NSInteger)b pressed:(BOOL)pressed {
    FFProfile *p = [FFProfile shared];
    CGPoint c = _cursor;

    if (!pressed) { _dragUID = nil; [p save]; return; }

    if (b == -2) {
        BOOL badge = NO;
        FFMarker *m = [self markerAt:c badge:&badge];
        if (m) {
            [p.markers removeObject:m];
            [p save];
        }
        return;
    }
    if (b != -1) return;

    for (NSUInteger i = 0; i < 4; i++) {
        if (!CGRectContainsPoint(FFMapChipRect(i), c)) continue;
        if (i == 0) { _palette = !_palette; FFLog(@"palette %d", _palette); }
        else if (i == 1) { [self resetProfile]; }
        else if (i == 2) { [p.markers removeAllObjects]; [p save]; }
        else { [self exitMapping]; }
        return;
    }

    if (_palette) {
        for (NSUInteger i = 0; i < 4; i++) {
            if (!CGRectContainsPoint(FFPaletteItemRect(i), c)) continue;
            _newType = (i == 0) ? FFMarkerTypeKey
                      : (i == 1) ? FFMarkerTypeJoystick
                      : (i == 2) ? FFMarkerTypeFire : FFMarkerTypeSight;
            return;
        }
    }

    BOOL badge = NO;
    FFMarker *m = [self markerAt:c badge:&badge];
    if (m) {
        if (badge) {
            [p.markers removeObject:m];
            [p save];
            return;
        }
        _dragUID = m.uid;
        CGPoint mc = [m center];
        _dragOffset = CGPointMake(mc.x - c.x, mc.y - c.y);
        return;
    }

    if (_palette) [self placeMarkerAt:c];
}

- (void)moved:(CGFloat)dx :(CGFloat)dy {
    /* Caminho de alta frequencia: marca no maximo um frame a cada 2 vsyncs. */
    [[FFOverlay shared] touch];
    [_lock lock];
    FFProfile *p = [FFProfile shared];

    CGFloat rx = dx, ry = dy;
    switch ([self orientation]) {
        case UIInterfaceOrientationLandscapeLeft:
            rx = dy; ry = -dx; break;
        case UIInterfaceOrientationLandscapeRight:
            rx = -dy; ry = dx; break;
        case UIInterfaceOrientationPortraitUpsideDown:
            rx = -dx; ry = -dy; break;
        default: break;
    }
    if (p.invertX) rx = -rx;
    if (p.invertY) ry = -ry;

    CGFloat sens = p.sensitivity * 1.35;
    CGSize s = [FFDevice size];

    if (_mapping) {
        if (_dragUID) {
            for (FFMarker *m in p.markers) {
                if (![m.uid isEqualToString:_dragUID]) continue;
                CGPoint np = CGPointMake(_cursor.x + rx + _dragOffset.x,
                                         _cursor.y + ry + _dragOffset.y);
                np.x = MIN(MAX(np.x, 20), s.width - 20);
                np.y = MIN(MAX(np.y, 20), s.height - 20);
                m.x = np.x / s.width;
                m.y = np.y / s.height;
                break;
            }
        }
        _cursor.x = MIN(MAX(_cursor.x + rx * sens, 0), s.width);
        _cursor.y = MIN(MAX(_cursor.y + ry * sens, 0), s.height);
        [_lock unlock];
        return;
    }

    if (_dragBall) {
        CGPoint b = CGPointMake(p.ballX * s.width + rx, p.ballY * s.height + ry);
        b.x = MIN(MAX(b.x, 26), s.width - 26);
        b.y = MIN(MAX(b.y, 26), s.height - 26);
        p.ballX = b.x / s.width;
        p.ballY = b.y / s.height;
        _cursor = b;
        [_lock unlock];
        return;
    }

    if (_fps) {
        _fpsAccum.x += rx * sens;
        _fpsAccum.y += ry * sens;
        [_lock unlock];
        return;
    }

    CGFloat nx = MIN(MAX(_cursor.x + rx * sens, 0), s.width);
    CGFloat ny = MIN(MAX(_cursor.y + ry * sens, 0), s.height);
    _cursor = CGPointMake(nx, ny);
    [_lock unlock];
}

- (void)button:(NSInteger)b pressed:(BOOL)pressed {
    [[FFOverlay shared] setNeedsFrame];
    FFProfile *p = [FFProfile shared];
    [_lock lock];

    if (_mapping) {
        [_lock unlock];
        [self mappingButton:b pressed:pressed];
        return;
    }

    if (b == -1 && !_fps && !_capturing) {
        if (pressed) {
            CGPoint ball = CGPointMake(p.ballX * [FFDevice size].width,
                                       p.ballY * [FFDevice size].height);
            if (CGRectContainsPoint(CGRectInset(FFBallRect(ball), -8, -8), _cursor)) {
                _dragBall = YES;
                _cursor = ball;
                [_lock unlock];
                return;
            }
            if (p.panelOpen) {
                if (CGRectContainsPoint(FFCloseRect(), _cursor)) {
                    p.panelOpen = NO;
                    [p save];
                    [_lock unlock];
                    return;
                }
                if (CGRectContainsPoint(FFPanelRect(), _cursor)) {
                    NSInteger chip = [self chipAt:_cursor];
                    [_lock unlock];
                    if (chip >= 0 && self.onChip) self.onChip(chip);
                    return;
                }
            }
        } else {
            if (_dragBall) {
                _dragBall = NO;
                p.panelOpen = YES;
                [p save];
                [_lock unlock];
                return;
            }
        }
    }

    if (pressed) [_buttons addObject:@(b)]; else [_buttons removeObject:@(b)];
    [_lock unlock];
}

/* Pre-condicao: _lock NAO esta travado. Mutacao de perfil fica no lock,
   o save (IO de disco) roda fora dele para nao travar o tick de 60 Hz. */
- (void)bindKey:(NSInteger)k {
    FFProfile *p = [FFProfile shared];

    [_lock lock];
    FFMarkerType type = _captureType;
    NSInteger step = _captureStep;
    [_lock unlock];

    if (type == FFMarkerTypeJoystick) {
        [_lock lock];
        FFMarker *target = nil;
        for (FFMarker *m in p.markers) if (m.type == FFMarkerTypeJoystick) { target = m; break; }
        if (!target) {
            target = [FFMarker new];
            target.type = FFMarkerTypeJoystick;
            target.label = @"ANALÓGICO";
            target.x = 0.106; target.y = 0.797; target.radius = 0.115;
            [p.markers addObject:target];
        }
        NSMutableArray *sl = [NSMutableArray arrayWithArray:target.slots ?: @[@0, @0, @0, @0]];
        while (sl.count < 4) [sl addObject:@0];
        if (step >= 0 && step < 4) sl[step] = @(k);
        target.slots = sl;
        step++;
        _captureStep = step;
        if (step >= 4) _capturing = NO;
        [_lock unlock];

        [p save];
        [[FFOverlay shared] setNeedsFrame];
        return;
    }

    if (type == FFMarkerTypeFPS) {
        [_lock lock];
        p.fpsKey = k;
        _capturing = NO;
        [_lock unlock];

        [p save];
        [[FFOverlay shared] setNeedsFrame];
        return;
    }

    [_lock lock];
    FFMarker *target = nil;
    for (FFMarker *m in p.markers) if (m.type == type && !m.locked) { target = m; break; }
    if (!target) {
        target = [FFMarker new];
        target.type = type;
        target.label = [FFMarker titleForType:type];
        target.x = 0.5; target.y = 0.5;
        target.radius = (type == FFMarkerTypeKey) ? 0.050 : 0.055;
        [p.markers addObject:target];
    }
    target.key = k;
    _capturing = NO;
    [_lock unlock];

    [p save];
    [[FFOverlay shared] setNeedsFrame];
    FFLog(@"bind %ld -> %ld", (long)type, (long)k);
}

- (void)key:(NSInteger)k pressed:(BOOL)pressed {
    [[FFOverlay shared] setNeedsFrame];
    [_lock lock];
    if (pressed && _capturing) {
        [_lock unlock];
        [self bindKey:k];
        return;
    }
    if (k == [FFProfile shared].fpsKey && pressed) {
        _fps = !_fps;
        _fpsAccum = CGPointZero;
        [_lock unlock];
        return;
    }
    if (pressed) [_keys addObject:@(k)]; else [_keys removeObject:@(k)];
    [_lock unlock];
}
@end

#pragma mark - SystemPointer

@implementation FFSystemPointer
+ (void)hide:(BOOL)hidden {
    static void *bs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bs = dlopen("/System/Library/PrivateFrameworks/BoardServices.framework/BoardServices", RTLD_NOW);
        FFLog(@"boardServices=%p", bs);
    });
    (void)bs;
    Class cls = NSClassFromString(@"BKSMousePointerService");
    if (!cls) return;
    id svc = [cls performSelector:NSSelectorFromString(@"sharedInstance")];
    if (!svc) return;
    for (NSString *n in @[@"setPointerHidden:", @"setHidden:", @"_setPointerHidden:"]) {
        SEL s = NSSelectorFromString(n);
        if ([svc respondsToSelector:s]) {
            ((void (*)(id, SEL, BOOL))[svc methodForSelector:s])(svc, s, hidden);
            return;
        }
    }
}
@end

#pragma mark - Launcher

@implementation FFLauncher

/* Deteccao por libproc: sem SBS, sem sysctl bruto, sem malloc de tamanho
   vindo do kernel. Cada etapa tem log para isolar queda. */
+ (BOOL)isRunning {
    static BOOL cached = NO;
    static CFTimeInterval stamp = 0;

    CFTimeInterval now = CACurrentMediaTime();
    if (stamp > 0 && now - stamp < 1.5) return cached;

    BOOL found = NO;
    @try {
        int cap = proc_listpids(FF_PROC_ALL_PIDS, 0, NULL, 0);
        FFLog(@"launcher: cap=%d", cap);
        if (cap > 0) {
            pid_t *pids = malloc((size_t)cap);
            FFLog(@"launcher: pids=%p", pids);
            if (pids) {
                int n = proc_listpids(FF_PROC_ALL_PIDS, 0, pids, cap);
                FFLog(@"launcher: n=%d", n);
                if (n > 0) {
                    int count = n / (int)sizeof(pid_t);
                    char name[64];
                    for (int i = 0; i < count && !found; i++) {
                        if (pids[i] <= 0) continue;
                        memset(name, 0, sizeof name);
                        if (proc_name(pids[i], name, (uint32_t)sizeof name) <= 0) continue;
                        if (strcmp(name, "FreeFire") == 0) found = YES;
                    }
                }
                free(pids);
            }
        }
    } @catch (NSException *e) {
        FFLog(@"EXC launcher: %@", e.reason);
    }

    FFLog(@"launcher: found=%d", found);
    cached = found;
    stamp = now;
    return found;
}

+ (void)launch {
    ff_resolve();
    if (pSBSLaunch) {
        @try {
            if (pSBSLaunch(CFSTR("com.dts.freefireth"), false) == 0) return;
        } @catch (NSException *e) { FFLog(@"EXC sbsLaunch: %@", e.reason); }
    }
    @try {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        if (wsCls) {
            id ws = ((id (*)(id, SEL))objc_msgSend)(wsCls, @selector(defaultWorkspace));
            if (ws) {
                ((void (*)(id, SEL, id))objc_msgSend)(ws,
                    @selector(openApplicationWithBundleID:), @"com.dts.freefireth");
                return;
            }
        }
    } @catch (NSException *e) {
        FFLog(@"EXC launch: %@", e.reason);
    }
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"freefire://"]
                                       options:@{} completionHandler:nil];
}
@end
