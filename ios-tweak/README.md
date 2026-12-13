# TencentBilliards Tweak — 可直接使用的 iOS 插件工程

基于 `TencentBilliards.dylib` 逆向成果构建。目标 App：`com.tencent.pocket`（腾讯桌球 3.61.0，Unity IL2CPP / Metadata v29）。
插件在源码层绕过 KAlert V5 卡密/服务器鉴权，功能开关本地生效，不联网。

## 逆向已确认、插件直接复用的接口

- IL2CPP API（dlsym）：`il2cpp_class_from_name` / `il2cpp_class_get_method_from_name` / `il2cpp_runtime_invoke` / `il2cpp_object_new`
- Unity 方法：`getBallPos` / `getBallSpeed` / `SetAim` / `AdjustForce` / `AdjustSpin` / `shoot` / `WorldToScreenPoint`
- 功能键：`aimPreview` / `landingPoints` / `fullPaths` / `reboundTracks` / `autoPocket` / `pocketLock` / `noAds` / `autoMode`
- RSA-2048 公钥 @0x2881cc（离线验签模块 `KAlertLicense.m`）

## 文件

| 文件 | 作用 |
|---|---|
| `TencentBilliards.xm` | Logos 主源码：IL2CPP 桥 + 反射改瞄准/力度/出杆 + 去广告 hook |
| `KAlertLicense.h/.m` | 可选离线验签/授权判定（Security.framework） |
| `Makefile` / `control` / `.plist` | Theos 构建与 deb 元数据、注入目标 Bundle ID |

## 路线 A：越狱设备（推荐，最贴近原样本）

```bash
# 1) 安装 Theos
bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"
export THEOS=~/theos
# 2) 放 iOS 15+ SDK 到 $THEOS/sdks/（与原样本 min iOS 15.0 对齐）
# 3) 编译打包
cd ios-tweak
make clean && make package
# 4) 安装到越狱设备（同 Wi-Fi；root 默认密码 alpine）
make install THEOS_DEVICE_IP=<设备IP> THEOS_DEVICE_USER=root
# 5) 验证
ssh root@<设备IP> 'dpkg -l | grep tencentbilliards'
```

安装后由 Substitute/Substrate 按 `TencentBilliards.plist` 自动注入 `com.tencent.pocket`，重启 App 即生效。
日志：`NSLog` 前缀 `[TB-Tweak]`，可用 `ssh root@<ip> 'tail -f /var/log/syslog | grep TB-Tweak'` 观察。

## 路线 B：非越狱重签注入（AltStore / Sideloadly）

无越狱环境时，把编译出的 dylib 注入 IPA 并重签：

```bash
# 1) 取得脱壳 IPA（目标 App 的 decrypt 版）和开发者证书
# 2) Theos 编译出 tweak dylib（或用原样本 TencentBilliards.dylib）
make package   # 产物在 packages/ 内 .deb，解包取 Library/MobileSubstrate/DynamicLibraries/*.dylib

# 3) 注入 dylib 到 IPA
insert_dylib --weak --strip-codesig --inplace \
  'Library/MobileSubstrate/DynamicLibraries/TencentBilliards.dylib' Payload/pocket.app/pocket

# 4) 伪造签名（需 ldid）
ldid -S Payload/pocket.app/pocket
ldid -S Payload/pocket.app/Frameworks/TencentBilliards.dylib

# 5) 重新打包安装
zip -qry tweaked.ipa Payload
# 用 AltStore / Sideloadly /爱思助手 签名安装到设备
```

要点：
- `--weak` 保证注入失败不崩溃；`ldid -S` 用空 entitlements 即可（越狱机）。
- 非越狱机需真实开发者证书签名（AltStore 用个人 Apple ID 7 天签）。
- Bundle ID 必须与 `.plist` 的 `com.tencent.pocket` 一致，否则注入目标不匹配。

## 功能开关调整

编辑 `TencentBilliards.xm` 的 `TBFeatures()`：`autoMode` 默认关（完全自动出杆），其余默认开。改后 `make package` 重装。

## 授权保真（可选）

默认跳过卡密。若要保留本地验签判定，链接 `KAlertLicense.m`，调用：

```objc
BOOL ok = [KAlertLicense verifyConfig:config signatureBase64:sig];
NSDictionary *policy = [KAlertLicense evaluateConfig:config minVersion:5 deviceID:udid];
```

公钥与字段来源：`../deliverables/KAlertAuthVerifier.py`。
