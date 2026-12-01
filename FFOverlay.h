#import <UIKit/UIKit.h>
#import <AVKit/AVKit.h>

@interface FFOverlay : NSObject
@property (class, readonly) FFOverlay *shared;
@property (nonatomic, readonly) BOOL active;
@property (nonatomic, readonly) BOOL starting;
@property (nonatomic, readonly) BOOL possible;
@property (nonatomic, copy) void (^onStart)(void);
@property (nonatomic, copy) void (^onStop)(void);
- (void)prepareInView:(UIView *)host;
- (void)start;
- (void)stop;
- (void)setNeedsFrame;
- (void)touch;
@end
