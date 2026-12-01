#import "FFUI.h"
#import "FFCore.h"
#import "FFOverlay.h"
#import "FFLog.h"
#import <AVKit/AVKit.h>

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
    [self build];
    _ticker = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *t) {
        [self refresh];
    }];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    FFLog(@"viewDidAppear");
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
        [FFProfile shared].panelOpen = NO;
        [[FFProfile shared] save];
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
