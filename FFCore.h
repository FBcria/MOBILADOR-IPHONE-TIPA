#import <UIKit/UIKit.h>
#import <GameController/GameController.h>
#import "Bridge.h"

typedef NS_ENUM(NSInteger, FFMarkerType) {
    FFMarkerTypeTap, FFMarkerTypeHold, FFMarkerTypeJoystick, FFMarkerTypeFPS
};

@interface FFMarker : NSObject
@property (nonatomic, copy) NSString *uid;
@property (nonatomic) FFMarkerType type;
@property (nonatomic) NSInteger key;
@property (nonatomic, copy) NSString *label;
@property (nonatomic) CGFloat x, y, radius;
- (CGPoint)center;
- (NSDictionary *)dict;
+ (instancetype)fromDict:(NSDictionary *)d;
+ (NSString *)titleForType:(FFMarkerType)t;
@end

@interface FFProfile : NSObject
@property (nonatomic, strong) NSMutableArray<FFMarker *> *markers;
@property (nonatomic) CGFloat sensitivity;
@property (nonatomic) NSInteger fpsKey;
@property (nonatomic) BOOL jitter;
+ (instancetype)shared;
+ (instancetype)makeDefault;
- (void)save;
@end

@interface FFDevice : NSObject
+ (CGSize)size;
+ (CGFloat)scale;
@end

@interface FFHumanizer : NSObject
+ (CGPoint)jitter:(CGPoint)p;
+ (CGFloat)pressure;
+ (NSTimeInterval)delay;
@end

@interface FFTouchInjector : NSObject
@property (class, readonly) FFTouchInjector *shared;
@property (nonatomic, readonly) BOOL ready;
- (void)apply:(NSDictionary<NSNumber *, NSValue *> *)desired;
- (void)releaseAll;
@end

@interface FFInputMonitor : NSObject
@property (class, readonly) FFInputMonitor *shared;
@property (nonatomic, copy) void (^onMouseMove)(CGFloat dx, CGFloat dy);
@property (nonatomic, copy) void (^onMouseButton)(NSInteger button, BOOL pressed);
@property (nonatomic, copy) void (^onKey)(NSInteger usage, BOOL pressed);
@end

@interface FFMappingEngine : NSObject
@property (class, readonly) FFMappingEngine *shared;
@property (nonatomic, readonly) CGPoint cursor;
@property (nonatomic, readonly) BOOL fpsMode;
@property (nonatomic, readonly) BOOL running;
@property (nonatomic, copy) void (^onFrame)(void);
- (void)start;
- (void)stop;
@end

@interface FFSystemPointer : NSObject
+ (void)hide:(BOOL)hidden;
@end

@interface FFLauncher : NSObject
+ (BOOL)isRunning;
+ (void)launch;
@end
