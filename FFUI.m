#import "FFUI.h"
#import "FFCore.h"
#import "FFOverlay.h"
#import "FFLog.h"
#import <AVKit/AVKit.h>
#import <QuartzCore/QuartzCore.h>

@implementation FFRootViewController {
    UILabel *_stateLabel;
    UISwitch *_hudSwitch;
    NSTimer *_ticker;
    BOOL _pending;
    CFTimeInterval _pendingSince;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    [FFOrientation setLandscape:NO];
    @try { [self build]; }
    @catch (NSException *e) { FFLog(@"EXC build: %@ | %@", e.name, e.reason); }

    /* Referencia fraca: o timer nao segura mais o controller. */
    __weak typeof(self) w = self;
    _ticker = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *t) {
        [w refresh];
    }];
    FFLog(@"viewDidLoad ok");
}

- (void)dealloc {
    [_ticker invalidate];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    FFLog(@"viewDidAppear");
    @try {
        @try { [[FFOverlay shared] prepareInView:self.view]; }
        @catch (NSException *e) { FFLog(@"EXC overlay: %@", e.reason); }

        __weak typeof(self) w = self;
        [FFMappingEngine shared].onChip = ^(NSInteger i) {
            if (i == 0) [[FFMappingEngine shared] beginCaptureFor:FFMarkerTypeFPS];
            if (i == 1) [[FFMappingEngine shared] enterMapping];
            [w refresh];
        };
        [FFOverlay shared].onStart = ^{
            FFLog(@"onStart");
            [[FFMappingEngine shared] start];
            [FFSystemPointer hide:YES];
            [FFLauncher launch];
            FFRootViewController *s = w;
            s->_pending = NO;
            [s refresh];
        };
        [FFOverlay shared].onStop = ^{
            FFLog(@"onStop");
            [[FFMappingEngine shared] stop];
            [FFSystemPointer hide:NO];
            FFRootViewController *s = w;
            s->_pending = NO;
            [s refresh];
        };
    } @catch (NSException *e) {
        FFLog(@"EXC viewDidAppear: %@ | %@", e.name, e.reason);
    }
    [self refresh];
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return [FFOrientation mask]; }

- (void)build {
    UILabel *title = [UILabel new];
    title.text = @"HOME";
    title.font = [UIFont systemFontOfSize:52 weight:UIFontWeightHeavy];
    title.textColor = UIColor.whiteColor;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:title];

    UILabel *sub = [UILabel new];
    sub.text = @"FREE FIRE HUD PANEL";
    sub.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    sub.textColor = [UIColor colorWithWhite:1 alpha:0.45];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:sub];

    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
    card.layer.cornerRadius = 26;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:card];

    UILabel *cardTitle = [UILabel new];
    cardTitle.text = @"HUD MENU";
    cardTitle.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
    cardTitle.textColor = UIColor.whiteColor;
    cardTitle.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:cardTitle];

    _stateLabel = [UILabel new];
    _stateLabel.text = @"● OFFLINE";
    _stateLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightBold];
    _stateLabel.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _stateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:_stateLabel];

    _hudSwitch = [UISwitch new];
    _hudSwitch.onTintColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
    _hudSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    [_hudSwitch addTarget:self action:@selector(hudChanged)
         forControlEvents:UIControlEventValueChanged];
    [card addSubview:_hudSwitch];

    UILabel *desc = [UILabel new];
    desc.text = @"Ativa o HUD flutuante por cima do sistema. Ao ligar, o app gira para paisagem.";
    desc.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
    desc.textColor = [UIColor colorWithWhite:1 alpha:0.55];
    desc.numberOfLines = 0;
    desc.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:desc];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:28],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],

        [card.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:26],
        [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [card.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-24],

        [cardTitle.topAnchor constraintEqualToAnchor:card.topAnchor constant:24],
        [cardTitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [_hudSwitch.centerYAnchor constraintEqualToAnchor:cardTitle.centerYAnchor],
        [_hudSwitch.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-26],

        [_stateLabel.topAnchor constraintEqualToAnchor:cardTitle.bottomAnchor constant:4],
        [_stateLabel.leadingAnchor constraintEqualToAnchor:cardTitle.leadingAnchor],

        [desc.topAnchor constraintEqualToAnchor:_stateLabel.bottomAnchor constant:20],
        [desc.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [desc.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-26]
    ]];
}

- (void)refresh {
    @try {
        BOOL active = [FFOverlay shared].active;
        BOOL starting = [FFOverlay shared].starting;
        BOOL game = [FFLauncher isRunning];

        if (active || starting) _pending = NO;
        if (_pending && CACurrentMediaTime() - _pendingSince > 4.0) {
            FFLog(@"pending expirou");
            _pending = NO;
        }

        if (!_hudSwitch.isTracking && !_pending) [_hudSwitch setOn:active animated:YES];

        if (active) {
            _stateLabel.text = @"● ONLINE";
            _stateLabel.textColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
        } else if (starting) {
            _stateLabel.text = @"● SUBINDO HUD";
            _stateLabel.textColor = [UIColor systemYellowColor];
        } else if (game) {
            _stateLabel.text = @"● FREE FIRE ABERTO";
            _stateLabel.textColor = UIColor.systemGreenColor;
        } else {
            _stateLabel.text = @"● OFFLINE";
            _stateLabel.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        }

        FFLog(@"refresh fim active=%d starting=%d game=%d", active, starting, game);
    } @catch (NSException *e) {
        FFLog(@"EXC refresh: %@", e.reason);
    }
}

- (void)hudChanged {
    BOOL on = _hudSwitch.isOn;
    FFLog(@"hud switch -> %d", on);

    [FFOrientation setLandscape:on];
    [self setNeedsUpdateOfSupportedInterfaceOrientations];

    if (@available(iOS 16.0, *)) {
        UIWindowScene *ws = self.view.window.windowScene;
        if (ws) {
            UIWindowSceneGeometryPreferencesIOS *prefs =
                [[UIWindowSceneGeometryPreferencesIOS alloc]
                 initWithInterfaceOrientations:[FFOrientation mask]];
            [ws requestGeometryUpdateWithPreferences:prefs errorHandler:^(NSError *e) {
                FFLog(@"geometry: %@", e);
            }];
        }
    }

    if (on) {
        _pending = YES;
        _pendingSince = CACurrentMediaTime();

        @try { [[FFOverlay shared] prepareInView:self.view]; }
        @catch (NSException *e) { FFLog(@"EXC prepare: %@", e.reason); }

        __weak typeof(self) w = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            FFLog(@"chamando start do PiP");
            [[FFOverlay shared] start];
            [w refresh];
        });
    } else {
        _pending = NO;
        [[FFOverlay shared] stop];
    }
    [self refresh];
}
@end

#pragma mark - FFPanel

@implementation FFPanel {
    UIStackView *_tabs;
    UIButton *_close;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) [self setup];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super initWithCoder:c])) [self setup];
    return self;
}

- (void)setup {
    self.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.95];
    self.layer.cornerRadius = 16;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1.5;
    self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
    _accent = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];

    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setTitle:@"X" forState:UIControlStateNormal];
    [_close setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _close.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _close.translatesAutoresizingMaskIntoConstraints = NO;
    [_close addTarget:self action:@selector(closeTapped)
     forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_close];

    _content = [UIView new];
    _content.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_content];

    [NSLayoutConstraint activateConstraints:@[
        [_close.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
        [_close.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
        [_close.widthAnchor constraintEqualToConstant:32],
        [_close.heightAnchor constraintEqualToConstant:32],

        [_content.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
        [_content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [_content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [_content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14],
        [_content.heightAnchor constraintGreaterThanOrEqualToConstant:60]
    ]];
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent ?: [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
}

- (UILabel *)label:(NSString *)s size:(CGFloat)size weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = s;
    l.font = [UIFont systemFontOfSize:size weight:w];
    l.textColor = c ?: UIColor.whiteColor;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [(self.content ?: self) addSubview:l];
    return l;
}

- (void)setTabs:(NSArray<NSString *> *)names selected:(NSInteger)sel target:(id)t action:(SEL)a {
    [_tabs removeFromSuperview];

    _tabs = [UIStackView new];
    _tabs.axis = UILayoutConstraintAxisHorizontal;
    _tabs.spacing = 8;
    _tabs.distribution = UIStackViewDistributionFillEqually;
    _tabs.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *host = self.content ?: self;
    [host addSubview:_tabs];

    for (NSUInteger i = 0; i < names.count; i++) {
        BOOL on = ((NSInteger)i == sel);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:names[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        b.tag = (NSInteger)i;
        b.layer.cornerRadius = 8;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.backgroundColor = on ? self.accent : [UIColor colorWithWhite:1 alpha:0.14];
        [b setTitleColor:(on ? UIColor.blackColor : UIColor.whiteColor)
                forState:UIControlStateNormal];
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        if (t && a) [b addTarget:t action:a forControlEvents:UIControlEventTouchUpInside];
        [_tabs addArrangedSubview:b];
    }

    [NSLayoutConstraint activateConstraints:@[
        [_tabs.topAnchor constraintEqualToAnchor:host.topAnchor],
        [_tabs.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [_tabs.trailingAnchor constraintEqualToAnchor:host.trailingAnchor]
    ]];
}

- (UILabel *)clock {
    if (!_clock) {
        _clock = [self label:@"00:00:00" size:12 weight:UIFontWeightMedium
                       color:[UIColor colorWithWhite:1 alpha:0.72]];
        _clock.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
        [NSLayoutConstraint activateConstraints:@[
            [_clock.topAnchor constraintEqualToAnchor:(self.content ?: self).topAnchor constant:36],
            [_clock.trailingAnchor constraintEqualToAnchor:(self.content ?: self).trailingAnchor]
        ]];
    }
    return _clock;
}

- (UILabel *)fpsLabel {
    if (!_fpsLabel) {
        _fpsLabel = [self label:@"FPS OFF" size:12 weight:UIFontWeightMedium
                          color:[UIColor colorWithWhite:1 alpha:0.72]];
        [NSLayoutConstraint activateConstraints:@[
            [_fpsLabel.centerYAnchor constraintEqualToAnchor:self.clock.centerYAnchor],
            [_fpsLabel.leadingAnchor constraintEqualToAnchor:(self.content ?: self).leadingAnchor]
        ]];
    }
    return _fpsLabel;
}
@end
