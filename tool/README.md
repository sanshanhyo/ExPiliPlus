run `dart run tool/jnigen.dart`

## 播放与刷新自测

在仓库根目录使用 `pubspec.yaml` 固定的 Flutter 版本，先完成依赖安装、
`lib/scripts/patch.ps1 android` 补丁和本地化生成，再运行以下回归测试。

```bash
flutter gen-l10n
flutter test --no-pub \
  test/grpc/reply_author_filter_test.dart \
  test/grpc/reply_refresh_regression_test.dart \
  test/pages/common/reply_continuation_test.dart \
  test/plugin/pl_player/utils/source_load_queue_test.dart \
  test/pages/video/request_generation_test.dart \
  test/pages/rcmd/refresh_author_filter_regression_test.dart
```

这些测试覆盖作者过滤、全被过滤后的评论分页、播放器数据源切换、重载和
播放完成后的重新加载，以及首页刷新。自动 CI 的完整 `flutter test` 也会运行它们。

已打包 Android APK 的离线播放自测需要可 `adb root` 的专用模拟器、Android
SDK 的 `adb` 和 build-tools 36.0.0、带 Pillow 的 Python 3，
以及当前仓库的 Dart 依赖配置。选择与模拟器 ABI 匹配的 APK，在模拟器中执行。
脚本会安装 APK、写入测试设置和本地视频，使用可丢弃的测试模拟器。
离线视频来自 `.github/fixtures/android-playback/blue.mp4` 和 `red.mp4`，
均为 300 秒的 H.264 640×360、24 fps 视频。脚本校验文件 SHA-256 后复制到模拟器。

```bash
python3 .github/scripts/android_playback_acceptance.py \
  --apk build/app/outputs/flutter-apk/app-x86_64-release.apk \
  --serial emulator-5554 \
  --aapt "$ANDROID_HOME/build-tools/36.0.0/aapt" \
  --commit "$(git rev-parse HEAD)"
```

脚本执行四轮本地视频播放、切换分 P、退出和重新打开播放器，每次退出后观察
10 秒的进程存活，并检查重新进入后的画面进展。报告和截图保存在
`build/playback-acceptance/`，
`acceptance.json` 记录被测 APK 的 SHA-256 和提交。可在归档前重新核验同一个 APK。

```bash
python3 .github/scripts/android_playback_acceptance.py \
  --apk build/app/outputs/flutter-apk/app-x86_64-release.apk \
  --commit "$(git rev-parse HEAD)" \
  --verify-report build/playback-acceptance/acceptance.json
```

GitHub Actions 通过 `.github/actions/android-playback-self-test` 复用此检查。
普通 CI 检查 x86_64 release APK，Android 发布检查实际上传的 ARM64 APK，
GIF/native 构建检查包含新原生库的 debug APK。发布和 native 流程还会运行上面的
刷新与播放器回归测试，并保留播放自测证据。

## 从 GitHub Actions 安装 macOS 构建

在 macOS 的仓库根目录执行：

```bash
./tool/install_actions_macos.sh
```

脚本会触发 `build.yml` 的 macOS-only 构建，等待成功后下载并校验
`ExPiliplus_macOS_release` DMG，保存到
`~/Downloads/ExPiliPlus-Actions`，安装到 `~/Applications/ExPiliplus.app`，
并启动应用。它不会绕过 macOS Gatekeeper，也不会删除旧版本；替换旧版本时
会先在安装目录留下带 Actions run ID 的备份。

前置条件是已安装 GitHub CLI，并完成 `gh auth login`。常用选项：

```bash
# 安装到系统 Applications 目录（可能需要本机权限）
./tool/install_actions_macos.sh --install-dir /Applications

# 使用已经完成的 Actions 运行，不重新触发构建
./tool/install_actions_macos.sh --run-id 34948101777 --no-launch
```
