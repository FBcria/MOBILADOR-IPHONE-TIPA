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
    FFPanel *_panel;
    UIView *_screen;
    NSMutableDictionary<NSString *, UIView *> *_markerViews;
    NSTimer *_ticker;
    NSInteger _tab;
    BOOL _firstRefresh;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    FFLog(@"viewDidLoad inicio");
    _firstRefresh = YES;
    _markerViews = [NSMutableDictionary dictionary];
    self.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.09 blue:0.11 alpha:1];
    @try {
        [self build];
        FFLog(@"build ok");
    } @catch (NSException *e) {
        FFLog(@"EXC build: %@ | %@", e.name, e.reason);
        FFLog(@"%@", [e.callStackSymbols componentsJoinedByString:@"\n"]);
    }
    _ticker = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
        [self refresh];
    }];
    FFLog(@"viewDidLoad fim - refresh adiado");
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refresh];
    });
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}

- (void)build {
    FFLog(@"build: titulo");
    UILabel *title = [UILabel new];
    title.text = @"FF EXTERNAL";
    title.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    title.textColor = UIColor.whiteColor;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:title];

    _status = [UILabel new];
    _status.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
    _status.textColor = UIColor.systemGrayColor;
    _status.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_status];

    FFLog(@"build: botao hud");
    _hud = [UIButton buttonWithType:UIButtonTypeSystem];
    [_hud setTitle:@"ATIVAR HUD" forState:UIControlStateNormal];
    _hud.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    _hud.layer.cornerRadius = 14;
    _hud.translatesAutoresizingMaskIntoConstraints = NO;
    [_hud addTarget:self action:@selector(toggleHUD) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_hud];

    FFLog(@"build: painel");
    _panel = [[FFPanel alloc] initWithFrame:CGRectZero];
    _panel.translatesAutoresizingMaskIntoConstraints = NO;
    _panel.onClose = ^{
        self->_panel.hidden = YES;
    };
    [self.view addSubview:_panel];

    FFLog(@"build: tela");
    _screen = [UIView new];
    _screen.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    _screen.layer.cornerRadius = 12;
    _screen.clipsToBounds = YES;
    _screen.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_screen];
    [_screen addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(addMarker:)]];

    FFLog(@"build: constraints");
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14],
        [title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_status.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [_status.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [_hud.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_hud.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [_hud.widthAnchor constraintEqualToConstant:150],
        [_hud.heightAnchor constraintEqualToConstant:46],
        [_panel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_panel.topAnchor constraintEqualToAnchor:_hud.bottomAnchor constant:14],
        [_panel.widthAnchor constraintEqualToConstant:420],
        [_panel.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [_screen.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_screen.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:12],
        [_screen.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [_screen.trailingAnchor constraintEqualToAnchor:_panel.leadingAnchor constant:-16]
    ]];

    FFLog(@"build: tabs");
    [_panel setTabs:@[@"Combat", @"Visuals", @"Engine", @"Settings"]
          selected:0 target:self action:@selector(tabTapped:)];
    FFLog(@"build: showTab");
    [self showTab:0];
    FFLog(@"build: fim");
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    FFLog(@"viewDidAppear");
    @try {
        [[FFOverlay shared] prepareInView:self.view];
        FFLog(@"overlay preparado, pip=%@", [FFOverlay shared].active ? @"sim" : @"nao");
    } @catch (NSException *e) {
        FFLog(@"EXC overlay: %@ | %@", e.name, e.reason);
    }

    __weak typeof(self) w = self;

    [FFOverlay shared].onStart = ^{
        FFLog(@"pip iniciou");
        [[FFMappingEngine shared] start];
        [FFSystemPointer hide:YES];
        [FFLauncher launch];
        [w refresh];
    };

    [FFOverlay shared].onStop = ^{
        FFLog(@"pip parou");
        [[FFMappingEngine shared] stop];
        [FFSystemPointer hide:NO];
        [w refresh];
    };

    [self refresh];
    FFLog(@"viewDidAppear fim");
}

- (void)refresh {
    if (_firstRefresh) FFLog(@"refresh inicio");
    @try {
        BOOL running = [FFLauncher isRunning];
        if (_firstRefresh) FFLog(@"refresh launcher=%d", running);
        _status.text = running ? @"● Free Fire em execução — HUD liberado" : @"○ Abra o Free Fire primeiro";
        _status.textColor = running ? UIColor.systemGreenColor : UIColor.systemGrayColor;

        BOOL active = [FFOverlay shared].active;
        if (_firstRefresh) FFLog(@"refresh overlay=%d", active);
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

        if (_firstRefresh) FFLog(@"refresh mapping");
        _panel.fpsLabel.text = [FFMappingEngine shared].fpsMode ? @"FPS ON" : @"FPS OFF";
        _panel.fpsLabel.textColor = [FFMappingEngine shared].fpsMode ? _panel.accent : UIColor.whiteColor;
    } @catch (NSException *e) {
        FFLog(@"EXC refresh: %@ | %@", e.name, e.reason);
    }
    if (_firstRefresh) {
        FFLog(@"refresh fim");
        _firstRefresh = NO;
    }
}

- (void)toggleHUD {
    if ([FFOverlay shared].active) {
        [[FFOverlay shared] stop];
    } else {
        [[FFOverlay shared] start];
    }
}

- (void)tabTapped:(UIButton *)b {
    [self showTab:b.tag];
}

- (void)showTab:(NSInteger)i {
    _tab = i;
    [_panel setTabs:@[@"Combat", @"Visuals", @"Engine", @"Settings"]
          selected:i target:self action:@selector(tabTapped:)];
    for (UIView *v in _panel.content.subviews) [v removeFromSuperview];
    _screen.hidden = i != 0;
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
    [self section:@"Marcadores — toque na tela à esquerda" into:s];
    for (FFMarker *m in [FFProfile shared].markers) {
        [s addArrangedSubview:[self row:m.label value:[self keyName:m.key]
                                 action:@selector(captureKey:) id:m.uid]];
    }
    UILabel *hint = [_panel label:@"Toque na prévia para criar. Segure para remover."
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
    [s addArrangedSubview:[self row:@"Multi-touch" value:@"Coleção atômica" action:NULL id:@""]];
    [s addArrangedSubview:[self row:@"Anti-ban" value:@"Jitter + pressão" action:NULL id:@""]];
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
    if (_tab != 0 || _screen.hidden) return;

    for (FFMarker *m in [FFProfile shared].markers) {
        UIView *v = [UIView new];
        v.backgroundColor = [_panel.accent colorWithAlphaComponent:0.2];
        v.layer.borderColor = _panel.accent.CGColor;
        v.layer.borderWidth = 1.5;
        UILabel *l = [_panel label:(m.type == FFMarkerTypeFPS ? @"FPS" : m.label)
                               size:9 weight:UIFontWeightBold color:UIColor.whiteColor];
        l.textAlignment = NSTextAlignmentCenter;
        [v addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
            [l.centerYAnchor constraintEqualToAnchor:v.centerYAnchor]
        ]];
        [_screen addSubview:v];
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
        CGFloat r = m.radius * _screen.bounds.size.width;
        v.frame = CGRectMake(m.x * _screen.bounds.size.width - r,
                             m.y * _screen.bounds.size.height - r, r * 2, r * 2);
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
    CGPoint c = [g locationInView:_screen];
    for (FFMarker *m in [FFProfile shared].markers) {
        if (![m.uid isEqualToString:uid]) continue;
        m.x = MIN(MAX(c.x / _screen.bounds.size.width, 0.03), 0.97);
        m.y = MIN(MAX(c.y / _screen.bounds.size.height, 0.05), 0.95);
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
    [self showTab:_tab];
}

- (void)addMarker:(UITapGestureRecognizer *)g {
    CGPoint c = [g locationInView:_screen];
    FFMarker *m = [FFMarker new];
    m.type = FFMarkerTypeTap;
    m.key = 0x1F;
    m.label = @"NOVO";
    m.radius = 0.055;
    m.x = c.x / _screen.bounds.size.width;
    m.y = c.y / _screen.bounds.size.height;
    [[FFProfile shared].markers addObject:m];
    [[FFProfile shared] save];
    [self showTab:_tab];
}

- (void)sensChanged:(UISlider *)s {
    [FFProfile shared].sensitivity = s.value;
    [[FFProfile shared] save];
}

- (void)resetProfile {
    [FFProfile shared].markers = [FFProfile makeDefault].markers;
    [[FFProfile shared] save];
    [self showTab:_tab];
}

- (void)captureFpsKey {
    [self capture:^(NSInteger k) {
        [FFProfile shared].fpsKey = k;
        [[FFProfile shared] save];
        [self showTab:self->_tab];
    }];
}

- (void)captureKey:(UITapGestureRecognizer *)g {
    NSString *uid = g.view.accessibilityIdentifier;
    if (!uid.length) return;
    [self capture:^(NSInteger k) {
        for (FFMarker *m in [FFProfile shared].markers) {
            if ([m.uid isEqualToString:uid]) { m.key = k; break; }
        }
        [[FFProfile shared] save];
        [self showTab:self->_tab];
    }];
}

- (void)capture:(void (^)(NSInteger))done {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Pressione a tecla"
        message:@"Ou toque para usar mouse esquerdo"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Mouse Esquerdo"
                                          style:UIAlertActionStyleDefault
                                        handler:^(UIAlertAction *x) { done(-1); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancelar"
                                          style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];

    void (^prev)(NSInteger, BOOL) = [FFInputMonitor shared].onKey;
    __weak typeof(self) w = self;
    [FFInputMonitor shared].onKey = ^(NSInteger code, BOOL pressed) {
        if (!pressed) return;
        [FFInputMonitor shared].onKey = prev;
        [w dismissViewControllerAnimated:YES completion:^{ done(code); }];
    };
}

- (NSString *)keyName:(NSInteger)k {
    if (k == -1) return @"LMB";
    if (k == -2) return @"RMB";
    if (k >= 0x04 && k <= 0x1D) return [NSString stringWithFormat:@"%c", (char)('A' + k - 0x04)];
    if (k == 0x2C) return @"SPACE";
    return [NSString stringWithFormat:@"K%ld", (long)k];
}
@end
