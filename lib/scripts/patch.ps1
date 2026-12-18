# Local shells keep the private SDK and Pub cache in this PowerShell process.
# Run from the repository root: & ./lib/scripts/patch.ps1 macOS
# Then use flutter test --no-pub or flutter build in the same shell.
param(
    [Parameter(Mandatory)]
    [ValidateSet('android', 'ios', 'linux', 'macos', 'windows')]
    [string]$platform,
    [switch]$HostedRunner
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path "$PSScriptRoot/../..").Path
$platform = $platform.ToLowerInvariant()
. "$PSScriptRoot/patch_helpers.ps1"

# set `gestureSettings`
$BottomSheetAndroidPatch = "lib/scripts/bottom_sheet_android.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/1906
$BottomSheetIOSFlutterPatch = "lib/scripts/bottom_sheet_ios_flutter.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/1662
# handle bottom scroll event
$ScrollViewPatch = "lib/scripts/scroll_view.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/2106
# use `TouchGestureRecognizer` on all platforms
$TextSelectionPatch = "lib/scripts/text_selection.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/1947
$NavigatorPatch = "lib/scripts/navigator.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/2107
$ImageAnimPatch = "lib/scripts/image_anim.patch"

# remove `_scheduleRebuild`
$LayoutBuilderPatch = "lib/scripts/layout_builder.patch"

# https://github.com/bggRGjQaUbCoE/PiliPlus/issues/2308
$NavigationDrawerPatch = "lib/scripts/navigation_drawer.patch"

# apply text color to icon color
$PopupMenuPatch = "lib/scripts/popup_menu.patch"

# remove `Hero` effect
$FABPatch = "lib/scripts/fab.patch"

# https://github.com/flutter/flutter/issues/139890
# https://github.com/flutter/flutter/issues/174689
# separator support
# clamp handle offset
# widgetspan selection support
# clear selection when tapping outside
# free selection if there is only one text
# clamp dragging selection behavior on Android
# show selection menu if secondary tap position is in text region on desktop
$SelectableRegionPatch = "lib/scripts/selectable_region.patch"

# https://github.com/flutter/flutter/issues/132047
# https://github.com/flutter/flutter/issues/174689
$EditableTextPatch = "lib/scripts/editable_text.patch"

# set `selectAllOnFocus` to `false` by default
$TextFieldPatch = "lib/scripts/text_field.patch"

# notify `userScrollDirection` only if position is actually changing
$ScrollPositionPatch = "lib/scripts/scroll_position.patch"

# expose `_shouldIgnorePointer`
$ScrollablePatch = "lib/scripts/scrollable.patch"

# expose
$ScaffoldPatch = "lib/scripts/scaffold.patch"

# fix nested scrollable gesture
# custom `HorizontalDragGestureRecognizer` support
$ScrollableGesturePatch = "lib/scripts/scrollable_gesture.patch"

# expose
$DraggableScrollableSheetPatch = "lib/scripts/draggable_scrollable_sheet.patch"

# expose
$TextPatch = "lib/scripts/text.patch"

# expose
$TextPainterPatch = "lib/scripts/text_painter.patch"

$SliverPatch = "lib/scripts/sliver.patch"

$RefreshIndicatorPatch = "lib/scripts/refresh_indicator.patch"

$MediaQueryPatch = "lib/scripts/media_query.patch"

# TODO: remove
# https://github.com/flutter/flutter/issues/124078
# https://github.com/flutter/flutter/pull/183261
$NullSafetySelectableRegionPatch = "lib/scripts/null_safety_for_selectable_region.patch"

# TODO: remove
# https://github.com/flutter/flutter/issues/90223
$ModalBarrierPatch = "lib/scripts/modal_barrier.patch"

# TODO: remove
# https://github.com/flutter/flutter/issues/182466
$MouseCursorPatch = "lib/scripts/mouse_cursor.patch"

$DoubleTapGesturePatch = "lib/scripts/double_tap_gesture.patch"

$patches = @($ModalBarrierPatch, $TextSelectionPatch, $MouseCursorPatch,
            $ImageAnimPatch, $LayoutBuilderPatch, $NavigationDrawerPatch,
            $PopupMenuPatch, $FABPatch, $NullSafetySelectableRegionPatch,
            $SelectableRegionPatch, $EditableTextPatch, $TextFieldPatch,
            $ScrollPositionPatch, $ScrollablePatch, $ScrollableGesturePatch,
            $DraggableScrollableSheetPatch, $ScaffoldPatch, $TextPatch,
            $TextPainterPatch, $SliverPatch, $RefreshIndicatorPatch,
            $DoubleTapGesturePatch, $MediaQueryPatch)

switch ($platform) {
    "android" {
        $patches += $BottomSheetAndroidPatch
        $patches += $ScrollViewPatch
        $patches += $NavigatorPatch
    }
    "ios" {
        $patches += $ScrollViewPatch
        $patches += $BottomSheetIOSFlutterPatch
        $patches += $NavigatorPatch
    }
}

$BottomSheetAndroidPatchMaterial = "lib/scripts/material/bottom_sheet_android.patch"

$BottomSheetIOSFlutterMaterialPatchMaterial = "lib/scripts/material/bottom_sheet_ios_flutter_material.patch"

$ModalBarrierPatchMaterial = "lib/scripts/material/modal_barrier_material.patch"

$NavigationDrawerPatchMaterial = "lib/scripts/material/navigation_drawer.patch"

$PopupMenuPatchMaterial = "lib/scripts/material/popup_menu.patch"

$FABPatchMaterial = "lib/scripts/material/fab.patch"

$TextFieldPatchMaterial = "lib/scripts/material/text_field.patch"

$ScaffoldPatchMaterial = "lib/scripts/material/scaffold.patch"

$RefreshIndicatorPatchMaterial = "lib/scripts/material/refresh_indicator.patch"

$TabsPatchMaterial = "lib/scripts/material/tabs.patch"

$patches_material = @($ModalBarrierPatchMaterial, $NavigationDrawerPatchMaterial, $PopupMenuPatchMaterial,
                    $FABPatchMaterial, $TextFieldPatchMaterial, $ScaffoldPatchMaterial, $RefreshIndicatorPatchMaterial,
                    $TabsPatchMaterial)

$patches_cupertino = @()
switch ($platform) {
    'android' { $patches_material += $BottomSheetAndroidPatchMaterial }
    'ios' {
        $patches_material += $BottomSheetIOSFlutterMaterialPatchMaterial
        $patches_cupertino += 'lib/scripts/cupertino/bottom_sheet_ios_flutter.patch'
    }
}

Push-Location $repository
try {
    $revision = (Get-Content "$PSScriptRoot/flutter_revision" -Raw).Trim()
    $sdk = if ($env:FLUTTER_ROOT) { $env:FLUTTER_ROOT } else {
        Split-Path (Split-Path (Get-Command flutter -CommandType Application | Select-Object -First 1).Source)
    }
    $actual = (git -C "$sdk" rev-parse HEAD)
    if ($LASTEXITCODE -ne 0 -or $actual -cne $revision) {
        throw "Expected Flutter SDK revision $revision, got $actual in $sdk"
    }

    # Jobs use freshly installed Flutter on disposable GitHub-hosted runners.
    # Local SDKs are read-only sources, even if already patched for another target.
    $stamp = Get-PatchFingerprint ($patches + $patches_material + $patches_cupertino)
    if ($HostedRunner) {
        if ($env:GITHUB_ACTIONS -ne 'true' -or !$env:RUNNER_TEMP) {
            throw 'HostedRunner is only supported in ephemeral GitHub Actions jobs'
        }
        $private = Join-Path $env:RUNNER_TEMP "expili-$platform-$stamp"
    } else {
        $private = Join-Path $HOME ".cache/expiliplus/$platform-$($revision.Substring(0, 10))-$stamp"
        $sdk = New-IsolatedFlutterSdk $sdk $private $revision
    }

    $env:FLUTTER_ROOT = $sdk
    $env:PUB_CACHE = Join-Path $private 'pub'
    $bin = Join-Path $sdk 'bin'
    $env:PATH = "$bin$([IO.Path]::PathSeparator)$env:PATH"
    if ($HostedRunner) {
        "PUB_CACHE=$env:PUB_CACHE" >> $env:GITHUB_ENV
        "$(Join-Path $env:PUB_CACHE 'bin')" >> $env:GITHUB_PATH
    }

    if ($platform -eq 'ios') {
        & "$PSScriptRoot/apply_ios_patches.ps1"
    }

    Install-PatchSet $sdk $patches
    # The iOS-only application patch adds a native captcha package.
    $getArgs = @('pub', 'get')
    if ($platform -ne 'ios') { $getArgs += '--enforce-lockfile' }
    & (Join-Path $bin $(if ($IsWindows) { 'flutter.bat' } else { 'flutter' })) @getArgs
    if ($LASTEXITCODE -ne 0) { throw 'Flutter dependency resolution failed' }

    $config = (Get-Content '.dart_tool/package_config.json' -Raw | ConvertFrom-Json)
    Install-PatchSet (Get-HostedPackageRoot $config 'material_ui' $env:PUB_CACHE) $patches_material
    if ($patches_cupertino.Count) {
        Install-PatchSet (Get-HostedPackageRoot $config 'cupertino_ui' $env:PUB_CACHE) $patches_cupertino
    }
    Write-Host "Patched Flutter $sdk and isolated Pub cache $env:PUB_CACHE"
} finally {
    Pop-Location
}
