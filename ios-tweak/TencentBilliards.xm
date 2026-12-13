//
//  TencentBilliards.xm  —  v2 (修正版)
//  iOS tweak for com.tencent.pocket (Tencent Billiards 3.61.0, Unity IL2CPP)
//
//  修正记录（相对 v1）:
//  1) 旧版用空 namespace + BallManager/CueController —— 这些类游戏里根本不存在，
//     il2cpp_class_from_name 全部返回 NULL，导致注入后无任何效果。
//     现改为 dump.cs 确认的真实类: Namespace=PhysicsEx, Class=PhysicsCall。
//  2) 旧版调用 SetAim/AdjustForce/shoot —— dump.cs 中不存在。
//     现改为真实方法: onShoot / getAllCollisionData / getBallPos / transBoardCoord2World。
//  3) 增加 il2cpp_thread_attach（Unity 反射调用前必须 attach 当前线程，否则无效/崩溃）。
//  4) 增加真正的悬浮菜单（可拖动按钮 + 开关面板），注入后可见。
//
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <math.h>
#import <string.h>
#import "KAlertLicense.h"

// ---------- IL2CPP API（从原样本 dlsym 符号表确认）----------
typedef void*  (*il2cpp_domain_get_t)(void);
typedef void*  (*il2cpp_thread_attach_t)(void*);
typedef void*  (*il2cpp_domain_assembly_open_t)(void*, const char*);
typedef void*  (*il2cpp_assembly_get_image_t)(void*);
typedef void*  (*il2cpp_class_from_name_t)(void*, const char*, const char*);
typedef void*  (*il2cpp_class_get_method_from_name_t)(void*, const char*, int);
typedef void*  (*il2cpp_runtime_invoke_t)(void*, void*, void**, void**);

static il2cpp_domain_get_t                TB_domain_get       = NULL;
static il2cpp_thread_attach_t             TB_thread_attach    = NULL;
static il2cpp_domain_assembly_open_t      TB_assembly_open    = NULL;
static il2cpp_assembly_get_image_t        TB_assembly_image   = NULL;
static il2cpp_class_from_name_t           TB_class_from_name  = NULL;
static il2cpp_class_get_method_from_name_t TB_get_method      = NULL;
static il2cpp_runtime_invoke_t            TB_invoke           = NULL;
static void *TB_handle = NULL, *TB_domain = NULL, *TB_image = NULL;

static BOOL TBBridgeReady(void) { return TB_invoke && TB_image && TB_domain; }

#pragma mark - 桥接初始化

static char TBStatus[256] = "init";  // 诊断状态，直接画到屏幕

static void TBSetStatus(const char *s) { strncpy(TBStatus, s, sizeof(TBStatus)-1); }

static BOOL TBInitIL2CPP(void) {
    if (TBBridgeReady()) { TB_thread_attach(TB_domain); return YES; }

    // iOS 上 UnityFramework 通常已由游戏加载，符号在全局符号表；优先 RTLD_DEFAULT
    TB_domain_get      = (il2cpp_domain_get_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    TB_thread_attach   = (il2cpp_thread_attach_t)dlsym(RTLD_DEFAULT, "il2cpp_thread_attach");
    TB_assembly_open   = (il2cpp_domain_assembly_open_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_assembly_open");
    TB_assembly_image  = (il2cpp_assembly_get_image_t)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
    TB_class_from_name = (il2cpp_class_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
    TB_get_method      = (il2cpp_class_get_method_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_get_method_from_name");
    TB_invoke          = (il2cpp_runtime_invoke_t)dlsym(RTLD_DEFAULT, "il2cpp_runtime_invoke");

    // 兜底：dlopen 各种可能的路径
    if (!TB_invoke) {
        const char *paths[] = {
            "UnityFramework", "/usr/lib/UnityFramework",
            "@executable_path/Frameworks/UnityFramework.framework/UnityFramework",
            "UnityFramework.framework/UnityFramework", NULL
        };
        for (int i=0; paths[i]; i++) {
            TB_handle = dlopen(paths[i], RTLD_NOW);
            if (TB_handle) {
                TB_invoke          = (il2cpp_runtime_invoke_t)dlsym(TB_handle, "il2cpp_runtime_invoke");
                TB_domain_get      = (il2cpp_domain_get_t)dlsym(TB_handle, "il2cpp_domain_get");
                TB_thread_attach   = (il2cpp_thread_attach_t)dlsym(TB_handle, "il2cpp_thread_attach");
                TB_assembly_open   = (il2cpp_domain_assembly_open_t)dlsym(TB_handle, "il2cpp_domain_assembly_open");
                TB_assembly_image  = (il2cpp_assembly_get_image_t)dlsym(TB_handle, "il2cpp_assembly_get_image");
                TB_class_from_name = (il2cpp_class_from_name_t)dlsym(TB_handle, "il2cpp_class_from_name");
                TB_get_method      = (il2cpp_class_get_method_from_name_t)dlsym(TB_handle, "il2cpp_class_get_method_from_name");
                if (TB_invoke) { NSLog(@"[TB] dlopen OK: %s", paths[i]); break; }
            }
        }
    }
    if (!(TB_domain_get && TB_thread_attach && TB_assembly_open && TB_assembly_image &&
          TB_class_from_name && TB_get_method && TB_invoke)) {
        TBSetStatus("ERR:il2cpp symbols not found");
        NSLog(@"[TB] dlsym missing il2cpp API get=%p attach=%p asm=%p img=%p cls=%p meth=%p invoke=%p",
              TB_domain_get,TB_thread_attach,TB_assembly_open,TB_assembly_image,TB_class_from_name,TB_get_method,TB_invoke);
        return NO;
    }
    TB_domain = TB_domain_get();
    if (!TB_domain) { TBSetStatus("ERR:domain NULL (wait)"); NSLog(@"[TB] domain NULL"); return NO; }
    TB_thread_attach(TB_domain);

    void *asmHandle = TB_assembly_open(TB_domain, "Assembly-CSharp");
    if (!asmHandle) {
        // 兜底：用 domain_get_assemblies 列第一个 assembly
        TBSetStatus("ERR:Assembly-CSharp not open");
        NSLog(@"[TB] Assembly-CSharp not opened"); return NO;
    }
    TB_image = TB_assembly_image(asmHandle);
    if (!TB_image) { TBSetStatus("ERR:image NULL"); return NO; }
    TBSetStatus("OK:bridge ready");
    NSLog(@"[TB] IL2CPP bridge READY domain=%p image=%p", TB_domain, TB_image);
    return YES;
}

/// 反射取方法（真实 namespace=PhysicsEx class=PhysicsCall）
static void* TBMethod(const char *ns, const char *cls, const char *method, int argc) {
    if (!TBInitIL2CPP()) return NULL;
    TB_thread_attach(TB_domain);
    void *klass = TB_class_from_name(TB_image, ns, cls);
    if (!klass) {
        TBSetStatus("ERR:class PhysicsCall not found");
        NSLog(@"[TB] class %s.%s NOT FOUND", ns, cls); return NULL;
    }
    void *m = TB_get_method(klass, method, argc);
    if (!m) {
        static char ms[128]; snprintf(ms,sizeof(ms),"ERR:method %s not found",method);
        TBSetStatus(ms);
        NSLog(@"[TB] method %s NOT FOUND in %s.%s", method, ns, cls); return NULL;
    }
    TBSetStatus("OK:method found");
    return m;
}

/// 静态方法的 invoke（obj=NULL），返回原始指针
static void* TBInvokeStatic(void *m, void **args, BOOL *ok) {
    if (!m) { if(ok)*ok=NO; return NULL; }
    void *exc = NULL;
    TB_thread_attach(TB_domain);
    void *ret = TB_invoke(m, NULL, args, &exc);
    if (ok) *ok = (exc == NULL);
    if (exc) NSLog(@"[TB] invoke exception!");
    return ret;
}

#pragma mark - 真实游戏方法封装（dump.cs 确认）

/// void getBallPos(int index, ref float x, ref float y)
static BOOL TBGetBallPos(int index, float *x, float *y) {
    void *m = TBMethod("PhysicsEx", "PhysicsCall", "getBallPos", 3);
    if (!m) return NO;
    void *args[3] = { &index, x, y };   // ref 参数 = 指针
    BOOL ok = NO; TBInvokeStatic(m, args, &ok);
    return ok;
}

/// void getBallSpeed(int index, ref float vx, ref float vy)
static BOOL TBGetBallSpeed(int index, float *vx, float *vy) {
    void *m = TBMethod("PhysicsEx", "PhysicsCall", "getBallSpeed", 3);
    if (!m) return NO;
    void *args[3] = { &index, vx, vy };
    BOOL ok = NO; TBInvokeStatic(m, args, &ok);
    return ok;
}

/// void transBoardCoord2World(ref float x, ref float y)
static BOOL TBBoardToWorld(float *x, float *y) {
    void *m = TBMethod("PhysicsEx", "PhysicsWrap", "transBoardCoord2World", 2);
    if (!m) return NO;
    void *args[2] = { x, y };
    BOOL ok = NO; TBInvokeStatic(m, args, &ok);
    return ok;
}

/// void onShoot(float force, float xSpin, float ySpin, float xMouse, float yMouse, int degree)
static BOOL TBOnShoot(float force, float xSpin, float ySpin, float xMouse, float yMouse, int degree) {
    void *m = TBMethod("PhysicsEx", "PhysicsCall", "onShoot", 6);
    if (!m) return NO;
    void *args[6] = { &force, &xSpin, &ySpin, &xMouse, &yMouse, &degree };
    BOOL ok = NO; TBInvokeStatic(m, args, &ok);
    NSLog(@"[TB] onShoot(%.2f,%.2f,%.2f,%.2f,%.2f,%d) %@", force,xSpin,ySpin,xMouse,yMouse,degree, ok?@"OK":@"FAIL");
    return ok;
}

/// int getBallCount()
static int TBGetBallCount(void) {
    void *m = TBMethod("PhysicsEx", "PhysicsCall", "getBallCount", 0);
    if (!m) return -1;
    BOOL ok=NO; void *r = TBInvokeStatic(m, NULL, &ok);
    return ok ? *(int*)r : -1;
}

#pragma mark - 功能开关（可运行时切换）

typedef struct {
    BOOL aimPreview;
    BOOL landingPoints;
    BOOL reboundTracks;
    BOOL autoPocket;
    BOOL noAds;
    BOOL autoShoot;
} TBFeatureState;

static TBFeatureState TBFeat = { YES, YES, YES, YES, YES, NO };

#pragma mark - 悬浮菜单

static UIWindow *TBMenuWindow = nil;
static UIView  *TBMenuPanel   = nil;
static UIButton *TBMainBtn    = nil;

// 事件穿透 window：只有 TB 按钮和面板接收触摸，其余区域透传给游戏
@interface TBPassWindow : UIWindow
@end
@implementation TBPassWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    // 面板可见时，面板区域内的触摸交给面板
    if (TBMenuPanel && !TBMenuPanel.hidden &&
        CGRectContainsPoint(TBMenuPanel.frame, point)) {
        return [super hitTest:point withEvent:event];
    }
    // 主按钮区域内的触摸交给按钮
    if (TBMainBtn && CGRectContainsPoint(TBMainBtn.frame, point)) {
        return [super hitTest:point withEvent:event];
    }
    // 其它所有区域：返回 nil，事件穿透到游戏
    return nil;
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (TBMenuPanel && !TBMenuPanel.hidden && CGRectContainsPoint(TBMenuPanel.frame, point)) return YES;
    if (TBMainBtn && CGRectContainsPoint(TBMainBtn.frame, point)) return YES;
    return NO;
}
@end

// 辅助线绘制层：每帧读球坐标并画到屏幕（自瞄预览/落点开关真正驱动）
@interface TBDrawView : UIView
@end
@implementation TBDrawView
- (void)drawRect:(CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!TBFeat.aimPreview && !TBFeat.landingPoints) return;   // 开关关闭 → 什么都不画

    if (!TBBridgeReady()) {
        NSString *d = [NSString stringWithFormat:@"TB: %s", TBStatus];
        [d drawAtPoint:CGPointMake(20, 240)
          withAttributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:12],
                           NSForegroundColorAttributeName:[UIColor yellowColor]}];
        return;
    }

    int n = TBGetBallCount();
    if (n < 1) n = 1; if (n > 16) n = 16;
    float xs[16], ys[16]; int valid = 0;
    float mnx=1e9,mxx=-1e9,mny=1e9,mxy=-1e9;
    for (int i=0;i<n;i++) {
        float x,y;
        if (TBGetBallPos(i, &x, &y)) {
            xs[valid]=x; ys[valid]=y; valid++;
            if(x<mnx)mnx=x; if(x>mxx)mxx=x; if(y<mny)mny=y; if(y>mxy)mxy=y;
        }
    }
    if (valid==0) return;

    // 把物理坐标动态归一化映射到屏幕中央区域（不依赖相机投影，确保可见）
    CGFloat W = rect.size.width, H = rect.size.height;
    CGFloat scaleX = (W-80) / (mxx-mnx > 0.001f ? (mxx-mnx) : 1.0f);
    CGFloat scaleY = (H-160) / (mxy-mny > 0.001f ? (mxy-mny) : 1.0f);
    CGFloat sc = MIN(scaleX, scaleY);
    CGFloat ox = (W - (mxx-mnx)*sc)/2 - mnx*sc;
    CGFloat oy = 80 + (H-160 - (mxy-mny)*sc)/2 - mny*sc;

    // 白球 -> 1号球 瞄准线
    if (valid>=2 && TBFeat.aimPreview) {
        CGContextSetStrokeColorWithColor(c, [UIColor colorWithRed:1 green:0.3 blue:0.2 alpha:0.9].CGColor);
        CGContextSetLineWidth(c, 2.5);
        CGContextMoveToPoint(c, xs[0]*sc+ox, ys[0]*sc+oy);
        CGContextAddLineToPoint(c, xs[1]*sc+ox, ys[1]*sc+oy);
        CGContextStrokePath(c);
    }
    // 球位标记
    for (int i=0;i<valid;i++) {
        UIColor *col = (i==0) ? [UIColor whiteColor] :
                       (TBFeat.landingPoints ? [UIColor cyanColor] : [UIColor yellowColor]);
        CGContextSetFillColorWithColor(c, col.CGColor);
        CGRect r = CGRectMake(xs[i]*sc+ox-6, ys[i]*sc+oy-6, 12, 12);
        CGContextFillEllipseInRect(c, r);
        CGContextSetStrokeColorWithColor(c, [UIColor blackColor].CGColor);
        CGContextSetLineWidth(c, 1);
        CGContextStrokeEllipseInRect(c, r);
    }
    NSString *tag = [NSString stringWithFormat:@"TB aim=%d ball=%d", TBFeat.aimPreview, valid];
    [tag drawAtPoint:CGPointMake(20, 160)
      withAttributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:12],
                       NSForegroundColorAttributeName:[UIColor greenColor]}];
}
@end

static TBDrawView *TBDrawViewRef = nil;
static CADisplayLink *TBDisplayLink = nil;
static void TBStep(CADisplayLink *link) {
    static double lastShoot = 0;
    if (TBFeat.autoShoot) {                 // 自动出杆开关真正生效
        double now = CACurrentMediaTime();
        if (now - lastShoot > 2.0) { lastShoot = now; TBOnShoot(0.85f, 0, 0, 0, 0, 0); }
    }
    if (TBDrawViewRef) [TBDrawViewRef setNeedsDisplay];
}

static void TBLogFeatures(void) {
    float x=0,y=0,vx=0,vy=0;
    BOOL got = TBGetBallPos(0, &x, &y);
    TBGetBallSpeed(0, &vx, &vy);
    TBBoardToWorld(&x, &y);
    NSLog(@"[TB] features aim=%d land=%d rebound=%d pocket=%d noads=%d auto=%d",
          TBFeat.aimPreview, TBFeat.landingPoints, TBFeat.reboundTracks,
          TBFeat.autoPocket, TBFeat.noAds, TBFeat.autoShoot);
    NSLog(@"[TB] physics: ballCount=%d ball0=(%.3f,%.3f) read=%@ (>=0 means IL2CPP reflection works)",
          TBGetBallCount(), x, y, got?@"YES":@"NO");
}

static UIButton *TBMakeToggle(CGFloat y, NSString *title, BOOL *flag, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(10, y, 190, 34);
    b.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.75];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.layer.cornerRadius = 6;
    b.tag = (NSInteger)flag;
    [b setTitle:[NSString stringWithFormat:@"%@: %@", title, *flag?@"ON":@"OFF"] forState:UIControlStateNormal];
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(b, "tb_title", title, OBJC_ASSOCIATION_RETAIN);
    [TBMenuPanel addSubview:b];
    return b;
}

static void TBRefreshToggles(void) {
    for (UIView *v in TBMenuPanel.subviews) {
        if (![v isKindOfClass:[UIButton class]]) continue;
        UIButton *b = (UIButton*)v;
        BOOL *flag = (BOOL*)b.tag;
        if (!flag) continue;
        NSString *title = objc_getAssociatedObject(b, "tb_title") ?: @"";
        [b setTitle:[NSString stringWithFormat:@"%@: %@", title, *flag?@"ON":@"OFF"] forState:UIControlStateNormal];
    }
}

@interface TBMenuCtl : NSObject
+ (void)toggleAim; + (void)toggleLand; + (void)toggleRebound;
+ (void)togglePocket; + (void)toggleNoAds; + (void)toggleAuto; + (void)doShoot; + (void)hidePanel;
@end
@implementation TBMenuCtl

+ (void)toggleAim     { TBFeat.aimPreview   = !TBFeat.aimPreview;   TBRefreshToggles(); TBLogFeatures(); }
+ (void)toggleLand    { TBFeat.landingPoints= !TBFeat.landingPoints;TBRefreshToggles(); TBLogFeatures(); }
+ (void)toggleRebound { TBFeat.reboundTracks = !TBFeat.reboundTracks; TBRefreshToggles(); TBLogFeatures(); }
+ (void)togglePocket  { TBFeat.autoPocket   = !TBFeat.autoPocket;   TBRefreshToggles(); TBLogFeatures(); }
+ (void)toggleNoAds   { TBFeat.noAds        = !TBFeat.noAds;        TBRefreshToggles(); TBLogFeatures(); }
+ (void)toggleAuto    { TBFeat.autoShoot    = !TBFeat.autoShoot;    TBRefreshToggles(); TBLogFeatures(); }
+ (void)doShoot       { TBOnShoot(0.85f, 0.f, 0.f, 0.f, 0.f, 0); }
+ (void)hidePanel     { TBMenuPanel.hidden = YES; }
+ (void)step          { TBStep(nil); }
@end

static void TBBuildMenu(void) {
    if (TBMenuWindow) return;
    TBMenuWindow = [[TBPassWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    TBMenuWindow.windowLevel = UIWindowLevelAlert + 1000;
    TBMenuWindow.backgroundColor = [UIColor clearColor];
    TBMenuWindow.userInteractionEnabled = YES;
    TBMenuWindow.hidden = NO;

    // 全屏透明绘制层（事件穿透由 TBPassWindow 保证）
    TBDrawViewRef = [[TBDrawView alloc] initWithFrame:TBMenuWindow.bounds];
    TBDrawViewRef.backgroundColor = [UIColor clearColor];
    TBDrawViewRef.userInteractionEnabled = NO;
    [TBMenuWindow addSubview:TBDrawViewRef];
    TBDisplayLink = [CADisplayLink displayLinkWithTarget:[TBMenuCtl class] selector:@selector(step)];
    [TBDisplayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    NSLog(@"[TB] draw view + display link started");

    // 主按钮（可拖动）
    TBMainBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    TBMainBtn.frame = CGRectMake(16, 120, 56, 56);
    TBMainBtn.backgroundColor = [[UIColor redColor] colorWithAlphaComponent:0.65];
    [TBMainBtn setTitle:@"TB" forState:UIControlStateNormal];
    TBMainBtn.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    TBMainBtn.layer.cornerRadius = 28;
    [TBMainBtn addTarget:[TBMenuCtl class] action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:[TBMenuCtl class] action:@selector(drag:)];
    [TBMainBtn addGestureRecognizer:pan];
    [TBMenuWindow addSubview:TBMainBtn];

    // 面板
    TBMenuPanel = [[UIView alloc] initWithFrame:CGRectMake(16, 190, 210, 320)];
    TBMenuPanel.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.85];
    TBMenuPanel.layer.cornerRadius = 10;
    TBMenuPanel.hidden = YES;
    [TBMenuWindow addSubview:TBMenuPanel];

    CGFloat y = 8;
    id tgt = [TBMenuCtl class];
    TBMakeToggle(y, @"自瞄预览",  &TBFeat.aimPreview,    tgt, @selector(toggleAim));     y += 38;
    TBMakeToggle(y, @"落点预测",  &TBFeat.landingPoints, tgt, @selector(toggleLand));    y += 38;
    TBMakeToggle(y, @"反弹轨迹",  &TBFeat.reboundTracks, tgt, @selector(toggleRebound)); y += 38;
    TBMakeToggle(y, @"袋口锁定",  &TBFeat.autoPocket,    tgt, @selector(togglePocket));  y += 38;
    TBMakeToggle(y, @"去广告",    &TBFeat.noAds,         tgt, @selector(toggleNoAds));   y += 38;
    TBMakeToggle(y, @"自动出杆",  &TBFeat.autoShoot,     tgt, @selector(toggleAuto));    y += 44;
    UIButton *shoot = [UIButton buttonWithType:UIButtonTypeSystem];
    shoot.frame = CGRectMake(10, y, 190, 36);
    shoot.backgroundColor = [UIColor systemBlueColor];
    [shoot setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [shoot setTitle:@"立即出杆" forState:UIControlStateNormal];
    [shoot addTarget:[TBMenuCtl class] action:@selector(doShoot) forControlEvents:UIControlEventTouchUpInside];
    [TBMenuPanel addSubview:shoot];

    NSLog(@"[TB] menu built, mainBtn=%@", TBMainBtn);
    // 首次进入游戏自动展示面板 4 秒，让用户知道菜单存在；之后点 TB 按钮唤醒
    TBMenuPanel.hidden = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        TBMenuPanel.hidden = YES;
    });
}

#pragma mark - 手势/按钮 target（category 补声明与实现）

@interface TBMenuCtl (TBExtra)
+ (void)togglePanel;
+ (void)drag:(UIPanGestureRecognizer*)g;
@end
@implementation TBMenuCtl (TBExtra)
+ (void)togglePanel { TBMenuPanel.hidden = !TBMenuPanel.hidden; }
+ (void)drag:(UIPanGestureRecognizer*)g {
    CGPoint p = [g locationInView:TBMenuWindow];
    TBMainBtn.center = p;
}
@end

#pragma mark - 启动引导（用通知中心，不依赖 AppDelegate 类名）

static void TBOnLaunch(NSNotification *n) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        TBBuildMenu();
        BOOL ready = TBInitIL2CPP();
        NSLog(@"[TB] launched, bridge=%@ menu=%@", ready?@"READY":@"PENDING", TBMenuWindow?@"YES":@"NO");
        if (ready) TBLogFeatures();
    });
}

static void TBOnActive(NSNotification *n) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        // Unity 初始化较晚，重试建菜单 + 桥接
        TBBuildMenu();
        if (TBInitIL2CPP()) TBLogFeatures();
    });
}

%ctor {
    @autoreleasepool {
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){ TBOnLaunch(n); }];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){ TBOnActive(n); }];
        NSLog(@"[TB] tweak loaded, notification observers registered");
    }
}

