# TencentBilliards Tweak

iOS tweak for `com.tencent.pocket` (Tencent Billiards 3.61.0, Unity IL2CPP).

基于 TencentBilliards.dylib 逆向成果构建的插件：dlsym 解析 il2cpp API → Unity 反射改瞄准/力度/出杆，
跳过原样本 KAlert V5 卡密服务器，功能开关本地生效，不联网。

## 推送方式（选一个）

### 方式 A：REST API 一键推送（无需 git / gh CLI，网页不通也能用）

1. 生成 classic token：https://github.com/settings/tokens → 勾 `repo` + `workflow`
2. 设置环境变量并运行：
   ```bash
   # Windows
   set GH_TOKEN=你的token
   python push_via_api.py my-tweak-repo
   # macOS/Linux: export GH_TOKEN=你的token && python3 push_via_api.py my-tweak-repo
   ```
脚本自动：创建仓库 → 推送全部文件 → 触发 Actions 打包。

### 方式 B：本地 git / gh CLI

```bash
git init && git add . && git commit -m "add tweak + CI"
git branch -M main
git remote add origin https://github.com/<你>/<仓库>.git
git push -u origin main
```
或 `bash push-to-github.sh <用户名> <仓库名>`（需 gh 已登录）。

## 自动打包

 Push 到 main 或手动触发 Actions，macOS runner 用 Theos 编译产出 `.deb`：

1. 打开 Actions → `Build TencentBilliards Tweak (.deb)` → Run workflow
2. 跑完在 Artifacts 下载 `tencentbilliards-tweak-deb`（`.deb` + SHA256SUMS.txt）
3. 打到 tag 时 `.deb` 自动附到 Release

## 手动编译 / 安装

详见 [ios-tweak/README.md](ios-tweak/README.md)：越狱走 Theos `make package && make install`，
非越狱走 insert_dylib + ldid 重签。

## 目录

- `ios-tweak/` — Logos tweak 源码 + Theos 构建配置
- `.github/workflows/build-tweak.yml` — GitHub Actions 打包配置
- `push_via_api.py` — REST API 一键推送脚本（方式 A，推荐）
- `push-to-github.sh` — git/gh CLI 推送脚本（方式 B）

> 本项目面向本地授权逆向练习 / 安全研究场景。
