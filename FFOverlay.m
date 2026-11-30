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

- (BOOL)active {
    return _pip.isPictureInPictureActive;
}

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

- (void)stop {
    [_pip stopPictureInPicture];
}

- (void)pump {
    if (_layer.status == AVQueuedSampleBufferRenderingStatusFailed) [_layer flush];
    CMSampleBufferRef sb = [self render];
    if (sb) {
        [_layer enqueueSampleBuffer:sb];
        CFRelease(sb);
    }
}

#pragma mark - Texto

- (void)text:(CGContextRef)ctx string:(NSString *)str at:(CGPoint)p size:(CGFloat)size
       color:(UIColor *)color center:(BOOL)center right:(BOOL)right {
    if (str.length == 0) return;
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

#pragma mark - Painel

- (void)drawPanel:(CGContextRef)ctx sx:(CGFloat)sx sy:(CGFloat)sy accent:(UIColor *)accent {
    CGRect r = FFPanelRect();
    CGRect pr = CGRectMake(r.origin.x * sx, r.origin.y * sy,
                           r.size.width * sx, r.size.height * sy);

    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:pr cornerRadius:16 * sx];
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.04 alpha:0.94].CGColor);
    CGContextAddPath(ctx, path.CGPath);
    CGContextFillPath(ctx);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:0.12].CGColor);
    CGContextSetLineWidth(ctx, 1.5);
    CGContextAddPath(ctx, path.CGPath);
    CGContextStrokePath(ctx);

    CGFloat pad = 16 * sx;
    CGFloat hy = CGRectGetMinY(pr) + 30 * sy;

    CGContextSetFillColorWithColor(ctx, accent.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMinX(pr) + pad, hy - 4, 8, 8));
    [self text:ctx string:@"FF EXTERNAL"
            at:CGPointMake(CGRectGetMinX(pr) + pad + 14, hy + 4)
            size:13 color:accent center:NO right:NO];

    FFMappingEngine *e = [FFMappingEngine shared];
    NSString *state = e.capturing ? @"ESCOLHA A TECLA"
                                 : (e.fpsMode ? @"FPS ON" : @"FPS OFF");
    [self text:ctx string:state at:CGPointMake(CGRectGetMidX(pr), hy + 4)
            size:12 color:UIColor.whiteColor center:YES right:NO];
    [self text:ctx string:[_clock stringFromDate:[NSDate date]]
            at:CGPointMake(CGRectGetMaxX(pr) - 58 * sx, hy + 4)
            size:12 color:UIColor.whiteColor center:NO right:YES];

    CGRect xr = FFCloseRect();
    xr = CGRectMake(xr.origin.x * sx, xr.origin.y * sy,
                    xr.size.width * sx, xr.size.height * sy);
    [self text:ctx string:@"X" at:CGPointMake(CGRectGetMidX(xr), CGRectGetMidY(xr) + 6)
            size:18 color:UIColor.whiteColor center:YES right:NO];

    for (NSUInteger i = 0; i < FFChipCount(); i++) {
        NSString *t = @[@"MODO FPS", @"ANALÓGICO", @"ATIRAR LMB", @"MIRAR RMB"][i];
        UIColor *c = (i == 0 && e.fpsMode) ? accent : UIColor.whiteColor;

        CGRect cr = FFChipRect(i);
        cr = CGRectMake(cr.origin.x * sx + CGRectGetMinX(pr) - 8 * sx,
                        cr.origin.y * sy + CGRectGetMinY(pr) + 40 * sy,
                        cr.size.width * sx, cr.size.height * sy);

        UIBezierPath *cp = [UIBezierPath bezierPathWithRoundedRect:cr cornerRadius:7 * sx];
        CGContextSetFillColorWithColor(ctx, [c colorWithAlphaComponent:0.16].CGColor);
        CGContextAddPath(ctx, cp.CGPath);
        CGContextFillPath(ctx);
        CGContextSetStrokeColorWithColor(ctx, [c colorWithAlphaComponent:0.8].CGColor);
        CGContextSetLineWidth(ctx, 1.2);
        CGContextAddPath(ctx, cp.CGPath);
        CGContextStrokePath(ctx);

        [self text:ctx string:t at:CGPointMake(CGRectGetMidX(cr), CGRectGetMidY(cr) + 4)
                size:10 color:c center:YES right:NO];
    }

    NSArray *lines = @[
        [NSString stringWithFormat:@"Bridge: %@",
            [FFTouchInjector shared].ready ? @"OK" : @"FALHA"],
        [NSString stringWithFormat:@"senderID: 0x%llx",
            [FFTouchInjector shared].senderID],
        [NSString stringWithFormat:@"Marcadores: %lu",
            (unsigned long)[FFProfile shared].markers.count],
        [NSString stringWithFormat:@"Tecla FPS: %@",
            [self keyName:[FFProfile shared].fpsKey]]
    ];
    CGFloat ly = CGRectGetMaxY(pr) - 92 * sy;
    for (NSString *l in lines) {
        [self text:ctx string:l at:CGPointMake(CGRectGetMinX(pr) + pad, ly)
                size:12 color:[UIColor colorWithWhite:1 alpha:0.72] center:NO right:NO];
        ly += 20 * sy;
    }
}

#pragma mark - Render

- (CMSampleBufferRef)render {
    CVPixelBufferRef pb = NULL;
    CVPixelBufferPoolCreatePixelBuffer(NULL, _pool, &pb);
    if (!pb) return NULL;

    CVPixelBufferLockBaseAddress(pb, 0);
    void *base = CVPixelBufferGetBaseAddress(pb);
    CGContextRef ctx = CGBitmapContextCreate(base, kRW, kRH, 8,
        CVPixelBufferGetBytesPerRow(pb), CGColorSpaceCreateDeviceRGB(),
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) {
        CVPixelBufferUnlockBaseAddress(pb, 0);
        CVPixelBufferRelease(pb);
        return NULL;
    }

    CGContextTranslateCTM(ctx, 0, kRH);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextSetAllowsAntialiasing(ctx, true);

    CGSize s = [FFDevice size];
    CGFloat sx = kRW / s.width;
    CGFloat sy = kRH / s.height;
    UIColor *accent = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
    FFProfile *p = [FFProfile shared];
    FFMappingEngine *e = [FFMappingEngine shared];

    for (FFMarker *m in p.markers) {
        if (m.type == FFMarkerTypeFPS) continue;
        CGPoint c = CGPointMake(m.x * s.width * sx, m.y * s.height * sy);
        CGFloat r = m.radius * s.width * sx;
        CGRect rect = CGRectMake(c.x - r, c.y - r, r * 2, r * 2);
        UIColor *col = (m.type == FFMarkerTypeAim)
            ? [UIColor colorWithRed:1 green:0.75 blue:0.2 alpha:1]
            : accent;

        CGContextSetFillColorWithColor(ctx, [col colorWithAlphaComponent:0.12].CGColor);
        CGContextFillEllipseInRect(ctx, rect);
        CGContextSetStrokeColorWithColor(ctx, [col colorWithAlphaComponent:0.9].CGColor);
        CGContextSetLineWidth(ctx, 2);
        CGContextStrokeEllipseInRect(ctx, rect);

        NSString *tag = (m.type == FFMarkerTypeAim)
            ? @"MIRAR · RMB"
            : [NSString stringWithFormat:@"%@ · %@", m.label, [self keyName:m.key]];
        [self text:ctx string:tag at:CGPointMake(c.x, c.y + 4)
                size:11 color:UIColor.whiteColor center:YES right:NO];
    }

    if (e.fpsMode) {
        for (FFMarker *m in p.markers) {
            if (m.type != FFMarkerTypeFPS) continue;
            CGPoint c = CGPointMake(m.x * s.width * sx, m.y * s.height * sy);
            CGContextSetStrokeColorWithColor(ctx, [accent colorWithAlphaComponent:0.45].CGColor);
            CGContextSetLineWidth(ctx, 1.5);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(c.x - 26, c.y - 26, 52, 52));
            break;
        }
    }

    if (p.panelOpen) {
        [self drawPanel:ctx sx:sx sy:sy accent:accent];
    } else {
        CGPoint b = CGPointMake(p.ballX * s.width * sx, p.ballY * s.height * sy);
        CGFloat br = 24 * sx;
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.55].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(b.x - br, b.y - br, br * 2, br * 2));
        CGContextSetStrokeColorWithColor(ctx, accent.CGColor);
        CGContextSetLineWidth(ctx, 2);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(b.x - br, b.y - br, br * 2, br * 2));
        CGContextSetFillColorWithColor(ctx, accent.CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(b.x - 7, b.y - 7, 14, 14));
    }

    if (!e.fpsMode) {
        CGPoint c = CGPointMake(e.cursor.x * sx, e.cursor.y * sy);
        CGContextSetFillColorWithColor(ctx, accent.CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(c.x - 5, c.y - 5, 10, 10));
        CGContextSetStrokeColorWithColor(ctx, UIColor.whiteColor.CGColor);
        CGContextSetLineWidth(ctx, 1.5);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(c.x - 5, c.y - 5, 10, 10));
    }

    CGContextRelease(ctx);
    CVPixelBufferUnlockBaseAddress(pb, 0);

    CMSampleBufferRef sb = NULL;
    CMSampleTimingInfo t = {
        CMTimeMake(1, 60),
        CMClockGetTime(CMClockGetHostTimeClock()),
        kCMTimeInvalid
    };
    CMSampleBufferCreateReadyWithImageBuffer(NULL, pb, _fmt, &t, &sb);
    CVPixelBufferRelease(pb);
    return sb;
}

#pragma mark - Delegates

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)c {
    if (self.onStart) self.onStart();
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)c {
    [_link invalidate];
    _link = nil;
    if (self.onStop) self.onStop();
}

- (void)pictureInPictureController:(AVPictureInPictureController *)c
    failedToStartPictureInPictureWithError:(NSError *)e {
    FFLog(@"PiP falhou: %@", e);
    if (self.onStop) self.onStop();
}

- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)c {
    return CMTimeRangeMake(kCMTimeNegativeInfinity, kCMTimePositiveInfinity);
}

- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)c {
    return NO;
}

- (void)pictureInPictureController:(AVPictureInPictureController *)c setPlaying:(BOOL)playing {}

- (void)pictureInPictureController:(AVPictureInPictureController *)c
    skipByInterval:(CMTime)i completion:(void (^)(void))completion {
    completion();
}
@end
