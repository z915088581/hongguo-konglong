<div align="center">

<img src="assets/brand/logo.png" width="88" alt="YUMI短剧">

# YUMI短剧

Android / Windows 短剧客户端 · Flutter 界面 + Go 原生核心

![Platform](https://img.shields.io/badge/platform-Android%20%7C%20Windows-2F8C64?style=flat-square)
![Version](https://img.shields.io/badge/version-2.1.2-2F8C64?style=flat-square)
![License](https://img.shields.io/badge/license-GPL--3.0-2F8C64?style=flat-square)

<p align="center">
  <a href="https://github.com/z915088581/hongguo-konglong/releases/latest">
    <img src="https://img.shields.io/badge/下载最新版本-2F8C64?style=for-the-badge" alt="下载最新版本">
  </a>
</p>

</div>

## 播放检测

- **检测时间**：2026-12-21 18:43:55
- **检测状态**：✅播放正常

## 简介

- **界面**：浅薄荷底色、白色卡片、描边贴纸与大号粗体标题；品牌视觉沿用 YUMI 家族的黑胶唱片与柠檬绿衬线「Y」标；手机、平板、桌面与电视各有独立布局。
- **核心**：站源请求、解析、缓存、下载调度与本地播放代理都在 Go 里完成（`native/core`），通过 C ABI 暴露给 Dart；界面只依赖 `ChangeNotifier`，没有额外的状态管理框架。
- **站源**：内置红果站源，是运行时加载的 JS 模块（`native/core/bundled/hongguo`，以 `go:embed` 打进二进制）。模块支持从 GitHub 检查热更新，更新包带 Ed25519 签名与 SHA-256 校验，版本只升不降，任一环节失败都回落到内置副本；国内优先 `gh-proxy.com`、`ghfast.top`，再用官方 raw 与 jsDelivr 兜底。
- **克制的远程访问**：不内置模块商店，应用内检查更新与匿名使用统计处于关闭状态，启动不弹服务条款页。

本项目改编自 [Xanerix/guoapp](https://github.com/Xanerix/guoapp) 的源码，按 GPL-3.0 发布。

## 界面

<p align="center">
  <img src="assets/screenshots/phone-home.webp" width="230" alt="手机端发现页">
  <img src="assets/screenshots/phone-play.webp" width="230" alt="手机端播放页">
  <img src="assets/screenshots/phone-mine.webp" width="230" alt="手机端我的">
</p>

<p align="center"><sub>手机端：发现 / 播放 / 我的</sub></p>

<p align="center">
  <img src="assets/screenshots/pc-home.webp" width="880" alt="Windows 端首页">
</p>

<p align="center">
  <img src="assets/screenshots/pc-play.webp" width="880" alt="Windows 端播放页">
</p>

<p align="center"><sub>Windows 端：发现页 / 播放页（左侧视频、右侧选集）</sub></p>

## 平台支持

> **下载**：[最新 Release](https://github.com/sfytj/hongguo-konglong/releases/latest) · [全部版本](https://github.com/sfytj/hongguo-konglong/releases)

| 平台 | 要求 | 产物 |
| --- | --- | --- |
| Android | 7.0（API 24）及以上 | arm64-v8a、armeabi-v7a 分架构 APK；同一份 APK 带 Leanback 启动项，可直接装电视盒子 |
| Windows | Windows 10 / 11 x64 | 便携版 ZIP，解压后运行 `guoapp.exe`，需保留同目录的 `data` 与 DLL；另有安装版 exe |

Android 不确定架构就装 `arm64-v8a`，装不上再换 `armeabi-v7a`；Windows 便携版解压后即可使用，设置、记录与默认下载都保存在程序旁的 `userdata`，升级时把这个目录复制过去。

## 从源码构建

环境与完整参数见 [DEVELOPMENT.md](DEVELOPMENT.md)。最短路径：

~~~sh
# 1. 先编出对应平台的 Go 核心
python scripts/build_native.py --platform windows
python scripts/build_native.py --platform android --abi arm64-v8a

# 2. 拉依赖后出包
flutter pub get
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
flutter build windows --release
~~~

各平台一键脚本：`scripts/build_android.py`、`build_windows.py`、`build_macos.py`、`build_linux.py`、`build_ios.py`。

## 文档

| 文件 | 内容 |
| --- | --- |
| [DEVELOPMENT.md](DEVELOPMENT.md) | 环境、调试运行、出包、测试、架构与站源模块接口 |
| [CONTRIBUTING.md](CONTRIBUTING.md) | 提交 PR 的约定 |
| [CHANGELOG.md](CHANGELOG.md) | 每个版本的改动 |
| [CLAUDE.md](CLAUDE.md) | 给 AI 编码助手的仓库约定 |

## 声明

- 站源模块与第三方站点无隶属关系；所有内容版权归原站点与权利人所有，本客户端只做访问与展示。
- 站源是运行时加载的脚本，分发与使用责任由使用者自行承担，请遵守所在地法律法规。
- 仓库不含站点签名密钥、发布证书与任何用户数据。
