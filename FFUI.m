#import "FFUI.h"
#import "FFCore.h"
#import "FFOverlay.h"
#import "FFLog.h"

@implementation FFPanel {
    UIView *_header;
    UIStackView *_tabs;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _accent = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:1];
        self.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.94];
        self.layer.cornerRadius = 18;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
        [self build];
    }
    return self;
}

- (void)build {
    _header = [UIView new];
    _header.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_header];

    UIView *dot = [UIView new];
    dot.backgroundColor = _accent;
    dot.layer.cornerRadius = 4;
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    [_header addSubview:dot];

    UILabel *title = [self label:@"FF EXTERNAL" size:12 weight:UIFontWeightBold color:_accent];
    [_header addSubview:title];

    _fpsLabel = [self label:@"FPS OFF" size:12 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    _fpsLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    [_header addSubview:_fpsLabel];

    _clock = [self label:@"" size:12 weight:UIFontWeightRegular color:UIColor.whiteColor];
    _clock.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [_header addSubview:_clock];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1 alpha:0.6];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [_header addSubview:close];

    _tabs = [UIStackView new];
    _tabs.axis = UILayoutConstraintAxisHorizontal;
    _tabs.distribution = UIStackViewDistributionFillEqually;
    _tabs.spacing = 6;
    _tabs.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_tabs];

    _content = [UIView new];
    _content.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_content];

    [NSLayoutConstraint activateConstraints:@[
        [_header.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
        [_header.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [_header.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_header.heightAnchor constraintEqualToConstant:22],
        [dot.centerYAnchor constraintEqualToAnchor:_header.centerYAnchor],
        [dot.leadingAnchor constraintEqualToAnchor:_header.leadingAnchor],
        [dot.widthAnchor constraintEqualToConstant:8],
        [dot.heightAnchor constraintEqualToConstant:8],
        [title.centerYAnchor constraintEqualToAnchor:_header.centerYAnchor],
        [title.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:8],
        [_fpsLabel.centerYAnchor constraintEqualToAnchor:_header.centerYAnchor],
        [_fpsLabel.leadingAnchor constraintEqualToAnchor:title.trailingAnchor constant:14],
        [_clock.centerYAnchor constraintEqualToAnchor:_header.centerYAnchor],
        [_clock.leadingAnchor constraintEqualToAnchor:_fpsLabel.trailingAnchor constant:14],
        [close.trailingAnchor constraintEqualToAnchor:_header.trailingAnchor],
        [close.centerYAnchor constraintEqualToAnchor:_header.centerYAnchor],
        [close.widthAnchor constraintEqualToConstant:24],
        [_tabs.topAnchor constraintEqualToAnchor:_header.bottomAnchor constant:10],
        [_tabs.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [_tabs.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_tabs.heightAnchor constraintEqualToConstant:34],
        [_content.topAnchor constraintEqualToAnchor:_tabs.bottomAnchor constant:10],
        [_content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [_content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [_content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14]
    ]];
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
}

- (UILabel *)label:(NSString *)s size:(CGFloat)size weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = s;
    l.font = [UIFont systemFontOfSize:size weight:w];
    l.textColor = c;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)setTabs:(NSArray<NSString *> *)names selected:(NSInteger)sel target:(id)t action:(SEL)a {
    for (UIView *v in _tabs.arrangedSubviews) {
        [_tabs removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:names[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        b.layer.cornerRadius = 10;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.backgroundColor = i == sel ? [_accent colorWithAlphaComponent:0.18]
                                     : [UIColor colorWithWhite:1 alpha:0.06];
        [b setTitleColor:(i == sel ? _accent : [UIColor colorWithWhite:1 alpha:0.6])
                forState:UIControlStateNormal];
        b.tag = i;
        [b addTarget:t action:a forControlEvents:UIControlEventTouchUpInside];
        [_tabs addArrangedSubview:b];
    }
}
@end

#pragma mark - Root

@implementation FFRootViewController {
    UILabel *_status;
    UIButton *_hud;
    UIButton *_mapBtn;
    UIButton *_gear;
    FFPanel *_panel;
    UIView *_mapLayer;
    UIView *_cursorView;
    CADisplayLink *_cursorLink;
    NSMutableDictionary<NSString *, UIView *> *_markerViews;
    NSTimer *_ticker;
    NSInteger _tab;
    BOOL _mapping;
    FFMarkerType _newType;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    FFLog(@"viewDidLoad inicio");
    _newType = FFMarkerTypeTap;
    _markerViews = [NSMutableDictionary dictionary];
    self.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.09 blue:0.11 alpha:1];
    @try {
        [self build];
        FFLog(@"build ok");
    } @catch (NSException *e) {
        FFLog(@"EXC build: %@ | %@", e.name, e.reason);
    }
    _ticker = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
        [self refresh];
    }];
    _cursorLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(drawCursor)];
    [_cursorLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    FFLog(@"viewDidLoad fim");
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    @try {
        [[FFOverlay shared] prepareInView:self.view];
    } @catch (NSException *e) {
        FFLog(@"EXC overlay: %@", e.reason);
    }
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
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }

- (void)drawCursor {
    CGPoint p = [FFMappingEngine shared].cursor;
    if (isnan(p.x) || isnan(p.y)) return;
    _cursorView.center = p;
}

- (void)build {
    UILabel *title = [UILabel new];
    title.text = @"FF EXTERNAL";
    title.font = [UIFont systemFontOfSize:28 weight:UIFontWeightHeavy];
    title.textColor = UIColor.whiteColor;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:title];

    _status = [UILabel new];
    _status.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    _status.textColor = UIColor.systemGrayColor;
    _status.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_status];

    _hud = [UIButton buttonWithType:UIButtonTypeSystem];
    [_hud setTitle:@"ATIVAR HUD" forState:UIControlStateNormal];
    _hud.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    _hud.layer.cornerRadius = 12;
    _hud.translatesAutoresizingMaskIntoConstraints = NO;
    [_hud addTarget:self action:@selector(toggleHUD) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_hud];

    _mapBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_mapBtn setTitle:@"MAPEADOR" forState:UIControlStateNormal];
    _mapBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    _mapBtn.layer.cornerRadius = 12;
    _mapBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    [_mapBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _mapBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_mapBtn addTarget:self action:@selector(toggleMap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_mapBtn];

    _panel = [[FFPanel alloc] initWithFrame:CGRectZero];
    _panel.translatesAutoresizingMaskIntoConstraints = NO;
    _panel.onClose = ^{
        self->_panel.hidden = YES;
        self->_gear.hidden = NO;
    };
    [_panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                        action:@selector(dragPanel:)]];
    [self.view addSubview:_panel];

    _gear = [UIButton buttonWithType:UIButtonTypeSystem];
    [_gear setImage:[UIImage systemImageNamed:@"gearshape.fill"] forState:UIControlStateNormal];
    _gear.tintColor = UIColor.blackColor;
    _gear.backgroundColor = UIColor.whiteColor;
    _gear.layer.cornerRadius = 22;
    _gear.hidden = YES;
    _gear.translatesAutoresizingMaskIntoConstraints = NO;
    [_gear addTarget:self action:@selector(openPanel) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_gear];

    _mapLayer = [UIView new];
    _mapLayer.backgroundColor = [UIColor colorWithWhite:0 alpha:0.30];
    _mapLayer.hidden = YES;
    _mapLayer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_mapLayer];
    [_mapLayer addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                           action:@selector(addMarker:)]];

    _cursorView = [UIView new];
    _cursorView.userInteractionEnabled = NO;
    _cursorView.backgroundColor = [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:0.95];
    _cursorView.layer.cornerRadius = 6;
    _cursorView.layer.borderWidth = 1.5;
    _cursorView.layer.borderColor = UIColor.whiteColor.CGColor;
    _cursorView.frame = CGRectMake(0, 0, 12, 12);
    [self.view addSubview:_cursorView];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_status.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [_status.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],

        [_hud.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_hud.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [_hud.widthAnchor constraintEqualToConstant:140],
        [_hud.heightAnchor constraintEqualToConstant:42],

        [_mapBtn.trailingAnchor constraintEqualToAnchor:_hud.leadingAnchor constant:-10],
        [_mapBtn.centerYAnchor constraintEqualToAnchor:_hud.centerYAnchor],
        [_mapBtn.widthAnchor constraintEqualToConstant:130],
        [_mapBtn.heightAnchor constraintEqualToConstant:42],

        [_panel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_panel.topAnchor constraintEqualToAnchor:_hud.bottomAnchor constant:12],
        [_panel.widthAnchor constraintEqualToConstant:420],
        [_panel.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],

        [_gear.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_gear.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:64],
        [_gear.widthAnchor constraintEqualToConstant:44],
        [_gear.heightAnchor constraintEqualToConstant:44],

        [_mapLayer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_mapLayer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_mapLayer.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_mapLayer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];

    [_panel setTabs:@[@"Combat", @"Visuals", @"Engine", @"Settings"]
          selected:0 target:self action:@selector(tabTapped:)];
    [self showTab:0];
    [self refresh];
}

- (void)openPanel {
    _panel.hidden = NO;
    _gear.hidden = YES;
}

- (void)dragPanel:(UIPanGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan && g.state != UIGestureRecognizerStateChanged) return;
    CGPoint d = [g translationInView:self.view];
    [g setTranslation:CGPointZero inView:self.view];
    CGRect f = _panel.frame;
    f.origin.x += d.x;
    f.origin.y += d.y;
    f.origin.x = MAX(4, MIN(f.origin.x, self.view.bounds.size.width - f.size.width - 4));
    f.origin.y = MAX(4, MIN(f.origin.y, self.view.bounds.size.height - f.size.height - 4));
    _panel.frame = f;
    _panel.translatesAutoresizingMaskIntoConstraints = YES;
}

- (void)toggleMap {
    _mapping = !_mapping;
    _mapLayer.hidden = !_mapping;
    _panel.hidden = _mapping ? YES : NO;
    _gear.hidden = YES;
    [_mapBtn setTitle:(_mapping ? @"SAIR DO MAPEADOR" : @"MAPEADOR") forState:UIControlStateNormal];
    _mapBtn.backgroundColor = _mapping ? [UIColor colorWithRed:0 green:0.9 blue:0.63 alpha:0.9]
                                       : [UIColor colorWithWhite:1 alpha:0.14];
    [_mapBtn setTitleColor:(_mapping ? UIColor.blackColor : UIColor.whiteColor)
                  forState:UIControlStateNormal];
    [self reloadMarkers];
}

- (void)refresh {
    BOOL running = [FFLauncher isRunning];
    _status.text = running ? @"● Free Fire em execução — HUD liberado" : @"○ Abra o Free Fire primeiro";
    _status.textColor = running ? UIColor.systemGreenColor : UIColor.systemGrayColor;

    BOOL active = [FFOverlay shared].active;
    _hud.enabled = running || active;
    _hud.backgroundColor = active ? UIColor.systemRedColor
                                  : (running ? UIColor.whiteColor
                                             : [UIColor colorWithWhite:1 alpha:0.14]);
    [_hud setTitleColor:(active ? UIColor.whiteColor
                                : (running ? UIColor.blackColor
                                           : [UIColor colorWithWhite:1 alpha:0.35]))
               forState:UIControlStateNormal];
    [_hud setTitle:(active ? @"DESATIVAR HUD" : @"ATIVAR HUD") forState:UIControlStateNormal];

    NSDateFormatter *f = [NSDateFormatter new];
    f.dateFormat = @"HH:mm:ss";
    _panel.clock.text = [f stringFromDate:[NSDate date]];
    _panel.fpsLabel.text = [FFMappingEngine shared].capturing
        ? @"ESCOLHA A TECLA"
        : ([FFMappingEngine shared].fpsMode ? @"FPS ON" : @"FPS OFF");
    _panel.fpsLabel.textColor = [FFMappingEngine shared].fpsMode ? _panel.accent : UIColor.whiteColor;
}

- (void)chip:(NSInteger)i {
    FFMappingEngine *e = [FFMappingEngine shared];
    if (i == 0) {
        if (e.fpsMode) {
            [e beginCaptureFor:FFMarkerTypeFPS];
        } else {
            e.onChip = e.onChip;
            [e beginCaptureFor:FFMarkerTypeFPS];
        }
        FFLog(@"chip fps");
        return;
    }
    if (i == 1) {
        [e beginCaptureFor:FFMarkerTypeStick4];
        FFLog(@"chip stick");
        return;
    }
    FFLog(@"chip info %ld", (long)i);
}

- (void)toggleHUD {
    if ([FFOverlay shared].active) {
        [[FFOverlay shared] stop];
    } else {
        [[FFOverlay shared] start];
    }
}

- (void)tabTapped:(UIButton *)b { [self showTab:b.tag]; }

- (void)showTab:(NSInteger)i {
    _tab = i;
    [_panel setTabs:@[@"Combat", @"Visuals", @"Engine", @"Settings"]
          selected:i target:self action:@selector(tabTapped:)];
    for (UIView *v in _panel.content.subviews) [v removeFromSuperview];
    if (i == 0) [self buildCombat];
    else if (i == 1) [self buildVisuals];
    else if (i == 2) [self buildEngine];
    else [self buildSettings];
    [self reloadMarkers];
}

- (void)section:(NSString *)t into:(UIStackView *)s {
    [s addArrangedSubview:[_panel label:t.uppercaseString size:10
                                 weight:UIFontWeightBold
                                  color:[_panel.accent colorWithAlphaComponent:0.8]]];
}

- (UIView *)row:(NSString *)title value:(NSString *)value action:(SEL)action id:(NSString *)ident {
    UIView *v = [UIView new];
    v.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    v.layer.cornerRadius = 10;
    v.accessibilityIdentifier = ident;
    UILabel *l = [_panel label:title size:13 weight:UIFontWeightRegular color:UIColor.whiteColor];
    UILabel *r = [_panel label:value size:12 weight:UIFontWeightSemibold color:_panel.accent];
    r.textAlignment = NSTextAlignmentRight;
    [v addSubview:l];
    [v addSubview:r];
    [NSLayoutConstraint activateConstraints:@[
        [v.heightAnchor constraintEqualToConstant:38],
        [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:12],
        [l.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [r.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-12],
        [r.centerYAnchor constraintEqualToAnchor:v.centerYAnchor]
    ]];
    if (action) {
        v.userInteractionEnabled = YES;
        [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:action]];
    }
    return v;
}

- (UIStackView *)stackInContent {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 8;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [_panel.content addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:_panel.content.topAnchor],
        [s.leadingAnchor constraintEqualToAnchor:_panel.content.leadingAnchor],
        [s.trailingAnchor constraintEqualToAnchor:_panel.content.trailingAnchor]
    ]];
    return s;
}

- (void)buildCombat {
    UIStackView *s = [self stackInContent];
    [self section:@"Marcadores" into:s];
    for (FFMarker *m in [FFProfile shared].markers) {
        NSString *val = (m.type == FFMarkerTypeAim) ? @"RMB"
                       : (m.type == FFMarkerTypeStick4 ? @"4 TECLAS"
                                                       : [self keyName:m.key]);
        [s addArrangedSubview:[self row:m.label value:val
                                 action:(m.locked ? NULL : @selector(captureKey:))
                                      id:m.uid]];
    }
    UILabel *hint = [_panel label:@"Use MAPEADOR para posicionar. Segure um marcador para remover."
                             size:10 weight:UIFontWeightRegular
                            color:[UIColor colorWithWhite:1 alpha:0.45]];
    hint.numberOfLines = 2;
    [s addArrangedSubview:hint];
}

- (void)buildVisuals {
    UIStackView *s = [self stackInContent];
    [self section:@"Sensibilidade" into:s];
    UISlider *sl = [UISlider new];
    sl.minimumValue = 0.2;
    sl.maximumValue = 4.0;
    sl.value = [FFProfile shared].sensitivity;
    [sl addTarget:self action:@selector(sensChanged:) forControlEvents:UIControlEventValueChanged];
    [s addArrangedSubview:sl];
    UILabel *n = [_panel label:@"Suba até o cursor cruzar a tela com um pulso curto."
                          size:10 weight:UIFontWeightRegular
                         color:[UIColor colorWithWhite:1 alpha:0.45]];
    n.numberOfLines = 2;
    [s addArrangedSubview:n];
}

- (void)buildEngine {
    UIStackView *s = [self stackInContent];
    [self section:@"Injeção HID" into:s];
    [s addArrangedSubview:[self row:@"Bridge"
                              value:([FFTouchInjector shared].ready ? @"OK" : @"FALHA")
                             action:NULL id:@""]];
    [s addArrangedSubview:[self row:@"senderID"
                              value:[NSString stringWithFormat:@"0x%llx",
                                     [FFTouchInjector shared].senderID]
                             action:NULL id:@""]];
    [s addArrangedSubview:[self row:@"Multi-touch" value:@"Coleção atômica" action:NULL id:@""]];
    [s addArrangedSubview:[self row:@"Tecla FPS" value:[self keyName:[FFProfile shared].fpsKey]
                             action:@selector(captureFpsKey) id:@""]];
}

- (void)buildSettings {
    UIStackView *s = [self stackInContent];
    [self section:@"Perfil" into:s];
    [s addArrangedSubview:[self row:@"Bundle" value:@"com.dts.freefireth" action:NULL id:@""]];
    [s addArrangedSubview:[self row:@"Restaurar layout" value:@"PADRÃO"
                             action:@selector(resetProfile) id:@""]];
}

- (void)reloadMarkers {
    for (UIView *v in _markerViews.allValues) [v removeFromSuperview];
    [_markerViews removeAllObjects];
    if (!_mapping) return;

    for (FFMarker *m in [FFProfile shared].markers) {
        UIView *v = [UIView new];
        v.backgroundColor = [_panel.accent colorWithAlphaComponent:0.22];
        v.layer.borderColor = _panel.accent.CGColor;
        v.layer.borderWidth = 1.5;
        UILabel *l = [_panel label:[FFMarker titleForType:m.type]
                               size:9 weight:UIFontWeightBold color:UIColor.whiteColor];
        l.textAlignment = NSTextAlignmentCenter;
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
    if (_newType == FFMarkerTypeFPS) { m.radius = 0.36; }
    [[FFProfile shared].markers addObject:m];
    [[FFProfile shared] save];
    [self reloadMarkers];
}

- (void)sensChanged:(UISlider *)s {
    [FFProfile shared].sensitivity = s.value;
    [[FFProfile shared] save];
}

- (void)resetProfile {
    [FFProfile shared].markers = [FFProfile makeDefault].markers;
    [[FFProfile shared] save];
    [self reloadMarkers];
}

- (void)captureFpsKey {
    [[FFMappingEngine shared] beginCaptureFor:FFMarkerTypeFPS];
}

- (void)captureKey:(UITapGestureRecognizer *)g {
    NSString *uid = g.view.accessibilityIdentifier;
    if (!uid.length) return;
    FFMarkerType t = FFMarkerTypeTap;
    for (FFMarker *m in [FFProfile shared].markers)
        if ([m.uid isEqualToString:uid]) { t = m.type; break; }
    [[FFMappingEngine shared] beginCaptureFor:(t == FFMarkerTypeStick4 ? FFMarkerTypeStick4 : t)];
}

- (NSString *)keyName:(NSInteger)k {
    if (k == -1) return @"LMB";
    if (k == -2) return @"RMB";
    if (k >= 0x04 && k <= 0x1D) return [NSString stringWithFormat:@"%c", (char)('A' + k - 0x04)];
    if (k == 0x2C) return @"SPACE";
    return [NSString stringWithFormat:@"K%ld", (long)k];
}
@end
