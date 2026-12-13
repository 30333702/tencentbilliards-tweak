# GitHub Actions 打包说明

工程已配置 `.github/workflows/build-tweak.yml`，push 到 `main/master` 或手动触发即可在 GitHub 上编译出 `.deb`。

## 使用步骤

1. 把整个仓库（`ios-tweak/` + `.github/`）推到你的 GitHub 仓库：
   ```bash
   git init
   git add ios-tweak .github
   git commit -m "add iOS tweak + CI build"
   git branch -M main
   git remote add origin https://github.com/<你>/<仓库>.git
   git push -u origin main
   ```
2. 打开仓库 **Actions** 页，找到 `Build TencentBilliards Tweak (.deb)`，点 **Run workflow**（或 push 自动触发）。
3. 构建完成后，在该次运行的 **Artifacts** 下载 `tencentbilliards-tweak-deb`（含 `.deb` + `SHA256SUMS.txt`）。
4. 若要发 Release：打 tag 推送（`git tag v1.0 && git push origin v1.0`），`.deb` 会自动附到 Release。

## 构建环境做什么

- `macos-14` runner（Apple Silicon，arm64，与目标架构一致）
- 安装 Theos
- 用 Xcode 自带 iPhoneOS.sdk 挂到 `$THEOS/sdks/`
- `make package TARGET=iphone:clang:latest:14.0 FINALPACKAGE=1`
- 校验 `.deb`（`dpkg-deb -I`）并算 SHA256

## 本地编译失败排查（CI 同理）

- **`Unable to find SDK`**：确认 `$THEOS/sdks/` 下有 `iPhoneOS*.sdk`；CI 已自动软链 Xcode SDK。
- **`ld: library not found for -lsubstrate`**：`control` 的 `Depends` 写的是 `mobilesubstrate || libsubstitute`，设备上需装其一；CI 只打包不安装，不影响产物。
- **`%hook` 报 class 未找到**：Logos 动态 hook 不依赖编译时类存在，正常。
- **`NSJSONWritingSortedKeys` 需 iOS 11+**：目标 iOS 15，无问题。

## 产物安装

下载的 `.deb` 传到越狱设备：
```bash
scp com.yg.tencentbilliards.tweak_1.8.1_arm64.deb root@<设备IP>:/tmp/
ssh root@<设备IP> 'dpkg -i /tmp/com.yg.tencentbilliards.tweak_1.8.1_arm64.deb && killall pocket'
```
或直接在 Sileo/Filza 里安装。
