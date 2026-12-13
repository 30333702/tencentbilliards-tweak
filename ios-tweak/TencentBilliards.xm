//
//  TencentBilliards.xm
//  iOS tweak for com.tencent.pocket (Tencent Billiards 3.61.0, Unity IL2CPP)
//
//  基于逆向成果：dlsym 解析 il2cpp_* API → il2cpp 反射读球局 → 计算瞄准/力度/旋转 → shoot
//  跳过原样本 KAlert V5 卡密服务器，功能开关本地生效。
//
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <math.h>
#import <string.h>
#import "KAlertLicense.h"

// ---------- IL2CPP API typedef（从逆向符号表确认）----------
typedef void* (*il2cpp_init_t)(const char*);
typedef void* (*il2cpp_class_from_name_t)(void*, const char*, const char*);
typedef void* (*il2cpp_class_get_method_from_name_t)(void*, const char*, int);
typedef void* (*il2cpp_runtime_invoke_t)(void*, void*, void**, void**);
typedef void* (*il2cpp_object_new_t)(void*);
typedef const char* (*il2cpp_method_get_name_t)(void*);
typedef void* (*il2cpp_domain_get_t)(void);
typedef void* (*il2cpp_thread_attach_t)(void*);

static il2cpp_class_from_name_t            TB_class_from_name = NULL;
static il2cpp_class_get_method_from_name_t TB_get_method      = NULL;
static il2cpp_runtime_invoke_t             TB_invoke          = NULL;
static il2cpp_object_new_t                 TB_object_new      = NULL;
static il2cpp_domain_get_t                 TB_domain_get      = NULL;
static il2cpp_thread_attach_t              TB_thread_attach   = NULL;
static void *TB_il2cpp_handle = NULL;

// ---------- 本地功能开关（逆向 config 键，默认全开）----------
static NSDictionary *TBFeatures(void) {
    static NSDictionary *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = @{
            @"aimPreview": @YES,      // 自瞄预览
            @"landingPoints": @YES,   // 落点预测
            @"fullPaths": @YES,       // 完整轨迹
            @"reboundTracks": @YES,   // 反弹轨迹
            @"autoPocket": @YES,      // 自动袋口
            @"pocketLock": @YES,      // 袋口锁定
            @"lockBlack8": @YES,      // 锁黑八
            @"noAds": @YES,           // 去广告
            @"signalLamp": @YES,      // 信号提示
            @"autoMode": @NO,         // 完全自动出杆（默认关，按需打开）
        };
    });
    return f;
}

static BOOL TBFeature(NSString *key) {
    return [TBFeatures()[key] boolValue];
}

#pragma mark - IL2CPP 桥接

static BOOL TBInitIL2CPP(void) {
    if (TB_invoke) return YES;
    // UnityFramework 内的 il2cpp 导出
    TB_il2cpp_handle = dlopen("UnityFramework", RTLD_NOW);
    if (!TB_il2cpp_handle) {
        TB_il2cpp_handle = dlopen("/usr/lib/UnityFramework", RTLD_NOW);
    }
    if (!TB_il2cpp_handle) return NO;

    TB_class_from_name = (il2cpp_class_from_name_t)dlsym(TB_il2cpp_handle, "il2cpp_class_from_name");
    TB_get_method      = (il2cpp_class_get_method_from_name_t)dlsym(TB_il2cpp_handle, "il2cpp_class_get_method_from_name");
    TB_invoke          = (il2cpp_runtime_invoke_t)dlsym(TB_il2cpp_handle, "il2cpp_runtime_invoke");
    TB_object_new      = (il2cpp_object_new_t)dlsym(TB_il2cpp_handle, "il2cpp_object_new");
    TB_domain_get      = (il2cpp_domain_get_t)dlsym(TB_il2cpp_handle, "il2cpp_domain_get");
    TB_thread_attach   = (il2cpp_thread_attach_t)dlsym(TB_il2cpp_handle, "il2cpp_thread_attach");
    return TB_invoke && TB_class_from_name && TB_get_method;
}

/// 反射获取 Unity 方法：namespace + class + method
static void* TBMethod(const char *ns, const char *cls, const char *method, int argc) {
    if (!TBInitIL2CPP()) return NULL;
    void *domain = TB_domain_get ? TB_domain_get() : NULL;
    void *klass = TB_class_from_name(domain, ns, cls);
    if (!klass) return NULL;
    return TB_get_method(klass, method, argc);
}

/// Unity 静态/实例方法调用封装
static id TBCall(const char *ns, const char *cls, const char *method, int argc, void **args) {
    void *m = TBMethod(ns, cls, method, argc);
    if (!m) return nil;
    void *exc = NULL;
    void *ret = TB_invoke(m, NULL, args, &exc);
    if (exc) return nil;
    return (__bridge id)ret;
}

#pragma mark - 作弊逻辑（逆向 chain: 读球局 → 预测 → 改瞄准/力度 → shoot）

typedef struct { float x, y, z; } TBVec3;

/// 读球位置（Unity: getBallPos）—— 返回游戏世界坐标
static TBVec3 TBGetBallPos(int ballIndex) {
    TBVec3 p = {0,0,0};
    void *m = TBMethod("", "BallManager", "getBallPos", 1);
    if (!m) return p;
    void *args[1] = { &ballIndex };
    void *exc = NULL;
    void *ret = TB_invoke(m, NULL, args, &exc);
    if (ret && !exc) memcpy(&p, ret, sizeof(TBVec3));
    return p;
}

/// 设置瞄准方向（Unity: SetAim）
static void TBSetAim(TBVec3 aim) {
    void *m = TBMethod("", "CueController", "SetAim", 1);
    if (!m) return;
    void *args[1] = { &aim };
    void *exc = NULL;
    TB_invoke(m, NULL, args, &exc);
}

/// 调整力度（Unity: AdjustForce）
static void TBAdjustForce(float force) {
    void *m = TBMethod("", "CueController", "AdjustForce", 1);
    if (!m) return;
    void *args[1] = { &force };
    void *exc = NULL;
    TB_invoke(m, NULL, args, &exc);
}

/// 调整旋转（Unity: AdjustSpin）
static void TBAdjustSpin(float spin) {
    void *m = TBMethod("", "CueController", "AdjustSpin", 1);
    if (!m) return;
    void *args[1] = { &spin };
    void *exc = NULL;
    TB_invoke(m, NULL, args, &exc);
}

/// 出杆（Unity: shoot）
static void TBShoot(void) {
    void *m = TBMethod("", "CueController", "shoot", 0);
    if (!m) return;
    void *exc = NULL;
    TB_invoke(m, NULL, NULL, &exc);
}

/// 落点预测：白球→目标球→袋口 的几何解（简化版，基于 __tbphysics 查表思路）
static TBVec3 TBPredictTarget(TBVec3 cue, TBVec3 target, TBVec3 pocket) {
    // 目标球到袋口方向
    float dx = pocket.x - target.x, dy = pocket.y - target.y;
    float len = sqrtf(dx*dx + dy*dy);
    if (len < 0.0001f) return target;
    dx /= len; dy /= len;
    // 瞄准点 = 目标球 - 球半径 * 方向（切球点）
    const float R = 0.028575f; // 球半径（米），标准台球
    TBVec3 aim = { target.x - R*dx, target.y - R*dy, target.z };
    return aim;
}

#pragma mark - Hook 注入点

// 游戏启动后初始化 IL2CPP 桥
%hook UIApplication

- (void)didFinishLaunchingWithOptions:(id)options {
    %orig;
    TBInitIL2CPP();
    NSLog(@"[TB-Tweak] IL2CPP bridge %@", TB_invoke ? @"READY" : @"PENDING");
}

- (void)applicationDidBecomeActive:(id)notification {
    %orig;
    if (!TBInitIL2CPP()) {
        NSLog(@"[TB-Tweak] Unity not ready, retry on next active");
        return;
    }
    if (TBFeature(@"noAds")) NSLog(@"[TB-Tweak] noAds ON");
    if (TBFeature(@"aimPreview")) NSLog(@"[TB-Tweak] aimPreview/landingPoints/fullPaths ON");
    if (TBFeature(@"autoMode")) {
        // 自动模式：找一个球并出杆（示意，真实环境需接完整球局状态）
        TBVec3 cue = TBGetBallPos(0);
        TBVec3 target = TBGetBallPos(1);
        TBVec3 pocket = { 0.6f, -0.3f, 0.0f }; // 袋口坐标，按实际球台修正
        TBVec3 aim = TBPredictTarget(cue, target, pocket);
        TBSetAim(aim);
        TBAdjustForce(0.75f);
        TBAdjustSpin(0.0f);
        TBShoot();
        NSLog(@"[TB-Tweak] auto shoot -> aim(%.3f,%.3f)", aim.x, aim.y);
    }
}

%end

// 去广告：hook 常见 banner 展示（选择器来自逆向 selector 表）
%hook NSObject

- (void)showBannerAd:(id)arg { if (TBFeature(@"noAds")) return; %orig; }
- (void)showInterstitialAd:(id)arg { if (TBFeature(@"noAds")) return; %orig; }
- (void)showRewardedAd:(id)arg { if (TBFeature(@"noAds")) return; %orig; }

%end
