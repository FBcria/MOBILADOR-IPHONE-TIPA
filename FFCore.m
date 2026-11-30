#import "FFCore.h"
#import "FFLog.h"
#import <QuartzCore/QuartzCore.h>
#import <GameController/GCMouse.h>
#import <GameController/GCKeyboard.h>
#import <sys/sysctl.h>
#import <dlfcn.h>
#import <objc/message.h>

static inline uint64_t ff_now(void) {
    return (uint64_t)(CACurrentMediaTime() * 1000000000.0);
}

typedef IOHIDEventSystemClientRef (*PFNCreate)(CFAllocatorRef, int, CFDictionaryRef);
typedef void (*PFNDispatch)(IOHIDEventSystemClientRef, IOHIDEventRef);
typedef void (*PFNSchedule)(IOHIDEventSystemClientRef, CFRunLoopRef, CFStringRef);
typedef IOHIDEventRef (*PFNCollection)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    uint32_t, uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
    boolean_t, boolean_t, uint32_t);
typedef IOHIDEventRef (*PFNFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
    uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
    boolean_t, boolean_t, uint32_t);
typedef void (*PFNAppend)(IOHIDEventRef, IOHIDEventRef);
typedef void (*PFNSetInt)(IOHIDEventRef, IOHIDEventField, int);
typedef void (*PFNSetSender)(IOHIDEventRef, uint64_t);
typedef int32_t (*PFNSBSPid)(CFStringRef);
typedef int32_t (*PFNSBSLaunch)(CFStringRef, Boolean);

static PFNCreate      pCreate;
static PFNDispatch    pDispatch;
static PFNSchedule    pSchedule;
static PFNCollection  pCollection;
static PFNFinger      pFinger;
static PFNAppend      pAppend;
static PFNSetInt      pSetInt;
static PFNSetSender   pSetSender;
static PFNSBSPid      pSBSProcessID;
static PFNSBSLaunch   pSBSLaunch;

static void ff_resolve(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pCreate       = (PFNCreate)dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientCreateWithType");
        pDispatch     = (PFNDispatch)dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientDispatchEvent");
        pSchedule     = (PFNSchedule)dlsym(RTLD_DEFAULT, "IOHIDEventSystemClientScheduleWithRunLoop");
        pCollection   = (PFNCollection)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerEvent");
        pFinger       = (PFNFinger)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerFingerEvent");
        pAppend       = (PFNAppend)dlsym(RTLD_DEFAULT, "IOHIDEventAppendEvent");
        pSetInt       = (PFNSetInt)dlsym(RTLD_DEFAULT, "IOHIDEventSetIntegerValue");
        pSetSender    = (PFNSetSender)dlsym(RTLD_DEFAULT, "IOHIDEventSetSenderID");
        pSBSProcessID = (PFNSBSPid)dlsym(RTLD_DEFAULT, "SBSProcessIDForDisplayIdentifier");
        pSBSLaunch    = (PFNSBSLaunch)dlsym(RTLD_DEFAULT, "SBSLaunchApplicationWithIdentifier");
    });
}

#pragma mark - Marker

@implementation FFMarker
- (instancetype)init {
    if ((self = [super init])) { _uid = [NSUUID UUID].UUIDString; _radius = 0.055; }
    return self;
}
- (CGPoint)center {
    CGSize s = [FFDevice size];
    return CGPointMake(self.x * s.width, self.y * s.height);
}
- (NSDictionary *)dict {
    return @{ @"uid": self.uid, @"type": @(self.type), @"key": @(self.key),
              @"label": self.label ?: @"", @"x": @(self.x), @"y": @(self.y), @"r": @(self.radius) };
}
+ (instancetype)fromDict:(NSDictionary *)d {
    FFMarker *m = [FFMarker new];
    m.uid = d[@"uid"]; m.type = [d[@"type"] integerValue];
    m.key = [d[@"key"] integerValue]; m.label = d[@"label"];
    m.x = [d[@"x"] doubleValue]; m.y = [d[@"y"] doubleValue];
    m.radius = [d[@"r"] doubleValue];
    return m;
}
+ (NSString *)titleForType:(FFMarkerType)t {
    switch (t) {
        case FFMarkerTypeTap: return @"TOQUE";
        case FFMarkerTypeHold: return @"SEGURAR";
        case FFMarkerTypeJoystick: return @"ANALÓGICO";
        default: return @"FPS";
    }
}
@end

#pragma mark - Profile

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
    FFProfile *p = [FFProfile new];
    p.markers = [NSMutableArray array];
    for (NSDictionary *md in j[@"markers"]) [p.markers addObject:[FFMarker fromDict:md]];
    p.sensitivity = [j[@"sensitivity"] doubleValue] ?: 1.0;
    p.fpsKey = [j[@"fpsKey"] integerValue];
    p.jitter = [j[@"jitter"] boolValue];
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
    p.jitter = YES;
    void (^add)(FFMarkerType, NSInteger, NSString *, CGFloat, CGFloat, CGFloat) =
    ^(FFMarkerType t, NSInteger k, NSString *l, CGFloat x, CGFloat y, CGFloat r) {
        FFMarker *m = [FFMarker new];
        m.type = t; m.key = k; m.label = l; m.x = x; m.y = y; m.radius = r;
        [p.markers addObject:m];
    };
    add(FFMarkerTypeJoystick, 0x1A, @"ANDAR",  0.106, 0.797, 0.115);
    add(FFMarkerTypeHold,    -1,   @"ATIRAR", 0.882, 0.724, 0.070);
    add(FFMarkerTypeTap,     0x14, @"MIRA",   0.812, 0.800, 0.055);
    add(FFMarkerTypeTap,     0x2C, @"PULO",   0.945, 0.640, 0.050);
    add(FFMarkerTypeTap,     0x1B, @"AGACHAR",0.945, 0.760, 0.050);
    add(FFMarkerTypeTap,     0x0D, @"RECARREGAR", 0.760, 0.660, 0.050);
    add(FFMarkerTypeTap,     0x08, @"MAPA",   0.900, 0.130, 0.040);
    add(FFMarkerTypeFPS,     0,    @"FPS",    0.500, 0.480, 0.360);
    return p;
}

- (void)save {
    NSMutableArray *arr = [NSMutableArray array];
    for (FFMarker *m in self.markers) [arr addObject:[m dict]];
    NSDictionary *j = @{ @"markers": arr, @"sensitivity": @(self.sensitivity),
                         @"fpsKey": @(self.fpsKey), @"jitter": @(self.jitter) };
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
    return CGPointMake(p.x + (CGFloat)random() / RAND_MAX - 0.5,
                       p.y + (CGFloat)random() / RAND_MAX - 0.5);
}
+ (CGFloat)pressure { return 0.85f + 0.15f * ((CGFloat)random() / RAND_MAX); }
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
        if (pCreate) {
            _client = pCreate(kCFAllocatorDefault, kIOHIDEventSystemClientTypeMonitor, NULL);
            if (_client && pSchedule)
                pSchedule(_client, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
        }
        FFLog(@"injector client=%p finger=%p", _client, pFinger);
    }
    return self;
}

- (BOOL)ready { return _client != NULL && pFinger != NULL && pDispatch != NULL; }

- (IOHIDEventRef)fingerWithID:(int)fid point:(CGPoint)p mask:(uint32_t)mask down:(BOOL)down {
    if (!pFinger) return NULL;
    CGPoint n = CGPointMake(p.x * [FFDevice scale], p.y * [FFDevice scale]);
    IOHIDEventRef f = pFinger(kCFAllocatorDefault, ff_now(), fid, fid, mask, 0,
        n.x, n.y, 0, [FFHumanizer pressure], 0, down, true, 0);
    if (!f) return NULL;
    if (pSetInt) pSetInt(f, kIOHIDEventFieldDigitizerIsDisplayIntegrated, 1);
    if (pSetSender) pSetSender(f, 0x0000000C00000000ULL | 0x80000000ULL | (uint64_t)fid);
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

    if (pSetSender) pSetSender(col, 0x0000000C00000000ULL | 0x80000000ULL);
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
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @try {
                [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
            } @catch (NSException *e) {}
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

- (void)start {
    if (_running) return;
    _running = YES;
    _cursor = CGPointMake([FFDevice size].width / 2, [FFDevice size].height / 2);
    _timer = [NSTimer timerWithTimeInterval:1.0 / 60.0 repeats:YES block:^(NSTimer *t) { [self tick]; }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)stop {
    _running = NO;
    [_timer invalidate]; _timer = nil;
    [[FFTouchInjector shared] releaseAll];
    [_keys removeAllObjects]; [_buttons removeAllObjects]; _fps = NO;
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
    FFProfile *p = [FFProfile shared];
    CGSize s = [FFDevice size];

    CGFloat vx = 0, vy = 0;
    if ([_keys containsObject:@(0x1A)]) vx -= 1;
    if ([_keys containsObject:@(0x07)]) vx += 1;
    if ([_keys containsObject:@(0x16)]) vy -= 1;
    if ([_keys containsObject:@(0x14)]) vy += 1;

    if (vx || vy) {
        for (FFMarker *m in p.markers) {
            if (m.type != FFMarkerTypeJoystick) continue;
            CGFloat len = hypot(vx, vy);
            CGFloat r = m.radius * s.width;
            CGPoint c = [m center];
            out[@1] = [NSValue valueWithCGPoint:
                       CGPointMake(c.x + vx / len * r, c.y + vy / len * r)];
            break;
        }
    }

    for (FFMarker *m in p.markers) {
        if (m.type == FFMarkerTypeHold && [_buttons containsObject:@(m.key)]) {
            out[@2] = [NSValue valueWithCGPoint:[m center]];
        }
    }

    NSInteger idx = 0;
    for (FFMarker *m in p.markers) {
        if (m.type == FFMarkerTypeTap && [_keys containsObject:@(m.key)]) {
            out[@(10 + idx)] = [NSValue valueWithCGPoint:[m center]];
        }
        idx++;
    }

    if (_fps) {
        for (FFMarker *m in p.markers) {
            if (m.type != FFMarkerTypeFPS) continue;
            CGFloat r = m.radius * s.width;
            CGPoint c = [m center];
            if (hypot(_fpsAccum.x, _fpsAccum.y) > r) _fpsAccum = CGPointZero;
            out[@3] = [NSValue valueWithCGPoint:
                       CGPointMake(c.x + _fpsAccum.x, c.y + _fpsAccum.y)];
            break;
        }
    } else if ([_buttons containsObject:@(-1)]) {
        out[@9] = [NSValue valueWithCGPoint:[FFHumanizer jitter:_cursor]];
    }

    return out;
}

- (void)moved:(CGFloat)dx :(CGFloat)dy {
    [_lock lock];
    CGFloat sens = [FFProfile shared].sensitivity * 1.35;
    if (_fps) {
        _fpsAccum.x += dx * sens; _fpsAccum.y += dy * sens;
        [_lock unlock]; return;
    }
    CGSize s = [FFDevice size];
    CGFloat nx = MIN(MAX(_cursor.x + dx * sens, 0), s.width);
    CGFloat ny = MIN(MAX(_cursor.y + dy * sens, 0), s.height);
    _cursor = CGPointMake(nx, ny);
    [_lock unlock];
}

- (void)button:(NSInteger)b pressed:(BOOL)pressed {
    [_lock lock];
    if (pressed) [_buttons addObject:@(b)]; else [_buttons removeObject:@(b)];
    [_lock unlock];
}

- (void)key:(NSInteger)k pressed:(BOOL)pressed {
    [_lock lock];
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

+ (BOOL)isRunning {
    static BOOL cached = NO;
    static CFTimeInterval stamp = 0;

    CFTimeInterval now = CACurrentMediaTime();
    if (stamp > 0 && now - stamp < 1.0) return cached;

    BOOL found = NO;
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;

    if (sysctl(mib, 4, NULL, &size, NULL, 0) == 0 && size > 0) {
        struct kinfo_proc *procs = malloc(size);
        if (procs) {
            if (sysctl(mib, 4, procs, &size, NULL, 0) == 0) {
                size_t count = size / sizeof(struct kinfo_proc);
                for (size_t i = 0; i < count; i++) {
                    const char *name = procs[i].kp_proc.p_comm;
                    if (name && strcmp(name, "FreeFire") == 0) { found = YES; break; }
                }
            }
            free(procs);
        }
    }

    cached = found;
    stamp = now;
    return found;
}

+ (void)launch {
    FFLog(@"launch pedido");
    ff_resolve();
    if (pSBSLaunch && pSBSLaunch(CFSTR("com.dts.freefireth"), false) == 0) {
        FFLog(@"launch via SBS");
        return;
    }
    @try {
        Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
        if (wsCls) {
            id ws = ((id (*)(id, SEL))objc_msgSend)(wsCls, @selector(defaultWorkspace));
            if (ws) {
                ((void (*)(id, SEL, id))objc_msgSend)(ws,
                    @selector(openApplicationWithBundleID:), @"com.dts.freefireth");
                FFLog(@"launch via workspace");
                return;
            }
        }
    } @catch (NSException *e) {
        FFLog(@"EXC launch: %@", e.reason);
    }
    FFLog(@"launch via URL");
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"freefire://"]
                                       options:@{} completionHandler:nil];
}
@end
