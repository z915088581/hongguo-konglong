# 开发指南

## 环境

Flutter `3.47+`、Dart `3.12+`、Go `1.24.1+`、Python `3.10+`（脚本用 `python` 或 `python3` 均可）。

- Android：JDK 17、SDK 36、NDK `28.2.13676358`
- Windows：Visual Studio C++ 桌面组件、MinGW-w64 x64（`x86_64-w64-mingw32-gcc` 需在 `PATH` 中）、Inno Setup 6.5+（`winget install JRSoftware.InnoSetup`，仅打安装包时需要）
- macOS：完整 Xcode、CocoaPods，打 dmg 另需 `pip install dmgbuild Pillow`
- iOS：macOS + 完整 Xcode + CocoaPods
- Linux：Ubuntu 22.04（或兼容 glibc 2.35）、`clang`、`cmake`、`ninja-build`、`pkg-config`、`libgtk-3-dev`、`libepoxy-dev`、`libjson-glib-dev`、`patchelf`、`appimagetool`；自行编译 `libmpv` 时另需 `pip install -r native/linux_mpv/requirements.txt`

构建脚本对子进程默认设置 `GOPROXY=https://goproxy.cn,direct`、`GOSUMDB=off`，同名环境变量可覆盖。

## 调试运行

本仓库自带内置红果模块（`native/core/bundled/hongguo`）。站源是运行时加载的 JS 模块，调试其他模块时把模块文件夹放进数据目录的 `modules/` 下（见[站源模块](#站源模块)）；仓库里的 `native/module_example/jsexample` 只返回假数据、不访问网络、不能播放，用来调试界面。

Flutter 运行前必须先编译对应平台 / 架构的 Go 核心：

~~~sh
python scripts/build_native.py --platform android --abi arm64-v8a
flutter pub get --enforce-lockfile
flutter run
~~~

## 出包

~~~sh
python scripts/build_native.py --platform windows                # 先出 Go 核心
python scripts/build_windows.py                                  # 便携 zip + Inno Setup 安装包
python scripts/build_android.py --abi arm64-v8a --abi armeabi-v7a
~~~

产物在 `dist/android`、`dist/windows`，以 `guoapp-` 开头。

- Android 用 `--split-per-abi` 出分架构 APK；默认只编 `arm64-v8a` 与 `armeabi-v7a`，`x86_64`（模拟器）需要额外的引擎产物，真机与电视盒子都用不到。
- Windows 构建必须放在**纯 ASCII 路径**下（例如 `D:\guoapp-build`）。工程路径带中文时 MSBuild 会把 `.dart_tool` 路径读成乱码，报 `Unable to read file ... app.dill`；用目录连接点（junction）指向中文目录也不行，Flutter 会还原成真实路径。
- Windows 构建会从 GitHub Releases 取 `mpv-dev-x86_64-*.7z` 与 `ANGLE-v1.0.1.7z` 并校验 SHA-256，已下载的压缩包留在 `build/windows/x64/`，可复用；`FFMPEGKIT_LOCAL_DIR` 指向本机 FFmpegKit 预编译目录可省去下载。
- 出 Windows 便携包前清掉 `build\windows\x64\runner\Release\userdata`：那是本机运行留下的设置、下载与缓存，打包脚本会把它一起压进 zip。
- 本机 Android 签名读 `android/key.properties`（不入库），没有时用 debug 签名。

其他脚本：`generate_brand_assets.py` 从 `scripts/brand_icon.svg` 生成各平台图标；`clear_app_data.py`、`clear_catalog_cache.py` 清理 Windows 上的应用数据与剧库缓存；`publish_source.py` 生成并签发站源模块更新包（见[站源模块](#站源模块)）。

## 检查与测试

~~~sh
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos lib test
flutter test --dart-define=DISABLE_REMOTE_IMAGES=true
cd native
go test -race ./...
~~~

- Flutter 测试建议带 `DISABLE_REMOTE_IMAGES=true`，避免加载站源图片。
- 测试覆盖数据兼容、权限与逻辑层，界面改动不写单元测试；公共假仓库在 `test/support/`。
- 不要加 `--no-test-assets`：资源类用例（如弹幕表情）会因为拿不到资源包而误报。
- 跑真机前先确认 `native/core/bundled/hongguo` 已由 `--bundle` 放入，否则内置站源缺失，界面能开但目录为空。

## 架构

Flutter 界面 + Go 原生核心。站源请求、解析、签名、缓存、下载调度与本地播放代理都在 Go 里完成，Dart 只负责界面、播放器和本地用户数据。

- **FFI**：`native/bridge` 以 `-buildmode=c-shared` 只导出 `DuanjuRequest(json) -> json` 与 `DuanjuFree`。`lib/core_bridge.dart` 的 `NativeRepository` 把每次调用编码成 `{"action": ...}`，在 `Isolate.run` 中调用；Go 侧在 `native/core/app_runtime.go` 的 `NativeRequest` 里按 action 分派，新增能力两端都要改。Android 与 Windows 动态加载（`libduanju_core.so` / `duanju_core.dll`）；iOS 与 macOS 改成 `-buildmode=c-archive` 静态库链进主程序，Dart 侧用 `DynamicLibrary.process()` 查符号，避免 dylib 的签名与校验问题。
- **Go 核心**：`native/core` 是运行时。站源模块由 `module_loader.go` 读清单并注册，`module_script.go` 用 [goja](https://github.com/dop251/goja) 执行并适配成内部 `Provider` 接口。`app_*.go` 是业务（目录缓存、下载、弹幕、存储、设置），`network_*.go` 是 HTTP 客户端、DNS/DoH、CDN、限流与重定向校验，`app_stream.go` 在本机起播放代理，重写 HLS playlist、透传 Range 并处理带密钥的媒体。
- **Flutter**：界面在 `lib/ui/`（按页面分子目录，入口 `lib/main.dart` → `lib/ui/app.dart`），逻辑层平铺在 `lib/`，状态管理只用 `ChangeNotifier`。主题与品牌组件在 `lib/ui/theme/`（`app_theme.dart`、`yumi.dart`）。
- **播放与下载**：播放器用 [media_kit](https://github.com/media-kit/media-kit) / libmpv；Android 另有一条 ExoPlayer 通路（`android/app/src/main/kotlin`，硬解优先用原生 `SurfaceView` 直出）。每集下载完由 [FFmpegKit min-gpl](https://github.com/sk3llo/ffmpeg_kit_flutter) 转成单个 mp4，只换封装、不重新编码。
- **本地数据**：存储格式须兼容旧版。本地快照遇到未知键会整体报错，新增设置若要兼容旧版须存为快照外的独立键。

## 目录结构

| 目录 | 内容 |
| --- | --- |
| `lib/ui` | 界面：主题、导航壳、各页面、播放器、公共组件 |
| `lib` | 逻辑层：FFI、站源目录、播放、下载、本地存储与用户 |
| `native/core`、`native/bridge` | Go 运行时（缓存、下载、播放代理）及 C ABI |
| `native/module_example` | 示例站源模块（假数据，不访问网络） |
| `native/linux_mpv` | Linux 自包含 libmpv 的构建与校验脚本 |
| `android`、`windows`、`ios`、`macos`、`linux` | 平台工程与资源 |
| `packages/media_kit_libs_windows_video` | 本地覆盖的 Windows 媒体依赖插件 |
| `scripts` | 构建、图标生成、站源发布与数据清理脚本 |
| `test` | 逻辑层测试 |

## 站源模块

站源是运行时加载的 JS 模块，支持模块接口第 `1` 版与第 `2` 版（清单 `api` 填 `1` 或 `2`，使用 `dynamicHosts` 等第 2 版能力须填 `2`）。

- 位置：数据目录下的 `modules/<模块标识>/`，应用启动时加载。Windows 数据目录是 `%APPDATA%\<包名>`，便携版是程序旁的 `userdata`。
- 文件：`manifest.json` 与 `main.js`，写法参照 `native/module_example/jsexample`。
- 内置模块：仓库自带红果模块 `native/core/bundled/hongguo`（`main.js` + `manifest.json`），Go 以 `go:embed` 打进核心。`build_native.py` / `build_ios.py` 可再用 `--bundle <模块目录>` 或环境变量 `BUNDLED_MODULES`（逗号分隔）补入其他模块：脚本会清空该目录下不带 `.keep` 的子目录再复制。启动时内置模块写入数据目录的 `modules/`，用户手动卸载过的不再自动装回（记在 `modules/.bundled-removed.json`）。
- 站源热更新：`native/core/source_update_config.go` 里固定了公钥与镜像顺序（`gh-proxy.com` → `ghfast.top` → GitHub raw → jsDelivr，可用环境变量 `GUOAPP_SOURCE_UPDATE_SERVERS` 覆盖服务器、不可覆盖公钥）。客户端请求 `v1/modules/<id>/latest.json`，远端版本更高时下载 zip 并校验 SHA-256、Ed25519 签名与包内 `api` 槽位，通过后原子热替换并保留模块状态；版本只升不降，任一环节失败回落到内置副本。`scripts/publish_source.py` 负责打包含签名的更新包，`.github/workflows/publish-source.yml` 在源码仓库推送后自动发版，不要手改 `v1/latest.json`。
- 清单：`id`（小写字母、数字、`_`、`-`，最长 32 字符，须与文件夹同名）、`name`、`version`、`description`、`runtime`（只支持 `js`）、`api`、`adult`（必填）、`hosts`（允许请求的静态域名，`*.example.com` 匹配子域名）、`dynamicHosts`（可选，需 `api: 2`：`mode` 为 `discovered` 或 `script`、`sources`、`max`、`httpsOnly`、`includeSubdomains`）、`capabilities`、`rankings`、`mediaAuthPaths`。其余可选字段：`allowEmptyCatalog`、`group`、`groupName`、`entryName`、`skipVipPrompt`、`aliases`、`hostSuffixes`、`baseUrl`、`noHostRotation`、`keepDetailEpisodes`、`continuousFeed`、`browserFingerprint`。
- 入口：`main.js` 为 CommonJS，`module.exports` 导出 `categories(force)`、`catalogPage(page, category)`、`detail(sourceId)`、`resolveMedia(task)`，以及可选的 `validCategory(category)`。函数必须同步返回；需要登录时抛出带 `loginRequired = true` 的 `Error`。`categories` 可返回 `{ items, incomplete: true }`，`catalogPage` / `search` 返回 `{ items, hasMore, warning }`。
- 分集：`detail` 返回的分集可带 `mediaType: "audio"`；多数分集标题不是「第 N 集」这类序号时，选集改为单列显示标题。
- 能力：声明后才会调用对应函数。

  | 能力 | 导出函数 |
  | --- | --- |
  | `search` | `search(page, query)` |
  | `account` | `account(command, payload)`：空 `command` 返回登录态与表单字段；`login`、`logout`、`captcha`（滑块） |
  | `suggestions` | `suggestions(query)` |
  | `recommendations` | `validRecommendation(genre, cursor)`、`recommendations(genre, cursor, seen)` |
  | `danmaku` | `danmakuIds(task)`、`danmaku(series, video, startMs, durationMs)` |
  | `devices` | `devices(register)` |
  | `rankings` | `rankingPage(boardId, page)` |
  | `seasons` | `seasons(sourceId)` |
  | `cover` | `coverAddress(drama, sourceId)` |
  | `metadata` | `needsExtraMetadata(drama)`、`extraMetadata(drama, sourceId)` |
  | `catalogState` | `catalogState()`、`restoreCatalogState(state)` |
  | `mediaAuth` | `mediaAuthorization(address, referer)`、`rejectMediaAuthorization(address, value)` |

- 宿主：全局对象 `host` 提供
  - 标识：`source`、`dramaId(sourceId)`、`chapterId(sourceId, key)`
  - 网络：`fetch`、`fetchText`、`fetchPlaylist`、`resolveRedirects`、`reserve`、`retries()`、`maxPages()`、`sleep(ms)`、`preferredSite()`。所有请求与每一跳重定向都须命中白名单（静态或已激活的动态域名），跨站重定向自动剥离敏感头；动态域名直连强制校验解析到公网 IP。
  - 动态域名（`api >= 2`）：`setDynamicHosts`、`dynamicHosts`、`discoveredHosts`
  - 媒体：`prepareWebMedia`、`finishMedia`；`cencKey` / `hlsKey` 用 Base64
  - 目录：`catalogContext()`、`isKnown(id)`、`reportProgress(items)`
  - 数据：`loadState`、`saveState`、`cacheGet`、`cacheSet`、`exclusive(fn)`、`log`
  - 解析：`parseUrl`、`resolveUrl`、`parseHtml`、`preserveIntegers`
  - 字节与加密：`utf8Encode` / `utf8Decode`、`hex*`、`base64*`、`md5`、`sha256`、`sha512`、`randomBytes`、`aesCbcEncrypt` / `aesCbcDecrypt`、`aesGcmSeal` / `aesGcmOpen`、`ecdhP256KeyPair` / `ecdhP256`、`hkdfSha256`、`gzip` / `gunzip`
- 并发：同一模块会有多个互不共享变量的实例同时执行，跨调用数据放状态或缓存；读改写用 `host.exclusive` 包起来，它不可重入。
- 调试：在 `native` 下执行 `go run ./cmd/moduletool <模块目录> <请求 JSON>`，例如 `{"action":"catalog","source":"jsexample","page":1}`。
- 运行环境不是浏览器也不是 Node：没有 `fetch`、`URL`、`Buffer`、`atob`、`TextEncoder` 这些全局对象。剧与分集的 ID 会写进用户的追剧、记录和下载，发布后不能改格式。

## 本分支与上游的差异

本仓库是 [Xanerix/guoapp](https://github.com/Xanerix/guoapp) 的分支，出包与文档都按本分支的实际行为书写：

- 应用名「YUMI短剧」，界面采用浅薄荷主题（`lib/ui/theme/yumi.dart`），品牌视觉为 YUMI 家族黑胶唱片 + 柠檬绿衬线「Y」标。
- 只保留内置红果站源：移除模块商店与站源管理入口，模块不再回落到远程地址；内置模块改为 GitHub 直连热更新（Ed25519 + SHA-256）。
- 启动不展示服务条款页；应用内检查更新与匿名使用统计默认关闭。
- 降低耗电：进度落盘 20 秒一次且后台非播放时跳过，播放健康检查按需启停，下载列表按有无任务在 2 秒与 20 秒之间轮询，取色监听与追剧检查进入后台暂停。

## 发布

本仓库不含 CI 工作流，出包在本地执行（见上文）。手动发版步骤：

1. 同时提升 `pubspec.yaml` 的版本号与构建号。
2. 在 `CHANGELOG.md` 新增同名一节（标题如 `## 2.0.8+120`），未验证的改动标为开发快照。
3. 按上文出包，把 `dist/` 下的产物上传到 GitHub Release。

Android 正式签名只从环境变量读取：`ANDROID_KEYSTORE_PATH`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`（等价于 `android/key.properties`，两者都不入库）。包名取环境变量 `PACKAGE_NAME`，没设时用 `com.guoapp.app`。
