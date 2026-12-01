#import "FFOverlay.h"
#import "FFCore.h"
#import "FFLog.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>

static const size_t kRW = 1280, kRH = 720;

/* Intervalo minimo, em vsyncs, entre dois redesenhos disparados por input. */
static const NSInteger kInputFrameGap = 2;

/* CoreMedia nao esta carregada no init: dlsym(RTLD_DEFAULT) da NULL.
   Handle vem de dlopen. */
typedef OSStatus (*PFNSetAttachments)(CMSampleBufferRef, CFDictionaryRef, uint32_t);
static PFNSetAttachments pSetAttachments;

static void ff_resolve_coremedia(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/Frameworks/CoreMedia.framework/CoreMedia", RTLD_NOW);
        if (h) pSetAttachments = (PFNSetAttachments)dlsym(h, "CMSampleBufferSetAttachments");
        FFLog(@"coremedia=%p setAtt=%p", h, pSetAttachments);
    });
}

/* timebase e readonly no protocolo; a escrita e por setTimebase:. */
@interface AVSampleBufferDisplayLayer (FFTimebase)
- (void)setTimebase:(CMTimebaseRef)timebase;
@end

@interface FFOverlay () <AVPictureInPictureControllerDelegate,
                          AVPictureInPictureSampleBufferPlaybackDelegate>
- (BOOL)layerReady;
@end

@implementation FFOverlay {
    AVSampleBufferDisplayLayer *_layer;
    AVPictureInPictureController *_pip;
    CVPixelBufferPoolRef _pool;
    CMVideoFormatDescriptionRef _fmt;
    CGColorSpaceRef _cs;
    CADisplayLink *_link;
    NSDateFormatter *_clock;
    __weak UIView *_host;
    BOOL _starting;
    BOOL _dirty;
    NSUInteger _tick;
    NSInteger _touchAt;
    NSInteger _tries;
}

+ (instancetype)shared {
    static FFOverlay *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FFOverlay new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        ff_resolve_coremedia();
        _layer = [AVSampleBufferDisplayLayer new];
        _layer.videoGravity = AVLayerVideoGravityResizeAspect;
        _layer.frame = CGRectMake(0, 0, kRW, kRH);
        _clock = [NSDateFormatter new];
        _clock.dateFormat = @"HH:mm:ss";
        _touchAt = -1000;

        /* Um colorspace por vida do overlay, nao um por frame. */
        _cs = CGColorSpaceCreateDeviceRGB();
        if (!_cs) FFLog(@"overlay: colorspace nulo");

        NSDictionary *attrs = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey: @(kRW),
            (id)kCVPixelBufferHeightKey: @(kRH),
            (id)kCVPixelBufferCGImageCompatibilityKey: @YES,
            (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES,
            (id)kCVPixelBufferIOSurfacePropertiesKey: @{}
        };
        CVReturn r = CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)attrs, &_pool);
        FFLog(@"overlay init pool=%p ret=%d", _pool, (int)r);
        [self format];
    }
    return self;
}

- (void)dealloc {
    if (_cs) CGColorSpaceRelease(_cs);
    if (_pool) CVPixelBufferPoolRelease(_pool);
    if (_fmt) CFRelease(_fmt);
}

- (BOOL)active { return _pip.isPictureInPictureActive; }
- (BOOL)starting { return _starting; }
- (BOOL)possible { return _pip.isPictureInPicturePossible; }

/* AVSampleBufferDisplayLayer nao tem isReadyForDisplay (isso e do AVPlayerLayer).
   A prontidao vem do status do protocolo AVQueuedSampleBufferRendering. */
- (BOOL)layerReady {
    return _layer.status == AVQueuedSampleBufferRenderingStatusRendering;
}

/* Redesenho imediato: transicoes de estado, painel, mapeador. */
- (void)setNeedsFrame { _dirty = YES; }

/* Redesenho vindo de input continuo: no maximo um a cada kInputFrameGap
   vsyncs, e nunca repetido dentro do mesmo frame. */
- (void)touch {
    NSInteger now = (NSInteger)_tick;
    if (now - _touchAt < kInputFrameGap) return;
    _touchAt = now;
    _dirty = YES;
}

- (CMVideoFormatDescriptionRef)format {
    if (_fmt) return _fmt;
    NSDictionary *ext = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferWidthKey: @(kRW),
        (id)kCVPixelBufferHeightKey: @(kRH)
    };
    OSStatus st = CMVideoFormatDescriptionCreate(NULL, kCVPixelFormatType_32BGRA,
        (int32_t)kRW, (int32_t)kRH, (__bridge CFDictionaryRef)ext, &_fmt);
    FFLog(@"overlay format=%p status=%d", _fmt, (int)st);
    return _fmt;
}

- (void)prepareInView:(UIView *)host {
    _host = host;
    _dirty = YES;
    @try {
        if (!_layer.superlayer && host) {
            _layer.frame = host.bounds;
            [host.layer addSublayer:_layer];
            FFLog(@"layer anexada");
        }
        if (_pip) return;
        if (![AVPictureInPictureController isPictureInPictureSupported]) {
            FFLog(@"PiP nao suportado");
            return;
        }

        AVPictureInPictureControllerContentSource *src =
            [[AVPictureInPictureControllerContentSource alloc]
             initWithSampleBufferDisplayLayer:_layer playbackDelegate:self];
        _pip = [[AVPictureInPictureController alloc] initWithContentSource:src];
        _pip.delegate = self;
        _pip.requiresLinearPlayback = YES;
        _pip.canStartPictureInPictureAutomaticallyFromInline = NO;
        FFLog(@"pip criado = %p", _pip);
    } @catch (NSException *e) {
        FFLog(@"EXC prepareInView: %@ | %@", e.name, e.reason);
        _pip = nil;
    }

    /* Layer vazia com PiP inline criado e instavel: enche a fila ja aqui. */
    if (_layer.superlayer) {
        for (int i = 0; i < 2; i++) { _dirty = YES; [self pump]; }
        FFLog(@"warmup ready=%d", (int)[self layerReady]);
    }
}

- (void)start {
    if (_starting) return;
    if (_pip.isPictureInPictureActive) return;

    if (!_pip) {
        [self prepareInView:_host];
        if (!_pip) {
            FFLog(@"start abortado: pip nulo");
            [self failStart:@"pip nulo"];
            return;
        }
    }

    _starting = YES;
    _tries = 0;
    _dirty = YES;
    [FFProfile shared].panelOpen = NO;
    [[FFProfile shared] save];

    AVAudioSession *s = [AVAudioSession sharedInstance];
    [s setCategory:AVAudioSessionCategoryPlayback
              mode:AVAudioSessionModeMoviePlayback
           options:AVAudioSessionCategoryOptionMixWithOthers
             error:nil];
    [s setActive:YES error:nil];

    [_link invalidate];
    _link = nil;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(pump)];
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];

    /* Aquece a layer: sem frame renderizado o PiP nunca fica possivel. */
    [self pump];
    [self pump];
    [self pump];

    FFLog(@"start: aquecendo (ready=%d)", (int)[self layerReady]);
    [self attemptStart];

    __weak typeof(self) w = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (w.starting && !w.active) {
            FFLog(@"start: watchdog estourou");
            [w failStart:@"watchdog"];
        }
    });
}

- (void)attemptStart {
    if (!_starting) return;
    if (!_pip) { [self failStart:@"pip sumiu"]; return; }
    if (_pip.isPictureInPictureActive) { _starting = NO; return; }

    if (_pip.isPictureInPicturePossible && [self layerReady]) {
        FFLog(@"start: possivel na tentativa %ld, chamando startPictureInPicture", (long)_tries);
        @try {
            [_pip startPictureInPicture];
        } @catch (NSException *e) {
            FFLog(@"EXC startPictureInPicture: %@ | %@", e.name, e.reason);
            [self failStart:@"excecao"];
        }
        return;
    }

    if (_tries >= 16) {
        FFLog(@"start: nunca ficou possivel (possible=%d ready=%d)",
              (int)_pip.isPictureInPicturePossible, (int)[self layerReady]);
        [self failStart:@"nao possivel"];
        return;
    }
    _tries++;
    __weak typeof(self) w = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [w attemptStart]; });
}

/* Para o loop e deixa a layer limpa: sem buffers presos e sem timebase,
   a proxima tentativa nao herda um render travado. Sem timebase a layer
   tambem exibe cada frame assim que ele entra na fila. */
- (void)teardownLayer {
    [_link invalidate];
    _link = nil;
    @try {
        if ([_layer respondsToSelector:@selector(setTimebase:)]) [_layer setTimebase:NULL];
    } @catch (NSException *e) {}
    @try { [_layer flush]; } @catch (NSException *e) {}
    _dirty = YES;
}

- (void)failStart:(NSString *)why {
    _starting = NO;
    [self teardownLayer];
    [FFProfile shared].panelOpen = NO;
    FFLog(@"start falhou: %@", why);
    if (self.onStop) self.onStop();
}

- (void)stop {
    _starting = NO;
    @try { [_pip stopPictureInPicture]; }
    @catch (NSException *e) { FFLog(@"EXC stop: %@", e.reason); }
    [self teardownLayer];
}

- (void)pump {
    if (_host) _layer.frame = _host.bounds;
    if (_layer.status == AVQueuedSampleBufferRenderingStatusFailed) [_layer flush];

    _tick++;

    /* Start em frame cheio. Depois: imediato se o estado pediu, senao
       apenas no slot de ~10 fps (relogio e folga de input). */
    BOOL force = _starting || _dirty;
    if (!force && (_tick % 6) != 0) return;
    if (!_starting) _dirty = NO;

    CMSampleBufferRef sb = [self render];
    if (sb) { [_layer enqueueSampleBuffer:sb]; CFRelease(sb); }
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
    if (k == 0xE1) return @"SHIFT";
    return [NSString stringWithFormat:@"K%ld", (long)k];
}

#pragma mark - Desenho

- (void)circle:(CGContextRef)ctx rect:(CGRect)r width:(CGFloat)w color:(UIColor *)c fill:(BOOL)fill {
    if (fill) {
        CGContextSetFillColorWithColor(ctx, [c colorWithAlphaComponent:0.06].CGColor);
        CGContextFillEllipseInRect(ctx, r);
    }
    CGContextSetStrokeColorWithColor(ctx, c.CGColor);
    CGContextSetLineWidth(ctx, w);
    CGContextStrokeEllipseInRect(ctx, r);
}

- (void)drawKeyMarker:(CGContextRef)ctx m:(FFMarker *)m sx:(CGFloat)sx sy:(CGFloat)sy
              white:(UIColor *)white {
    CGPoint c = CGPointMake(m.x * [FFDevice size].width * sx, m.y * [FFDevice size].height * sy);
    CGRect r = FFKeyMarkerRect(CGPointMake(c.x / sx, c.y / sy));
    r = CGRectMake(r.origin.x * sx, r.origin.y * sy, r.size.width * sx, r.size.height * sy);

    [self circle:ctx rect:r width:1.6 color:white fill:YES];

    NSString *t = (m.type == FFMarkerTypeFire) ? @"TIRO"
                : (m.type == FFMarkerTypeSight) ? @"MIRA"
                : [self keyName:m.key];
    [self text:ctx string:t at:CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r) + 4)
            size:(m.type == FFMarkerTypeKey ? 13 : 10)
           color:white center:YES right:NO];

    CGRect b = FFDeleteBadge(CGPointMake(c.x / sx, c.y / sy));
    b = CGRectMake(b.origin.x * sx, b.origin.y * sy, b.size.width * sx, b.size.height * sy);
    [self circle:ctx rect:b width:1.2 color:[white colorWithAlphaComponent:0.75] fill:NO];
    [self text:ctx string:@"x" at:CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b) + 4)
            size:11 color:[white colorWithAlphaComponent:0.75] center:YES right:NO];
}

- (void)drawJoystick:(CGContextRef)ctx m:(FFMarker *)m sx:(CGFloat)sx sy:(CGFloat)sy
               white:(UIColor *)white {
    CGPoint c = CGPointMake(m.x * [FFDevice size].width * sx, m.y * [FFDevice size].height * sy);
    CGPoint cs = CGPointMake(c.x / sx, c.y / sy);

    [self circle:ctx rect:CGRectMake(c.x - 60 * sx, c.y - 60 * sy, 120 * sx, 120 * sy)
            width:1.2 color:[white colorWithAlphaComponent:0.55] fill:NO];

    NSArray *labels = @[@"W", @"S", @"A", @"D"];
    for (NSUInteger i = 0; i < 4; i++) {
        CGRect sr = FFJoySlotRect(cs, i);
        sr = CGRectMake(sr.origin.x * sx, sr.origin.y * sy,
                        sr.size.width * sx, sr.size.height * sy);
        [self circle:ctx rect:sr width:1.6 color:white fill:YES];
        NSString *lab = labels[i];
        if (m.slots.count == 4 && [m.slots[i] integerValue] != 0)
            lab = [self keyName:[m.slots[i] integerValue]];
        [self text:ctx string:lab at:CGPointMake(CGRectGetMidX(sr), CGRectGetMidY(sr) + 4)
                size:12 color:white center:YES right:NO];
    }

    [self circle:ctx rect:CGRectMake(c.x - 4, c.y - 4, 8, 8) width:1.5 color:white fill:YES];

    CGRect b = FFDeleteBadge(cs);
    b = CGRectMake(b.origin.x * sx, b.origin.y * sy, b.size.width * sx, b.size.height * sy);
    [self circle:ctx rect:b width:1.2 color:[white colorWithAlphaComponent:0.75] fill:NO];
    [self text:ctx string:@"x" at:CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b) + 4)
            size:11 color:[white colorWithAlphaComponent:0.75] center:YES right:NO];
}

- (void)drawFPSZone:(CGContextRef)ctx m:(FFMarker *)m sx:(CGFloat)sx sy:(CGFloat)sy
              white:(UIColor *)white {
    CGSize s = [FFDevice size];
    CGFloat w = m.radius * s.width * 2 * sx;
    CGFloat h = w * 0.62;
    CGPoint c = CGPointMake(m.x * s.width * sx, m.y * s.height * sy);
    CGRect r = CGRectMake(c.x - w / 2, c.y - h / 2, w, h);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:14 * sx];
    CGContextSetStrokeColorWithColor(ctx, [white colorWithAlphaComponent:0.45].CGColor);
    CGContextSetLineWidth(ctx, 1.4);
    CGContextAddPath(ctx, p.CGPath);
    CGContextStrokePath(ctx);
    [self text:ctx string:@"FPS" at:CGPointMake(c.x, c.y + 4) size:12
           color:[white colorWithAlphaComponent:0.8] center:YES right:NO];
}

- (void)drawMapping:(CGContextRef)ctx sx:(CGFloat)sx sy:(CGFloat)sy {
    CGSize s = [FFDevice size];
    UIColor *white = UIColor.whiteColor;

    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.35].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, kRW, kRH));

    for (FFMarker *m in [FFProfile shared].markers) {
        if (m.type == FFMarkerTypeJoystick) [self drawJoystick:ctx m:m sx:sx sy:sy white:white];
        else if (m.type == FFMarkerTypeFPS) [self drawFPSZone:ctx m:m sx:sx sy:sy white:white];
        else [self drawKeyMarker:ctx m:m sx:sx sy:sy white:white];
    }

    NSArray *chips = @[@"KEYS", @"RESET", @"DEL ALL", @"PRONTO"];
    for (NSUInteger i = 0; i < 4; i++) {
        CGRect cr = FFMapChipRect(i);
        cr = CGRectMake(cr.origin.x * sx, cr.origin.y * sy, cr.size.width * sx, cr.size.height * sy);
        UIBezierPath *cp = [UIBezierPath bezierPathWithRoundedRect:cr cornerRadius:8 * sx];
        BOOL on = (i == 0 && [FFMappingEngine shared].paletteOpen);
        CGContextSetFillColorWithColor(ctx, (on ? white : [UIColor colorWithWhite:1 alpha:0.14]).CGColor);
        CGContextAddPath(ctx, cp.CGPath);
        CGContextFillPath(ctx);
        [self text:ctx string:chips[i] at:CGPointMake(CGRectGetMidX(cr), CGRectGetMidY(cr) + 4)
                size:11 color:(on ? UIColor.blackColor : white) center:YES right:NO];
    }

    if (![FFMappingEngine shared].paletteOpen) return;

    CGRect pr = FFPaletteRect();
    CGRect prs = CGRectMake(pr.origin.x * sx, pr.origin.y * sy,
                            pr.size.width * sx, pr.size.height * sy);
    UIBezierPath *pp = [UIBezierPath bezierPathWithRoundedRect:prs cornerRadius:14 * sx];
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.97 alpha:0.98].CGColor);
    CGContextAddPath(ctx, pp.CGPath);
    CGContextFillPath(ctx);

    NSArray *names = @[@"KEY", @"JOYSTICK", @"TIRO", @"MIRA"];
    for (NSUInteger i = 0; i < 4; i++) {
        CGRect ir = FFPaletteItemRect(i);
        ir = CGRectMake(ir.origin.x * sx, ir.origin.y * sy,
                        ir.size.width * sx, ir.size.height * sy);
        BOOL on = ((NSInteger)i == (NSInteger)[FFMappingEngine shared].newType);
        UIBezierPath *ip = [UIBezierPath bezierPathWithRoundedRect:ir cornerRadius:10 * sx];
        CGContextSetFillColorWithColor(ctx, (on ? UIColor.blackColor
                                                : [UIColor colorWithWhite:0.90 alpha:1]).CGColor);
        CGContextAddPath(ctx, ip.CGPath);
        CGContextFillPath(ctx);
        [self text:ctx string:names[i] at:CGPointMake(CGRectGetMidX(ir), CGRectGetMidY(ir) + 4)
                size:12 color:(on ? UIColor.whiteColor : UIColor.blackColor) center:YES right:NO];
    }
    (void)s;
}

- (void)drawPanel:(CGContextRef)ctx sx:(CGFloat)sx sy:(CGFloat)sy accent:(UIColor *)accent {
    CGRect r = FFPanelRect();
    CGRect pr = CGRectMake(r.origin.x * sx, r.origin.y * sy, r.size.width * sx, r.size.height * sy);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:pr cornerRadius:16 * sx];
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.04 alpha:0.95].CGColor);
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
    [self text:ctx string:@"FF EXTERNAL" at:CGPointMake(CGRectGetMinX(pr) + pad + 14, hy + 4)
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
    xr = CGRectMake(xr.origin.x * sx, xr.origin.y * sy, xr.size.width * sx, xr.size.height * sy);
    [self text:ctx string:@"X" at:CGPointMake(CGRectGetMidX(xr), CGRectGetMidY(xr) + 6)
            size:18 color:UIColor.whiteColor center:YES right:NO];

    for (NSUInteger i = 0; i < FFChipCount(); i++) {
        NSString *t = @[@"MODO FPS", @"MAPEADOR", @"ATIRAR LMB", @"MIRAR RMB"][i];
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
        [NSString stringWithFormat:@"senderID: 0x%llx", [FFTouchInjector shared].senderID],
        [NSString stringWithFormat:@"Marcadores: %lu",
            (unsigned long)[FFProfile shared].markers.count],
        [NSString stringWithFormat:@"Tecla FPS: %@", [self keyName:[FFProfile shared].fpsKey]]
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
    if (!_pool) {
        NSDictionary *attrs = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey: @(kRW),
            (id)kCVPixelBufferHeightKey: @(kRH),
            (id)kCVPixelBufferIOSurfacePropertiesKey: @{}
        };
        CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)attrs, &_pool);
    }
    if (!_pool) return NULL;

    CVPixelBufferRef pb = NULL;
    CVPixelBufferPoolCreatePixelBuffer(NULL, _pool, &pb);
    if (!pb) return NULL;

    CMVideoFormatDescriptionRef fmt = [self format];
    if (!fmt) { CVPixelBufferRelease(pb); return NULL; }

    CVPixelBufferLockBaseAddress(pb, 0);
    void *base = CVPixelBufferGetBaseAddress(pb);

    /* Colorspace reaproveitado; so cria/libera um local se o fixo nao existir. */
    CGColorSpaceRef cs = _cs ? _cs : CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(base, kRW, kRH, 8,
        CVPixelBufferGetBytesPerRow(pb), cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!_cs && cs) CGColorSpaceRelease(cs);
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

    if (e.mapping) {
        [self drawMapping:ctx sx:sx sy:sy];
    } else {
        for (FFMarker *m in p.markers) {
            if (m.type == FFMarkerTypeFPS) continue;
            if (m.type == FFMarkerTypeJoystick) [self drawJoystick:ctx m:m sx:sx sy:sy
                                                             white:UIColor.whiteColor];
            else [self drawKeyMarker:ctx m:m sx:sx sy:sy white:UIColor.whiteColor];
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
    CMSampleTimingInfo t = { CMTimeMake(1, 60),
                             CMClockGetTime(CMClockGetHostTimeClock()),
                             kCMTimeInvalid };
    OSStatus st = CMSampleBufferCreateReadyWithImageBuffer(NULL, pb, fmt, &t, &sb);
    CVPixelBufferRelease(pb);
    if (st != noErr) return NULL;

    /* Display imediato quando o simbolo existe no runtime; sem ele o frame
       ainda aparece, porque a layer fica sem timebase. */
    if (pSetAttachments) {
        CFDictionaryRef att = (__bridge CFDictionaryRef)@{
            (id)kCMSampleAttachmentKey_DisplayImmediately: @YES
        };
        pSetAttachments(sb, att, (uint32_t)kCMAttachmentMode_ShouldPropagate);
    }
    return sb;
}

#pragma mark - Delegates

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)c {
    _starting = NO;
    _dirty = YES;
    FFLog(@"PiP ativo");
    if (self.onStart) self.onStart();
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)c {
    _starting = NO;
    [self teardownLayer];
    [FFProfile shared].panelOpen = NO;
    [[FFProfile shared] save];
    FFLog(@"PiP parado");
    if (self.onStop) self.onStop();
}

- (void)pictureInPictureController:(AVPictureInPictureController *)c
    failedToStartPictureInPictureWithError:(NSError *)e {
    FFLog(@"PiP falhou: %@", e);
    [self failStart:@"delegate"];
}

- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)c {
    return CMTimeRangeMake(kCMTimeNegativeInfinity, kCMTimePositiveInfinity);
}

- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)c { return NO; }

- (void)pictureInPictureController:(AVPictureInPictureController *)c setPlaying:(BOOL)playing {}

- (void)pictureInPictureController:(AVPictureInPictureController *)c
    skipByInterval:(CMTime)i completion:(void (^)(void))completion { completion(); }
@end
