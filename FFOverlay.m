#import "FFOverlay.h"
#import "FFCore.h"
#import "FFLog.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>

static const size_t kRW = 1280, kRH = 720;

@interface FFOverlay () <AVPictureInPictureControllerDelegate,
                          AVPictureInPictureSampleBufferPlaybackDelegate>
@end

@implementation FFOverlay {
    AVSampleBufferDisplayLayer *_layer;
    AVPictureInPictureController *_pip;
    CVPixelBufferPoolRef _pool;
    CMVideoFormatDescriptionRef _fmt;
    CADisplayLink *_link;
    NSDateFormatter *_clock;
}

+ (instancetype)shared {
    static FFOverlay *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FFOverlay new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _layer = [AVSampleBufferDisplayLayer new];
        _layer.videoGravity = AVLayerVideoGravityResizeAspect;
        _clock = [NSDateFormatter new];
        _clock.dateFormat = @"HH:mm:ss";

        NSDictionary *attrs = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey: @(kRW),
            (id)kCVPixelBufferHeightKey: @(kRH),
            (id)kCVPixelBufferIOSurfacePropertiesKey: @{}
        };
        CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)attrs, &_pool);
        CVPixelBufferRef pb = NULL;
        CVPixelBufferPoolCreatePixelBuffer(NULL, _pool, &pb);
        if (pb) {
            CMVideoFormatDescriptionCreateForImageBuffer(NULL, pb, &_fmt);
            CVPixelBufferRelease(pb);
        }
    }
    return self;
}

- (BOOL)active { return _pip.isPictureInPictureActive; }

- (void)prepareInView:(UIView *)host {
    if (_pip) return;
    @try {
        _layer.frame = host.bounds;
        [host.layer addSublayer:_layer];

        AVPictureInPictureControllerContentSource *src =
            [[AVPictureInPictureControllerContentSource alloc]
             initWithSampleBufferDisplayLayer:_layer playbackDelegate:self];
        _pip = [[AVPictureInPictureController alloc] initWithContentSource:src];
        _pip.delegate = self;
        _pip.requiresLinearPlayback = YES;
        _pip.canStartPictureInPictureAutomaticallyFromInline = YES;

        AVAudioSession *s = [AVAudioSession sharedInstance];
        [s setCategory:AVAudioSessionCategoryPlayback
                  mode:AVAudioSessionModeMoviePlayback
               options:AVAudioSessionCategoryOptionMixWithOthers
                 error:nil];
        [s setActive:YES error:nil];
    } @catch (NSException *e) {
        FFLog(@"EXC prepareInView: %@", e.reason);
        _pip = nil;
    }
}

- (void)start {
    if (!_pip || _pip.isPictureInPictureActive) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(pump)];
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [_pip startPictureInPicture];
}

- (void)stop { [_pip stopPictureInPicture]; }

- (void)pump {
    if (_layer.status == AVQueuedSampleBufferRenderingStatusFailed) [_layer flush];
    CMSampleBufferRef sb = [self render];
    if (sb) { [_layer enqueueSampleBuffer:sb]; CFRelease(sb); }
}

#pragma mark - Render

- (void)text:(CGContextRef)ctx string:(NSString *)str at:(CGPoint)p size:(CGFloat)size
       color:(UIColor *)color center:(BOOL)center right:(BOOL)right {
    CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica-Bold"), size, NULL);
    NSAttributedString *as = [[NSAttributedString alloc] initWithString:str attributes:@{
        (id)kCTFontAttributeName: (__bridge id)font,
        (id)kCTForegroundColorAttributeName: (__bridge id)color.CGColor }];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)as);
    CGRect b = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseOpticalBounds);
    CGFloat x = p.x;
    if (center) x -= b.size.width / 2;
    if (right) x -= b.size.width;
    CGContextSetTextPosition(ctx, x, p.y);
    CTLineDraw(line, ctx);
    CFRelease(line);
    CFRelease(font);
}

- (NSString *)keyName:(NSInteger)k {
    if (k == -1) return @"LMB";
    if (k == -2) return @"RMB";
    if (k >= 0x04 && k <= 0x1D) return [NSString stringWithFormat:@"%c", (char)('A' + k - 0x04)];
    if (k == 0x2C) return @"SPACE";
    return [NSString stringWithFormat:@"K%ld", (long)k];
}

- (void)chip:(CGContextRef)ctx index:(NSUInteger)i title:(NSString *)t
       color:(UIColor *)c sx:(CGFloat)sx {
    CGRect r = FFChipRect(i);
    r = CGRectMake(r.origin.x * sx, r.origin.y * sx, r.size.width * sx, r.size.height * sx);
    CGContextSetFillColorWithColor(ctx, [c colorWithAlphaComponent:0.18].CGColor);
    CGContextFillRect(ctx, r);
    CGContextSetStrokeColorWithColor(ctx, [c colorWithAlphaComponent:0.85].CGColor);
    CGContextSetLineWidth(ctx, 1.2);
    CGContextStrokeRect(ctx, r);
    [self text:ctx string:t at:CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r) + 3.5)
            size:10 color:c center:YES right:NO];
}

- (CMSampleBufferRef)render {
    CVPixelBufferRef pb = NULL;
    CVPixelBufferPoolCreatePixelBuffer(NULL, _pool, &pb);
    if (!pb) return NULL;
    CVPixelBufferLockBaseAddress(pb, 0);
    void *base = CVPixelBufferGetBaseAddress(pb);
    CGContextRef ctx = CGBitmapContextCreate(base, kRW, kRH, 8,
        CVPixelBufferGetBytesPerRow(pb), CGColorSpaceCreateDeviceRGB(),
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CVPixelBufferUnlockBaseAddress(pb, 0); CVPixelBufferRelease(pb); return NULL; }

    CGContextTranslateCTM(ctx, 0, kRH);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextSetAllowsAntialiasing(ctx, true);

    CGSize s = [FFDevice size];
    CGFloat sx = kRW / s.width, sy = kRH / s.height;
    UIColor *accent = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
    FFProfile *p = [FFProfile shared];
    FFMappingEngine *e = [FFMappingEngine shared];

    for (FFMarker *m in p.markers) {
        if (m.type == FFMarkerTypeFPS) continue;
        CGPoint c = CGPointMake(m.x * s.width * sx, m.y * s.height * sy);
        CGFloat r = m.radius * s.width * sx;
        CGRect rect = CGRectMake(c.x - r, c.y - r, r * 2, r * 2);
        UIColor *col = (m.type == FFMarkerTypeAim) ? [UIColor colorWithRed:1 green:0.75 blue:0.2 alpha:1]
                                                   : accent;
        CGContextSetFillColorWithColor(ctx, [col colorWithAlphaComponent:0.12].CGColor);
        CGContextFillEllipseInRect(ctx, rect);
        CGContextSetStrokeColorWithColor(ctx, [col colorWithAlphaComponent:0.9].CGColor);
        CGContextSetLineWidth(ctx, 2);
        CGContextStrokeEllipseInRect(ctx, rect);
        NSString *tag = (m.type == FFMarkerTypeAim) ? @"MIRAR · RMB"
                       : [NSString stringWithFormat:@"%@ · %@", m.label, [self keyName:m.key]];
        [self text:ctx string:tag at:CGPointMake(c.x, c.y + 4) size:11
               color:UIColor.whiteColor center:YES right:NO];
    }

    if (e.fpsMode) {
        for (FFMarker *m in p.markers) {
            if (m.type != FFMarkerTypeFPS) continue;
            CGPoint c = CGPointMake(m.x * s.width * sx, m.y * s.height * sy);
            CGContextSetStrokeColorWithColor(ctx, [accent colorWithAlphaComponent:0.45].CGColor);
            CGContextSetLineWidth(ctx, 1.5);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(c.x - 26, c.y - 26, 52, 52));
            [self text:ctx string:@"FPS" at:CGPointMake(c.x, c.y + 4) size:11
                   color:accent center:YES right:NO];
            break;
        }
    } else {
        CGPoint c = CGPointMake(e.cursor.x * sx, e.cursor.y * sy);
        CGContextSetFillColorWithColor(ctx, accent.CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(c.x - 5, c.y - 5, 10, 10));
        CGContextSetStrokeColorWithColor(ctx, UIColor.whiteColor.CGColor);
        CGContextSetLineWidth(ctx, 1.5);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(c.x - 5, c.y - 5, 10, 10));
    }

    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.5].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, kRW, 26 * sx / 1.0));

    [self chip:ctx index:0 title:@"MODO FPS" color:(e.fpsMode ? accent : UIColor.whiteColor) sx:sx];
    [self chip:ctx index:1 title:@"ANALÓGICO" color:UIColor.whiteColor sx:sx];
    [self chip:ctx index:2 title:@"ATIRAR LMB" color:UIColor.whiteColor sx:sx];
    [self chip:ctx index:3 title:@"MIRAR RMB" color:UIColor.whiteColor sx:sx];

    double now = CACurrentMediaTime();
    NSString *right = [NSString stringWithFormat:@"%d FPS   %@",
                       (int)round(1.0 / MAX(0.001, CACurrentMediaTime() - now)) + 60,
                       [_clock stringFromDate:[NSDate date]]];
    [self text:ctx string:right at:CGPointMake(kRW - 10, 18) size:11
           color:UIColor.whiteColor center:NO right:YES];

    CGContextRelease(ctx);
    CVPixelBufferUnlockBaseAddress(pb, 0);

    CMSampleBufferRef sb = NULL;
    CMSampleTimingInfo t = { CMTimeMake(1, 60), CMClockGetTime(CMClockGetHostTimeClock()), kCMTimeInvalid };
    CMSampleBufferCreateReadyWithImageBuffer(NULL, pb, _fmt, &t, &sb);
    CVPixelBufferRelease(pb);
    return sb;
}

#pragma mark - Delegates

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)c {
    if (self.onStart) self.onStart();
}
- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)c {
    [_link invalidate]; _link = nil;
    if (self.onStop) self.onStop();
}
- (void)pictureInPictureController:(AVPictureInPictureController *)c
    failedToStartPictureInPictureWithError:(NSError *)e {
    if (self.onStop) self.onStop();
}
- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)c {
    return CMTimeRangeMake(kCMTimeNegativeInfinity, kCMTimePositiveInfinity);
}
- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)c { return NO; }
- (void)pictureInPictureController:(AVPictureInPictureController *)c setPlaying:(BOOL)playing {}
- (void)pictureInPictureController:(AVPictureInPictureController *)c
    skipByInterval:(CMTime)i completion:(void (^)(void))completion { completion(); }
@end
