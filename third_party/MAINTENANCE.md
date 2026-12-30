# Yuri 依赖维护

## 首次构建

在仓库根目录打开 PowerShell 7。准备 Git、tar、Flutter 3.47.9 的 Git 工作树，以及目标平台的原生工具链。macOS 需要 Xcode 和 CocoaPods。Flutter 的 HEAD 必须与 `lib/scripts/flutter_revision` 一致。首次运行需要联网获取 SDK 工具、pub.dev 包及平台制品。

以下命令在同一个 PowerShell 会话执行。切换平台时重新打开会话，把 `macos` 换成 `windows`、`linux`、`android` 或 `ios`。

```powershell
./lib/scripts/patch.ps1 macos
flutter test --no-pub test/architecture/package_sources_test.dart test/third_party test/services/audio_session_test.dart test/plugin/pl_player
flutter build macos --debug --no-pub
flutter run -d macos --no-pub
```

脚本在用户目录的 `.cache/yuri` 中创建隔离 SDK 和 Pub 缓存，设置当前会话的 `PATH`、`FLUTTER_ROOT`、`PUB_CACHE`。IDE 可使用脚本打印的隔离 SDK 路径和缓存路径。日常执行 `./lib/scripts/patch.ps1 macos -Offline` 可复用已下载的 Dart 包。这个开关不涵盖 CocoaPods、Gradle、原生二进制等平台下载。

## 更新与验证

- 直接修改 `third_party/<包名>` 中维护的源码。非播放器插件的导入来源记在 `plugin_sources.json`，媒体包使用各自的 `SOURCE_COMMIT` 或 Android 制品元数据。它们用于追溯，构建不会按这些 Git 地址拉取插件。引入新快照时复核本地改动、许可证、原生平台目录和相对链接，再更新来源记录。
- 官方包更新时，在已初始化的隔离会话中修改 `pubspec.yaml`，执行 `flutter pub get`，检查 `pubspec.lock` 差异。常规构建只接受锁定的 SDK、pub.dev 和仓内路径包。运行上面的来源测试，再按改动运行音频、WebDAV、播放及登录测试。原生插件还要在目标系统验证。
- Flutter 或 UI 包升级时同步更新 `lib/scripts/flutter_revision`、根清单和锁文件。在目标 Flutter Git 工作树上检查 `lib/scripts/patch_plan.ps1` 中的补丁顺序，审核补丁后用 `./lib/scripts/verify_sdk_lock.ps1 -Write` 生成 `sdk.lock.json`，再不带参数复核桌面、Android 和 iOS 三套结果。该脚本会下载并核验两个 UI 包的官方归档。若启动脚本检测到陌生源码，先检查补丁与隔离缓存，切勿直接把异常缓存作为新基线。
- Android 的 GIF 录制使用 `android-gif-libmpv` 目录内的制品和重建配方。改动事件循环或媒体库时同步检查 `lib/scripts/android_media_kit_native.py`、制品元数据、各 ABI 的完整性及播放和 GIF 导出功能。
