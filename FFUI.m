#import "FFUI.h"
#import "FFCore.h"
#import "FFOverlay.h"
#import "FFLog.h"
#import <AVKit/AVKit.h>

@interface FFRootViewController ()
@end

@implementation FFRootViewController {
    UILabel *_stateLabel;
    UISwitch *_hudSwitch;
    UIButton *_mapBtn;
    UIView *_mapLayer;
    UIView *_toolbar;
    NSMutableDictionary<NSString *, UIView *> *_markerViews;
    NSTimer *_ticker;
    BOOL _mapping;
    FFMarkerType _newType;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    FFLog(@"viewDidLoad");
    _newType = FFMarkerTypeTap;
    _markerViews = [NSMutableDictionary dictionary];
    self.view.backgroundColor = UIColor.blackColor;
    [FFOrientation setLandscape:NO];
    [self build];
    _ticker = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *t) {
        [self refresh];
    }];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    @try { [[FFOverlay shared] prepareInView:self.view]; }
    @catch (NSException *e) { FFLog(@"EXC overlay: %@", e.reason); }

    __weak typeof(self) w = self;
    [FFMappingEngine shared].onChip = ^(NSInteger i) { [w chip:i]; };
    [FFOverlay shared].onStart = ^{
        [[FFMappingEngine shared] start];
        [FFSystemPointer hide:YES];
        [FFLauncher launch];
        [w refresh];
    };
    [FFOverlay shared].onStop = ^{
        [[FFMappingEngine shared] stop];
        [FFSystemPointer hide:NO];
        [w refresh];
    };
    [self refresh];
}

- (BOOL)prefersStatusBarHidden { return YES; }

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return [FFOrientation mask];
}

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

    UIView *divider = [UIView new];
    divider.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:divider];

    _mapBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_mapBtn setTitle:@"MAPEADOR" forState:UIControlStateNormal];
    _mapBtn.titleLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    [_mapBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _mapBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_mapBtn addTarget:self action:@selector(toggleMap) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:_mapBtn];

    _mapLayer = [UIView new];
    _mapLayer.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    _mapLayer.hidden = YES;
    _mapLayer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_mapLayer];
    [_mapLayer addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                          action:@selector(addMarker:)]];

    _toolbar = [UIView new];
    _toolbar.backgroundColor = [UIColor colorWithWhite:0.09 alpha:0.97];
    _toolbar.layer.cornerRadius = 18;
    _toolbar.hidden = YES;
    _toolbar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_toolbar];

    UIStackView *types = [UIStackView new];
    types.axis = UILayoutConstraintAxisHorizontal;
    types.distribution = UIStackViewDistributionFillEqually;
    types.spacing = 6;
    types.translatesAutoresizingMaskIntoConstraints = NO;
    [_toolbar addSubview:types];

    NSArray *names = @[@"TOQUE", @"SEGURAR", @"ANALÓGICO", @"FPS", @"MIRAR"];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:names[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
        b.layer.cornerRadius = 10;
        b.tag = i;
        [b addTarget:self action:@selector(typePicked:) forControlEvents:UIControlEventTouchUpInside];
        [types addArrangedSubview:b];
    }
    [self paintTypes];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:@"PRONTO" forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightHeavy];
    [done setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    done.backgroundColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
    done.layer.cornerRadius = 12;
    done.translatesAutoresizingMaskIntoConstraints = NO;
    [done addTarget:self action:@selector(toggleMap) forControlEvents:UIControlEventTouchUpInside];
    [_toolbar addSubview:done];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:28],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],

        [card.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:26],
        [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],

        [cardTitle.topAnchor constraintEqualToAnchor:card.topAnchor constant:24],
        [cardTitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [_hudSwitch.centerYAnchor constraintEqualToAnchor:cardTitle.centerYAnchor],
        [_hudSwitch.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-26],

        [_stateLabel.topAnchor constraintEqualToAnchor:cardTitle.bottomAnchor constant:4],
        [_stateLabel.leadingAnchor constraintEqualToAnchor:cardTitle.leadingAnchor],

        [desc.topAnchor constraintEqualToAnchor:_stateLabel.bottomAnchor constant:20],
        [desc.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [desc.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-26],

        [divider.topAnchor constraintEqualToAnchor:desc.bottomAnchor constant:22],
        [divider.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [divider.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-26],
        [divider.heightAnchor constraintEqualToConstant:1],

        [_mapBtn.topAnchor constraintEqualToAnchor:divider.bottomAnchor constant:12],
        [_mapBtn.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:26],
        [_mapBtn.heightAnchor constraintEqualToConstant:52],
        [_mapBtn.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],

        [_mapLayer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_mapLayer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_mapLayer.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_mapLayer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [_toolbar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14],
        [_toolbar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14],
        [_toolbar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [_toolbar.heightAnchor constraintEqualToConstant:96],

        [types.topAnchor constraintEqualToAnchor:_toolbar.topAnchor constant:8],
        [types.leadingAnchor constraintEqualToAnchor:_toolbar.leadingAnchor constant:8],
        [types.trailingAnchor constraintEqualToAnchor:_toolbar.trailingAnchor constant:-100],
        [types.heightAnchor constraintEqualToConstant:36],

        [done.centerYAnchor constraintEqualToAnchor:types.centerYAnchor],
        [done.trailingAnchor constraintEqualToAnchor:_toolbar.trailingAnchor constant:-10],
        [done.widthAnchor constraintEqualToConstant:84],
        [done.heightAnchor constraintEqualToConstant:36]
    ]];
}

- (void)paintTypes {
    NSArray *names = @[@"TOQUE", @"SEGURAR", @"ANALÓGICO", @"FPS", @"MIRAR"];
    UIStackView *types = nil;
    for (UIView *v in _toolbar.subviews)
        if ([v isKindOfClass:[UIStackView class]]) types = (UIStackView *)v;
    for (UIButton *b in types.arrangedSubviews) {
        BOOL on = ((NSInteger)b.tag == (NSInteger)_newType);
        b.backgroundColor = on ? [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:0.9]
                               : [UIColor colorWithWhite:1 alpha:0.10];
        [b setTitleColor:(on ? UIColor.blackColor : UIColor.whiteColor)
                forState:UIControlStateNormal];
        [b setTitle:names[b.tag] forState:UIControlStateNormal];
    }
}

- (void)typePicked:(UIButton *)b {
    _newType = (FFMarkerType)b.tag;
    [self paintTypes];
}

- (void)refresh {
    BOOL active = [FFOverlay shared].active;
    if (!_hudSwitch.isTracking) [_hudSwitch setOn:active animated:YES];
    _stateLabel.text = active ? @"● ONLINE" : @"● OFFLINE";
    _stateLabel.textColor = active ? [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1]
                                   : [UIColor colorWithWhite:1 alpha:0.6];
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
            [ws requestGeometryUpdateWithPreferences:prefs
                                       errorHandler:^(NSError *e) {
                FFLog(@"geometry: %@", e);
            }];
        }
    }

    if (on) {
        if (![AVPictureInPictureController isPictureInPictureSupported]) {
            FFLog(@"PiP nao suportado neste aparelho");
        }
        @try { [[FFOverlay shared] prepareInView:self.view]; }
        @catch (NSException *e) { FFLog(@"EXC prepare: %@", e.reason); }

        __weak typeof(self) w = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            FFLog(@"chamando start do PiP");
            [[FFOverlay shared] start];
            [w refresh];
        });
    } else {
        [[FFOverlay shared] stop];
    }

    [self refresh];
}

- (void)toggleMap {
    _mapping = !_mapping;
    _mapLayer.hidden = !_mapping;
    _toolbar.hidden = !_mapping;
    [_mapBtn setTitle:(_mapping ? @"SAIR DO MAPEADOR" : @"MAPEADOR") forState:UIControlStateNormal];
    [self reloadMarkers];
}

- (void)chip:(NSInteger)i {
    FFMappingEngine *e = [FFMappingEngine shared];
    if (i == 0) { [e beginCaptureFor:FFMarkerTypeFPS]; return; }
    if (i == 1) { [e beginCaptureFor:FFMarkerTypeStick4]; return; }
}

- (void)reloadMarkers {
    for (UIView *v in _markerViews.allValues) [v removeFromSuperview];
    [_markerViews removeAllObjects];
    if (!_mapping) return;

    for (FFMarker *m in [FFProfile shared].markers) {
        UIView *v = [UIView new];
        v.backgroundColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:0.22];
        v.layer.borderColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1].CGColor;
        v.layer.borderWidth = 1.5;
        UILabel *l = [UILabel new];
        l.text = [FFMarker titleForType:m.type];
        l.font = [UIFont systemFontOfSize:9 weight:UIFontWeightBold];
        l.textColor = UIColor.whiteColor;
        l.textAlignment = NSTextAlignmentCenter;
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [v addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
            [l.centerYAnchor constraintEqualToAnchor:v.centerYAnchor]
        ]];
        [_mapLayer addSubview:v];
        [v addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                      action:@selector(dragMarker:)]];
        [v addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                            action:@selector(removeMarker:)]];
        _markerViews[m.uid] = v;
    }
    [self layoutMarkers];
}

- (void)layoutMarkers {
    for (FFMarker *m in [FFProfile shared].markers) {
        UIView *v = _markerViews[m.uid];
        if (!v) continue;
        CGFloat r = m.radius * _mapLayer.bounds.size.width;
        v.frame = CGRectMake(m.x * _mapLayer.bounds.size.width - r,
                             m.y * _mapLayer.bounds.size.height - r, r * 2, r * 2);
        v.layer.cornerRadius = r;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutMarkers];
}

- (void)dragMarker:(UIPanGestureRecognizer *)g {
    NSString *uid = nil;
    for (NSString *k in _markerViews) if (_markerViews[k] == g.view) uid = k;
    if (!uid) return;
    CGPoint c = [g locationInView:_mapLayer];
    for (FFMarker *m in [FFProfile shared].markers) {
        if (![m.uid isEqualToString:uid]) continue;
        m.x = MIN(MAX(c.x / _mapLayer.bounds.size.width, 0.02), 0.98);
        m.y = MIN(MAX(c.y / _mapLayer.bounds.size.height, 0.04), 0.96);
        break;
    }
    [[FFProfile shared] save];
    [self layoutMarkers];
}

- (void)removeMarker:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *uid = nil;
    for (NSString *k in _markerViews) if (_markerViews[k] == g.view) uid = k;
    if (!uid) return;
    NSMutableArray *keep = [NSMutableArray array];
    for (FFMarker *m in [FFProfile shared].markers)
        if (![m.uid isEqualToString:uid]) [keep addObject:m];
    [FFProfile shared].markers = keep;
    [[FFProfile shared] save];
    [self reloadMarkers];
}

- (void)addMarker:(UITapGestureRecognizer *)g {
    CGPoint c = [g locationInView:_mapLayer];
    FFMarker *m = [FFMarker new];
    m.type = _newType;
    m.label = [FFMarker titleForType:_newType];
    m.x = c.x / _mapLayer.bounds.size.width;
    m.y = c.y / _mapLayer.bounds.size.height;
    if (_newType == FFMarkerTypeAim) { m.key = -2; m.locked = YES; }
    if (_newType == FFMarkerTypeFPS) m.radius = 0.36;
    [[FFProfile shared].markers addObject:m];
    [[FFProfile shared] save];
    [self reloadMarkers];
}
@end
