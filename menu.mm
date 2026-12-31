#import "Menu.h"
#import "ESP.h"
#import <QuartzCore/QuartzCore.h>

#define ACCENT    [UIColor colorWithRed:0 green:0.898 blue:0.627 alpha:1]
#define TXT_MAIN  [UIColor colorWithWhite:1 alpha:0.96]
#define TXT_MID   [UIColor colorWithWhite:1 alpha:0.58]
#define TXT_DIM   [UIColor colorWithWhite:1 alpha:0.30]
#define LINE      [UIColor colorWithWhite:1 alpha:0.08]

@interface PillSwitch : UIView
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy) void(^onChange)(BOOL);
- (void)setOn:(BOOL)on animated:(BOOL)a;
- (void)tap;
@end

@implementation PillSwitch { UIView *_knob; }

- (instancetype)init {
    if (self = [super init]) {
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
        self.layer.cornerRadius = 8;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
        _knob = [UIView new];
        _knob.backgroundColor = UIColor.whiteColor;
        _knob.layer.cornerRadius = 5.5;
        _knob.layer.shadowColor = UIColor.blackColor.CGColor;
        _knob.layer.shadowOpacity = 0.45;
        _knob.layer.shadowOffset = CGSizeMake(0, 1);
        _knob.layer.shadowRadius = 2;
        [self addSubview:_knob];
        UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(tap)];
        [self addGestureRecognizer:t];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = self.isOn ? self.bounds.size.width - 12.5 : 1.5;
    _knob.frame = CGRectMake(x, 1.5, 11, 11);
}

- (void)tap {
    [self setOn:!self.isOn animated:YES];
    if (self.onChange) self.onChange(self.isOn);
}

- (void)setOn:(BOOL)on animated:(BOOL)a {
    _on = on;
    CGRect f = _knob.frame;
    f.origin.x = on ? self.bounds.size.width - 12.5 : 1.5;
    void (^apply)(void) = ^{
        _knob.frame = f;
        self.backgroundColor = on ? ACCENT : [UIColor colorWithWhite:1 alpha:0.14];
        self.layer.borderColor = on
            ? [UIColor colorWithRed:0 green:0.898 blue:0.627 alpha:0.6].CGColor
            : [UIColor colorWithWhite:1 alpha:0.10].CGColor;
        self.layer.shadowOpacity = on ? 1 : 0;
        self.layer.shadowColor = ACCENT.CGColor;
        self.layer.shadowRadius = 5;
        self.layer.shadowOffset = CGSizeZero;
    };
    if (a) [UIView animateWithDuration:0.28 delay:0
        usingSpringWithDamping:0.78 initialSpringVelocity:0.6
        options:0 animations:apply completion:nil];
    else apply();
}
@end

@interface FFAeroMenu : NSObject
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UIButton *fab;
@property (nonatomic, strong) UIView *sidebar;
@property (nonatomic, strong) UIView *content;
@property (nonatomic, strong) UIView *grid;
@property (nonatomic, strong) UILabel *tabTitle;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, strong) NSMutableDictionary<NSString*, PillSwitch*> *switches;
@property (nonatomic, strong) NSMutableArray<UIButton*> *navItems;
@property (nonatomic, assign) BOOL open;
@property (nonatomic, copy) NSString *activeTab;
@end

@implementation FFAeroMenu

static FFAeroMenu *S;
static NSArray<NSDictionary*> *SECTIONS;

+ (void)start {
    SECTIONS = @[
        @{ @"tab":@"visual", @"num":@"01", @"title":@"Visual", @"items":@[
            @{@"k":@"esp",       @"n":@"ESP Players",  @"d":@"Khung địch",     @"on":@YES},
            @{@"k":@"esp_hp",    @"n":@"ESP Health",   @"d":@"Thanh máu",      @"on":@YES},
            @{@"k":@"esp_dist",  @"n":@"ESP Distance", @"d":@"Khoảng cách",    @"on":@NO},
            @{@"k":@"skeleton",  @"n":@"Skeleton",     @"d":@"Xương địch",     @"on":@NO},
            @{@"k":@"box_style", @"n":@"Box Style",    @"d":@"Corner bracket", @"on":@YES},
            @{@"k":@"enemy_tag", @"n":@"Enemy Tag",    @"d":@"Tên địch",       @"on":@NO},
        ]},
        @{ @"tab":@"aim", @"num":@"02", @"title":@"Aim", @"items":@[
            @{@"k":@"silent",       @"n":@"Silent Aim",     @"d":@"Bắn không cần ngắm",   @"on":@NO},
            @{@"k":@"visible",      @"n":@"Visible Check",  @"d":@"Chỉ aim trong tầm",    @"on":@YES},
            @{@"k":@"ignore_knock", @"n":@"Ignore Knocked", @"d":@"Bỏ qua địch gục",      @"on":@YES},
            @{@"k":@"wall_check",   @"n":@"Wall Check",     @"d":@"Không aim xuyên tường",@"on":@YES},
            @{@"k":@"aim_assist",   @"n":@"Aim Assist",     @"d":@"Kéo tâm nhẹ",          @"on":@NO},
            @{@"k":@"humanize",     @"n":@"Humanize",       @"d":@"Độ trễ giống người",   @"on":@YES},
        ]},
        @{ @"tab":@"combat", @"num":@"03", @"title":@"Combat", @"items":@[
            @{@"k":@"norecoil", @"n":@"No Recoil",     @"d":@"Không giật",        @"on":@NO},
            @{@"k":@"nospread", @"n":@"No Spread",     @"d":@"Không toả đạn",     @"on":@NO},
            @{@"k":@"damage",   @"n":@"High Damage",   @"d":@"Sát thương tối đa", @"on":@NO},
            @{@"k":@"headshot", @"n":@"Auto Headshot", @"d":@"Tự động headshot",  @"on":@NO},
            @{@"k":@"rapid",    @"n":@"Rapid Fire",    @"d":@"Bắn nhanh",         @"on":@NO},
            @{@"k":@"reload",   @"n":@"No Reload",     @"d":@"Không nạp đạn",     @"on":@NO},
        ]},
        @{ @"tab":@"movement", @"num":@"04", @"title":@"Movement", @"items":@[
            @{@"k":@"speed",    @"n":@"Speed Hack",  @"d":@"Tăng tốc",      @"on":@NO},
            @{@"k":@"fly",      @"n":@"Fly",         @"d":@"Bay tự do",     @"on":@NO},
            @{@"k":@"nofall",   @"n":@"No Fall DMG", @"d":@"Không ST rơi",  @"on":@NO},
            @{@"k":@"jump",     @"n":@"Super Jump",  @"d":@"Nhảy cao",      @"on":@NO},
            @{@"k":@"antistun", @"n":@"Anti Stun",   @"d":@"Không choáng",  @"on":@NO},
            @{@"k":@"noclip",   @"n":@"No Clip",     @"d":@"Xuyên vật thể", @"on":@NO},
        ]},
        @{ @"tab":@"misc", @"num":@"05", @"title":@"Misc", @"items":@[
            @{@"k":@"vhc",         @"n":@"Vô Hạn Chíp",  @"d":@"Chip không giảm",   @"on":@YES},
            @{@"k":@"antiban",     @"n":@"Anti-Ban",     @"d":@"Ẩn khỏi ACE",       @"on":@YES},
            @{@"k":@"hide_menu",   @"n":@"Hide Menu",    @"d":@"Ẩn nút nổi",        @"on":@NO},
            @{@"k":@"stream_proof",@"n":@"Stream Proof", @"d":@"Ẩn khi quay",       @"on":@YES},
            @{@"k":@"debug_log",   @"n":@"Debug Log",    @"d":@"Ghi log ra file",   @"on":@NO},
            @{@"k":@"safe_mode",   @"n":@"Safe Mode",    @"d":@"Tắt khi khởi động", @"on":@NO},
        ]},
    ];
    S = [FFAeroMenu new];
    S.switches = [NSMutableDictionary new];
    S.navItems = [NSMutableArray new];
    S.activeTab = @"visual";
    [S build];
}

- (void)build {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.windowLevel = UIWindowLevelAlert + 2000;
    self.window.backgroundColor = UIColor.clearColor;
    self.window.rootViewController = [UIViewController new];
    self.window.hidden = NO;

    self.fab = [UIButton buttonWithType:UIButtonTypeCustom];
    self.fab.frame = CGRectMake(16, 80, 40, 40);
    self.fab.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.72];
    self.fab.layer.cornerRadius = 20;
    self.fab.layer.borderWidth = 0.5;
    self.fab.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    [self.fab addTarget:self action:@selector(toggle)
       forControlEvents:UIControlEventTouchUpInside];
    [self.window addSubview:self.fab];
    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(16, 16, 8, 8)];
    dot.backgroundColor = ACCENT;
    dot.layer.cornerRadius = 4;
    dot.layer.shadowColor = ACCENT.CGColor;
    dot.layer.shadowOpacity = 0.9;
    dot.layer.shadowRadius = 6;
    dot.layer.shadowOffset = CGSizeZero;
    dot.userInteractionEnabled = NO;
    [self.fab addSubview:dot];

    [self buildPanel];
    [[ESPOverlay shared] attachToWindow:self.window];
}

- (void)buildPanel {
    CGFloat W = 820, H = 300;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, H)];
    self.panel.center = CGPointMake(self.window.bounds.size.width/2,
                                    self.window.bounds.size.height/2);
    self.panel.layer.cornerRadius = 14;
    self.panel.layer.masksToBounds = YES;
    self.panel.hidden = YES;

    UIBlurEffect *eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:eff];
    blur.frame = self.panel.bounds;
    [self.panel addSubview:blur];
    UIView *tint = [[UIView alloc] initWithFrame:self.panel.bounds];
    tint.backgroundColor = [UIColor colorWithWhite:0.02 alpha:0.52];
    [self.panel addSubview:tint];

    self.panel.layer.borderWidth = 0.5;
    self.panel.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;

    self.sidebar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 130, H)];
    self.sidebar.backgroundColor = [UIColor colorWithWhite:0.02 alpha:0.42];
    [self.panel addSubview:self.sidebar];

    UIView *vline = [[UIView alloc] initWithFrame:CGRectMake(130, 0, 0.5, H)];
    vline.backgroundColor = LINE;
    [self.panel addSubview:vline];

    [self buildSidebar];
    self.content = [[UIView alloc] initWithFrame:CGRectMake(130, 0, W-130, H)];
    [self.panel addSubview:self.content];
    [self buildContent];
    [self.window addSubview:self.panel];
}

- (void)buildSidebar {
    CGFloat y = 14;
    UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 110, 20)];
    brand.text = @"AERO.";
    brand.textColor = TXT_MAIN;
    brand.font = [UIFont systemFontOfSize:16 weight:UIFontWeightUltraLight];
    [self.sidebar addSubview:brand];
    y += 20;

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 110, 12)];
    sub.text = @"FF · IOS · R260101";
    sub.textColor = TXT_DIM;
    sub.font = [UIFont monospacedSystemFontOfSize:6.5 weight:UIFontWeightMedium];
    [self.sidebar addSubview:sub];
    y += 18;

    for (NSDictionary *s in SECTIONS) {
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.frame = CGRectMake(0, y, 130, 32);
        btn.tag = [s[@"tab"] hash];
        [btn addTarget:self action:@selector(navTapped:)
      forControlEvents:UIControlEventTouchUpInside];
        [self.sidebar addSubview:btn];
        [self.navItems addObject:btn];

        UILabel *idx = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, 20, 12)];
        idx.text = s[@"num"];
        idx.font = [UIFont monospacedSystemFontOfSize:8 weight:UIFontWeightMedium];
        idx.tag = 100;
        [btn addSubview:idx];

        UILabel *ttl = [[UILabel alloc] initWithFrame:CGRectMake(30, 10, 90, 12)];
        ttl.text = s[@"title"];
        ttl.font = [UIFont monospacedSystemFontOfSize:8 weight:UIFontWeightSemibold];
        ttl.tag = 200;
        [btn addSubview:ttl];

        UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 4, 2, 24)];
        bar.backgroundColor = ACCENT;
        bar.tag = 300;
        bar.hidden = YES;
        [btn addSubview:bar];
        y += 32;
    }
    [self refreshNav];
}

- (void)refreshNav {
    for (UIButton *btn in self.navItems) {
        NSString *tab = nil;
        for (NSDictionary *s in SECTIONS)
            if (btn.tag == [s[@"tab"] hash]) { tab = s[@"tab"]; break; }
        BOOL active = [tab isEqualToString:self.activeTab];
        [btn viewWithTag:200].textColor = active ? ACCENT : TXT_MID;
        [btn viewWithTag:100].textColor = active ? ACCENT : TXT_DIM;
        [btn viewWithTag:300].hidden = !active;
    }
}

- (void)navTapped:(UIButton *)btn {
    for (NSDictionary *s in SECTIONS)
        if (btn.tag == [s[@"tab"] hash]) { self.activeTab = s[@"tab"]; break; }
    [self refreshNav];
    [self renderContent];
}

- (void)buildContent {
    CGFloat W = self.panel.bounds.size.width - 130;
    self.tabTitle = [[UILabel alloc] initWithFrame:CGRectMake(18, 12, 200, 18)];
    self.tabTitle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.tabTitle.textColor = TXT_MAIN;
    [self.content addSubview:self.tabTitle];

    self.countLabel = [[UILabel alloc] initWithFrame:CGRectMake(W-108, 14, 90, 14)];
    self.countLabel.font = [UIFont monospacedSystemFontOfSize:7.5 weight:UIFontWeightMedium];
    self.countLabel.textColor = TXT_DIM;
    self.countLabel.textAlignment = NSTextAlignmentRight;
    [self.content addSubview:self.countLabel];

    UIView *div = [[UIView alloc] initWithFrame:CGRectMake(18, 36, W-36, 0.5)];
    div.backgroundColor = LINE;
    [self.content addSubview:div];

    self.grid = [[UIView alloc] initWithFrame:CGRectMake(18, 42, W-36, 300-42-30)];
    [self.content addSubview:self.grid];

    UIView *fl = [[UIView alloc] initWithFrame:CGRectMake(18, 300-24, W-36, 0.5)];
    fl.backgroundColor = LINE;
    [self.content addSubview:fl];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(18, 300-18, 200, 12)];
    hint.text = @"TAP ROW TO TOGGLE";
    hint.font = [UIFont monospacedSystemFontOfSize:7 weight:UIFontWeightMedium];
    hint.textColor = TXT_DIM;
    [self.content addSubview:hint];

    [self renderContent];
}

- (void)renderContent {
    NSDictionary *sec = nil;
    for (NSDictionary *s in SECTIONS)
        if ([s[@"tab"] isEqualToString:self.activeTab]) { sec = s; break; }
    if (!sec) return;

    self.tabTitle.text = sec[@"title"];
    [self.grid.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [self.switches removeAllObjects];

    NSArray *items = sec[@"items"];
    CGFloat cellW = (self.grid.bounds.size.width - 32) / 3;
    CGFloat cellH = 38;
    int col = 0, row = 0;
    for (NSDictionary *it in items) {
        UIView *cell = [self itemCell:it width:cellW];
        cell.frame = CGRectMake(col * (cellW + 16),
                                row * (cellH + 2), cellW, cellH);
        [self.grid addSubview:cell];
        col++; if (col >= 3) { col = 0; row++; }
    }
    [self updateCount];
}

- (UIView *)itemCell:(NSDictionary *)it width:(CGFloat)w {
    UIView *cell = [UIView new];

    UILabel *name = [[UILabel alloc] initWithFrame:CGRectMake(0, 4, w - 40, 12)];
    name.text = it[@"n"];
    name.textColor = TXT_MAIN;
    name.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    [cell addSubview:name];

    UILabel *desc = [[UILabel alloc] initWithFrame:CGRectMake(0, 17, w - 40, 10)];
    desc.text = it[@"d"];
    desc.textColor = TXT_MID;
    desc.font = [UIFont monospacedSystemFontOfSize:7 weight:UIFontWeightRegular];
    [cell addSubview:desc];

    PillSwitch *sw = [[PillSwitch alloc] initWithFrame:CGRectMake(w - 30, 10, 30, 16)];
    [sw setOn:[it[@"on"] boolValue] animated:NO];
    __weak typeof(self) ws = self;
    NSString *key = it[@"k"];
    sw.onChange = ^(BOOL on) {
        [[ESPOverlay shared] setFeature:key enabled:on];
        [ws updateCount];
    };
    sw.tag = 20;
    [cell addSubview:sw];
    self.switches[key] = sw;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(cellTapped:)];
    [cell addGestureRecognizer:tap];
    return cell;
}

- (void)cellTapped:(UITapGestureRecognizer *)g {
    PillSwitch *sw = [g.view viewWithTag:20];
    if (sw) [sw tap];
}

- (void)updateCount {
    NSDictionary *sec = nil;
    for (NSDictionary *s in SECTIONS)
        if ([s[@"tab"] isEqualToString:self.activeTab]) { sec = s; break; }
    if (!sec) return;
    int on = 0;
    for (NSDictionary *it in sec[@"items"]) {
        PillSwitch *sw = self.switches[it[@"k"]];
        if (sw && sw.isOn) on++;
    }
    self.countLabel.text = [NSString stringWithFormat:@"%d / %lu ACTIVE",
                            on, (unsigned long)[sec[@"items"] count]];
}

- (void)toggle {
    self.open = !self.open;
    if (self.open) {
        self.panel.hidden = NO;
        self.panel.transform = CGAffineTransformMakeScale(0.92, 0.92);
        self.panel.alpha = 0;
        [UIView animateWithDuration:0.28 delay:0
            usingSpringWithDamping:0.78 initialSpringVelocity:0.6
            options:0 animations:^{
            self.panel.transform = CGAffineTransformIdentity;
            self.panel.alpha = 1;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.18 animations:^{
            self.panel.alpha = 0;
            self.panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
        } completion:^(BOOL f) { self.panel.hidden = YES; }];
    }
}

@end
