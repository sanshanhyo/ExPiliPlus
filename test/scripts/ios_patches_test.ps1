# iOS builds use the same app sources and dependency lock as all other builds.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
function Assert-Contains([string]$Path, [string]$Pattern) {
    if ((Get-Content (Join-Path $root $Path) -Raw) -notmatch $Pattern) {
        throw "Missing iOS contract in $Path ($Pattern)"
    }
}

Assert-Contains 'pubspec.yaml' 'gt3_flutter_plugin:\s+path: third_party/gt3_flutter_plugin'
Assert-Contains 'pubspec.lock' 'gt3_flutter_plugin:[\s\S]*?path: "?third_party/gt3_flutter_plugin"?'
Assert-Contains 'third_party/gt3_flutter_plugin/pubspec.yaml' 'platforms:\s+ios:\s+pluginClass: Gt3FlutterPlugin'
Assert-Contains 'lib/pages/login/geetest/geetest_webview_dialog.dart' 'if \(Platform.isIOS\) \{\s+return Gt3FlutterPlugin.verify\(\s+gt,\s+challenge,[\s\S]*?\);\s+\}\s+return showGlassDialog'
Assert-Contains 'lib/pages/common/slide/common_slide_page.dart' 'Platform.isIOS\s+\? const DeviceGestureSettings\(touchSlop: 5.0\)\s+: super.gestureSettings'
Assert-Contains 'lib/scripts/patch.ps1' '--enforce-lockfile'
if ((Get-Content "$root/lib/scripts/patch.ps1" -Raw) -match 'apply_ios_patches') {
    throw 'Do not mutate application sources for iOS builds.'
}
Write-Output 'PASS: iOS uses shared app sources, native captcha, gesture settings and the common dependency lock'
