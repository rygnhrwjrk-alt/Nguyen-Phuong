#import "ESP.h"
#import <dlfcn.h>
#import <QuartzCore/QuartzCore.h>

// ================= il2cpp bindings =================
typedef void *(*fn_domain_get)(void);
typedef void **(*fn_domain_asm)(void *, size_t *);
typedef void *(*fn_asm_img)(void *);
typedef void *(*fn_cls_from_name)(void *, const char *, const char *);
typedef void *(*fn_cls_field)(void *, const char *);
typedef void *(*fn_cls_method)(void *, const char *, int);
typedef void (*fn_static_set)(void *, void *);
typedef void (*fn_static_get)(void *, void *);
typedef int (*fn_field_offset)(void *);
typedef void *(*fn_invoke)(void *, void *, void **, void **);

static fn_domain_get    g_domain_get;
static fn_domain_asm    g_domain_asm;
static fn_asm_img       g_asm_img;
static fn_cls_from_name g_cls_from_name;
static fn_cls_field     g_cls_field;
static fn_cls_method    g_cls_method;
static fn_static_set    g_static_set;
static fn_static_get    g_static_get;
static fn_field_offset  g_field_offset;
static fn_invoke        g_invoke;

static void bind_all(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen(NULL, RTLD_NOW);
        if (!h) return;
        g_domain_get    = (fn_domain_get)dlsym(h, "il2cpp_domain_get");
        g_domain_asm    = (fn_domain_asm)dlsym(h, "il2cpp_domain_get_assemblies");
        g_asm_img       = (fn_asm_img)dlsym(h, "il2cpp_assembly_get_image");
        g_cls_from_name = (fn_cls_from_name)dlsym(h, "il2cpp_class_from_name");
        g_cls_field     = (fn_cls_field)dlsym(h, "il2cpp_class_get_field_from_name");
        g_cls_method    = (fn_cls_method)dlsym(h, "il2cpp_class_get_method_from_name");
        g_static_set    = (fn_static_set)dlsym(h, "il2cpp_field_static_set_value");
        g_static_get    = (fn_static_get)dlsym(h, "il2cpp_field_static_get_value");
        g_field_offset  = (fn_field_offset)dlsym(h, "il2cpp_field_get_offset");
        g_invoke        = (fn_invoke)dlsym(h, "il2cpp_runtime_invoke");
    });
}

static void *find_class(const char *name) {
    if (!g_domain_get) return NULL;
    void *d = g_domain_get();
    size_t n = 0;
    void **as = g_domain_asm(d, &n);
    for (size_t i = 0; i < n; i++) {
        void *img = g_asm_img(as[i]);
        void *k = g_cls_from_name(img, "", name);
        if (k) return k;
    }
    return NULL;
}

// ================= Config =================
#define CFG_PATH "/var/mobile/aero_offsets.json"
static NSDictionary *g_cfg = nil;

static NSDictionary *loadCfg(void) {
    if (g_cfg) return g_cfg;
    NSData *d = [NSData dataWithContentsOfFile:@CFG_PATH];
    if (d) g_cfg = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    if (!g_cfg) g_cfg = @{};
    return g_cfg;
}

// ================= Memory patch =================
static void applyPatch(NSString *key, BOOL on) {
    NSDictionary *patch = loadCfg()[@"patches"][key];
    if (!patch) return;
    NSString *clsName = patch[@"class"];
    NSString *fldName = patch[@"field"];
    NSString *dtype = patch[@"dtype"] ?: @"float";
    if (!clsName || !fldName) return;
    void *cls = find_class(clsName.UTF8String);
    if (!cls) return;
    void *fld = g_cls_field(cls, fldName.UTF8String);
    if (!fld) return;

    if ([dtype isEqualToString:@"int"]) {
        int32_t v = on ? [patch[@"on"] intValue] : [patch[@"off"] intValue];
        g_static_set(fld, &v);
    } else if ([dtype isEqualToString:@"float"]) {
        float v = on ? [patch[@"on"] floatValue] : [patch[@"off"] floatValue];
        g_static_set(fld, &v);
    } else if ([dtype isEqualToString:@"bool"]) {
        BOOL v = on ? [patch[@"on"] boolValue] : [patch[@"off"] boolValue];
        g_static_set(fld, &v);
    }
}

// ================= Math =================
static inline Vector3 v3_read(void *b, int o) {
    Vector3 v; memcpy(&v, (char*)b + o, sizeof(v)); return v;
}
static inline float v3_dist(Vector3 a, Vector3 b) {
    float dx=a.x-b.x, dy=a.y-b.y, dz=a.z-b.z;
    return sqrtf(dx*dx+dy*dy+dz*dz);
}
static inline Vector3 aim_euler(Vector3 f, Vector3 t) {
    float dx=t.x-f.x, dy=t.y-f.y, dz=t.z-f.z;
    float h=sqrtf(dx*dx+dz*dz);
    Vector3 e;
    e.x = -atan2f(dy,h)*180.0f/(float)M_PI;
    e.y =  atan2f(dx,dz)*180.0f/(float)M_PI;
    e.z = 0;
    return e;
}

// ================= Overlay =================
@implementation ESPOverlay {
    CADisplayLink *_link;
    NSMutableDictionary<NSString*, NSNumber*> *_state;
    NSTimer *_reapply;
}

+ (instancetype)shared {
    static ESPOverlay *i;
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        bind_all();
        i = [[ESPOverlay alloc] initWithFrame:UIScreen.mainScreen.bounds];
        i->_state = [NSMutableDictionary new];
        i->_reapply = [NSTimer scheduledTimerWithTimeInterval:0.1
                                                       target:i
                                                     selector:@selector(reapply)
                                                     userInfo:nil
                                                      repeats:YES];
    });
    return i;
}

- (instancetype)initWithFrame:(CGRect)f {
    if (self = [super initWithFrame:f]) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    return self;
}

- (void)attachToWindow:(UIWindow *)w {
    self.frame = w.bounds;
    [w addSubview:self];
    [w bringSubviewToFront:self];
}

- (NSDictionary *)loadConfig { return loadCfg(); }
- (void)reloadConfig { g_cfg = nil; loadCfg(); }
- (BOOL)isFeatureOn:(NSString *)key { return [_state[key] boolValue]; }

- (void)setFeature:(NSString *)key enabled:(BOOL)on {
    _state[key] = @(on);
    // Memory patches — apply ngay lập tức
    if ([key isEqualToString:@"vhc"] || [key isEqualToString:@"norecoil"] ||
        [key isEqualToString:@"nospread"] || [key isEqualToString:@"speed"] ||
        [key isEqualToString:@"damage"] || [key isEqualToString:@"reload"] ||
        [key isEqualToString:@"rapid"] || [key isEqualToString:@"nofall"] ||
        [key isEqualToString:@"jump"] || [key isEqualToString:@"antistun"] ||
        [key isEqualToString:@"fly"] || [key isEqualToString:@"noclip"] ||
        [key isEqualToString:@"headshot"] || [key isEqualToString:@"antiban"]) {
        applyPatch(key, on);
    }
    if ([key isEqualToString:@"debug_log"]) {
        [self logToFile:on ? @"debug_log ON" : @"debug_log OFF"];
    }
    if ([key isEqualToString:@"hide_menu"]) {
        // Menu tự xử lý — overlay không can thiệp
    }
}

- (void)logToFile:(NSString *)msg {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"aero.log"];
    NSString *line = [NSString stringWithFormat:@"[%f] %@\n",
                      CFAbsoluteTimeGetCurrent(), msg];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) {
        [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    } else {
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
}

- (void)reapply {
    // Freeze — game có thể reset giá trị
    for (NSString *key in @[@"vhc", @"norecoil", @"nospread", @"speed",
                            @"damage", @"reload", @"rapid", @"nofall",
                            @"jump", @"antistun", @"fly", @"noclip",
                            @"headshot"]) {
        if ([_state[key] boolValue]) applyPatch(key, YES);
    }
}

- (void)tick {
    BOOL needDraw = [_state[@"esp"] boolValue] ||
                    [_state[@"skeleton"] boolValue] ||
                    [_state[@"enemy_tag"] boolValue] ||
                    [_state[@"esp_dist"] boolValue];
    if (needDraw) [self setNeedsDisplay];

    if ([_state[@"silent"] boolValue] || [_state[@"aim_assist"] boolValue]) {
        [self tickAim];
    }
}

// ================= Game access =================
- (void *)gameFacade {
    NSDictionary *esp = loadCfg()[@"esp"];
    void *cls = find_class([esp[@"gamefacade_class"] UTF8String]);
    if (!cls) return NULL;
    void *mInst = g_cls_method(cls, "get_Instance", 0);
    if (mInst) return g_invoke(mInst, NULL, NULL, NULL);
    void *f = g_cls_field(cls, "Instance");
    if (f) { void *p = NULL; g_static_get(f, &p); return p; }
    return NULL;
}

- (void *)localPlayer {
    NSDictionary *esp = loadCfg()[@"esp"];
    void *gm = [self gameFacade];
    if (!gm) return NULL;
    void *clsG = find_class([esp[@"gamefacade_class"] UTF8String]);
    void *fLP = g_cls_field(clsG, [esp[@"local_field"] UTF8String]);
    if (!fLP) return NULL;
    void *p = NULL;
    memcpy(&p, (char*)gm + g_field_offset(fLP), sizeof(void*));
    return p;
}

- (NSArray *)enemies {
    NSMutableArray *out = [NSMutableArray new];
    NSDictionary *esp = loadCfg()[@"esp"];
    void *gm = [self gameFacade];
    if (!gm) return out;
    void *clsG = find_class([esp[@"gamefacade_class"] UTF8String]);
    void *fList = g_cls_field(clsG, [esp[@"player_list_field"] UTF8String]);
    if (!fList) return out;
    void *list = NULL;
    memcpy(&list, (char*)gm + g_field_offset(fList), sizeof(void*));
    if (!list) return out;

    int cnt = *(int*)((char*)list + 0x18);
    void *items = *(void**)((char*)list + 0x20);
    if (cnt <= 0 || cnt > 200 || !items) return out;

    void *clsP = find_class([esp[@"player_class"] UTF8String]);
    void *fPos  = g_cls_field(clsP, [esp[@"position_field"] UTF8String]);
    void *fTeam = g_cls_field(clsP, [esp[@"team_field"] UTF8String]);
    void *fHp   = g_cls_field(clsP, [esp[@"health_field"] UTF8String]);
    if (!fPos || !fTeam || !fHp) return out;

    int oPos = g_field_offset(fPos);
    int oTeam = g_field_offset(fTeam);
    int oHp = g_field_offset(fHp);

    for (int i = 0; i < cnt; i++) {
        void *p = *(void**)((char*)items + 0x20 + i*sizeof(void*));
        if (!p) continue;
        float hp = *(float*)((char*)p + oHp);
        if (hp <= 0) continue;
        int team = *(int*)((char*)p + oTeam);
        Vector3 wp = v3_read(p, oPos);
        [out addObject:@{
            @"obj":  [NSValue valueWithPointer:p],
            @"pos":  [NSValue valueWithBytes:&wp objCType:@encode(Vector3)],
            @"team": @(team),
            @"hp":   @(hp),
        }];
    }
    return out;
}

- (BOOL)w2s:(Vector3)wp out:(CGPoint *)sp {
    NSDictionary *esp = loadCfg()[@"esp"];
    void *clsC = find_class([esp[@"camera_class"] UTF8String]);
    if (!clsC) return NO;
    void *mMain = g_cls_method(clsC, "get_main", 0);
    void *cam = mMain ? g_invoke(mMain, NULL, NULL, NULL) : NULL;
    if (!cam) return NO;
    void *mW = g_cls_method(clsC, [esp[@"w2s_method"] UTF8String], 1);
    if (!mW) return NO;
    void *args[1] = { &wp };
    void *exc = NULL;
    void *ret = g_invoke(mW, cam, args, &exc);
    if (exc || !ret) return NO;
    Vector3 s = *(Vector3*)ret;
    if (s.z <= 0.01f) return NO;
    *sp = CGPointMake(s.x, s.y);
    return YES;
}

// ================= Draw ESP =================
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    // FOV circle
    if ([_state[@"silent"] boolValue] || [_state[@"aim_assist"] boolValue]) {
        NSDictionary *aim = loadCfg()[@"aim"];
        float fov = [aim[@"fov"] floatValue];
        if (fov <= 0) fov = 120;
        CGPoint c = CGPointMake(self.bounds.size.width/2,
                                self.bounds.size.height/2);
        CGContextSetStrokeColorWithColor(ctx,
            [UIColor colorWithWhite:1 alpha:0.22].CGColor);
        CGContextSetLineWidth(ctx, 1.0);
        CGContextStrokeEllipseInRect(ctx,
            CGRectMake(c.x - fov, c.y - fov, fov*2, fov*2));
    }

    if (![_state[@"esp"] boolValue]) return;

    void *lp = [self localPlayer];
    Vector3 lpPos = {0,0,0};
    int lTeam = -1;
    if (lp) {
        NSDictionary *esp = loadCfg()[@"esp"];
        void *clsP = find_class([esp[@"player_class"] UTF8String]);
        void *fPos = g_cls_field(clsP, [esp[@"position_field"] UTF8String]);
        void *fTm  = g_cls_field(clsP, [esp[@"team_field"] UTF8String]);
        if (fPos) lpPos = v3_read(lp, g_field_offset(fPos));
        if (fTm)  lTeam = *(int*)((char*)lp + g_field_offset(fTm));
    }

    for (NSDictionary *e in [self enemies]) {
        if ([e[@"team"] intValue] == lTeam) continue;
        Vector3 wp; [e[@"pos"] getValue:&wp];
        CGPoint sp;
        if (![self w2s:wp out:&sp]) continue;

        float dist = v3_dist(lpPos, wp);
        float h = fmaxf(18, 1800.0f/(dist + 1));
        float w = h * 0.45f;
        CGRect box = CGRectMake(sp.x - w/2, sp.y - h, w, h);

        // Box style — corner bracket hoặc full box
        BOOL bracket = [_state[@"box_style"] boolValue];
        CGContextSetStrokeColorWithColor(ctx,
            [UIColor colorWithRed:1 green:0.22 blue:0.22 alpha:0.95].CGColor);
        CGContextSetLineWidth(ctx, 1.5);
        if (bracket) {
            float bl = h * 0.15f;
            CGContextMoveToPoint(ctx, box.origin.x, box.origin.y + bl);
            CGContextAddLineToPoint(ctx, box.origin.x, box.origin.y);
            CGContextAddLineToPoint(ctx, box.origin.x + bl, box.origin.y);
            CGContextMoveToPoint(ctx, box.origin.x + box.size.width - bl, box.origin.y);
            CGContextAddLineToPoint(ctx, box.origin.x + box.size.width, box.origin.y);
            CGContextAddLineToPoint(ctx, box.origin.x + box.size.width, box.origin.y + bl);
            CGContextMoveToPoint(ctx, box.origin.x, box.origin.y + box.size.height - bl);
            CGContextAddLineToPoint(ctx, box.origin.x, box.origin.y + box.size.height);
            CGContextAddLineToPoint(ctx, box.origin.x + bl, box.origin.y + box.size.height);
            CGContextMoveToPoint(ctx, box.origin.x + box.size.width - bl, box.origin.y + box.size.height);
            CGContextAddLineToPoint(ctx, box.origin.x + box.size.width, box.origin.y + box.size.height);
            CGContextAddLineToPoint(ctx, box.origin.x + box.size.width, box.origin.y + box.size.height - bl);
            CGContextStrokePath(ctx);
        } else {
            CGContextStrokeRect(ctx, box);
        }

        // ESP Health
        if ([_state[@"esp_hp"] boolValue]) {
            float bw = 3, bx = box.origin.x - bw - 3;
            CGContextSetFillColorWithColor(ctx,
                [UIColor colorWithWhite:0 alpha:0.55].CGColor);
            CGContextFillRect(ctx, CGRectMake(bx, box.origin.y, bw, box.size.height));
            float ratio = fmaxf(0, fminf(1, [e[@"hp"] floatValue] / 100.0f));
            CGContextSetFillColorWithColor(ctx,
                [UIColor colorWithRed:0.25 green:1 blue:0.35 alpha:1].CGColor);
            CGContextFillRect(ctx, CGRectMake(bx,
                box.origin.y + box.size.height*(1-ratio),
                bw, box.size.height*ratio));
        }

        // ESP Distance
        if ([_state[@"esp_dist"] boolValue]) {
            NSString *dt = [NSString stringWithFormat:@"%.0fm", dist];
            NSDictionary *attrs = @{
                NSFontAttributeName: [UIFont systemFontOfSize:10 weight:UIFontWeightMedium],
                NSForegroundColorAttributeName: UIColor.whiteColor
            };
            [dt drawAtPoint:CGPointMake(sp.x - 12, box.origin.y - 14)
             withAttributes:attrs];
        }

        // Enemy Tag
        if ([_state[@"enemy_tag"] boolValue]) {
            NSString *tag = [NSString stringWithFormat:@"#%d",
                             (int)[e[@"team"] intValue]];
            NSDictionary *attrs = @{
                NSFontAttributeName: [UIFont systemFontOfSize:9 weight:UIFontWeightBold],
                NSForegroundColorAttributeName:
                    [UIColor colorWithRed:1 green:0.85 blue:0.2 alpha:1]
            };
            [tag drawAtPoint:CGPointMake(sp.x - 10,
                                        box.origin.y + box.size.height + 2)
              withAttributes:attrs];
        }

        // Skeleton
        if ([_state[@"skeleton"] boolValue]) {
            NSArray *bones = loadCfg()[@"bones"];
            if (bones && bones.count > 0) {
                void *obj = [e[@"obj"] pointerValue];
                void *clsP = find_class(
                    [loadCfg()[@"esp"][@"player_class"] UTF8String]);
                NSMutableArray *pts = [NSMutableArray new];
                for (NSDictionary *bone in bones) {
                    void *fB = g_cls_field(clsP, [bone[@"field"] UTF8String]);
                    if (!fB) continue;
                    Vector3 bp = v3_read(obj, g_field_offset(fB));
                    CGPoint bsp;
                    if (![self w2s:bp out:&bsp]) continue;
                    [pts addObject:[NSValue valueWithCGPoint:bsp]];
                }
                CGContextSetStrokeColorWithColor(ctx,
                    [UIColor colorWithRed:0.9 green:0.9 blue:0.9 alpha:0.8].CGColor);
                CGContextSetLineWidth(ctx, 1.0);
                for (int i = 0; i < pts.count - 1; i++) {
                    CGPoint a = [pts[i] CGPointValue];
                    CGPoint b = [pts[i+1] CGPointValue];
                    CGContextMoveToPoint(ctx, a.x, a.y);
                    CGContextAddLineToPoint(ctx, b.x, b.y);
                }
                CGContextStrokePath(ctx);
            }
        }
    }
}

// ================= Aimbot =================
- (void)tickAim {
    void *lp = [self localPlayer];
    if (!lp) return;

    NSDictionary *esp = loadCfg()[@"esp"];
    NSDictionary *aim = loadCfg()[@"aim"];
    void *clsP = find_class([esp[@"player_class"] UTF8String]);
    void *fPos = g_cls_field(clsP, [esp[@"position_field"] UTF8String]);
    void *fTeam = g_cls_field(clsP, [esp[@"team_field"] UTF8String]);
    void *fRot = g_cls_field(clsP, [esp[@"rotation_field"] UTF8String]);
    if (!fPos || !fTeam || !fRot) return;

    Vector3 lpPos = v3_read(lp, g_field_offset(fPos));
    int lTeam = *(int*)((char*)lp + g_field_offset(fTeam));

    float fov = [aim[@"fov"] floatValue];
    if (fov <= 0) fov = 120;
    CGPoint center = CGPointMake(self.bounds.size.width/2,
                                 self.bounds.size.height/2);

    float bestDist = fov;
    NSDictionary *best = nil;
    for (NSDictionary *e in [self enemies]) {
        if ([e[@"team"] intValue] == lTeam) continue;
        Vector3 ep; [e[@"pos"] getValue:&ep];
        CGPoint sp;
        if (![self w2s:ep out:&sp]) continue;
        float dx = sp.x - center.x;
        float dy = sp.y - center.y;
        float d = sqrtf(dx*dx + dy*dy);
        if (d < bestDist) { bestDist = d; best = e; }
    }
    if (!best) return;

    Vector3 tp; [best[@"pos"] getValue:&tp];
    Vector3 aimVec = aim_euler(lpPos, tp);
    memcpy((char*)lp + g_field_offset(fRot), &aimVec, sizeof(Vector3));
}

@end
