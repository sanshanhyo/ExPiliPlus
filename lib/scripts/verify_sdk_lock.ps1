# Rebuild all profiles from pinned, unmodified inputs. Run with -Write only
# after reviewing the SDK revision, hosted checksums and the patch changes.
param([switch]$Write, [string]$FlutterRoot = $env:FLUTTER_ROOT)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/patch_helpers.ps1"
if (!$FlutterRoot) {
    $FlutterRoot = Split-Path (Split-Path (Get-Command flutter -CommandType Application | Select-Object -First 1).Source)
}
$work = Join-Path ([IO.Path]::GetTempPath()) "yuri-sdk-$([guid]::NewGuid())"
$lockFile = Join-Path $PSScriptRoot 'sdk.lock.json'
$revision = (Get-Content "$PSScriptRoot/flutter_revision" -Raw).Trim()
$lock = [ordered]@{flutter = [ordered]@{revision = $revision}}
Push-Location "$PSScriptRoot/../.."
try {
    New-Item -ItemType Directory $work | Out-Null
    git -C $FlutterRoot archive -o "$work/flutter.tar" $revision packages/flutter/lib packages/flutter/test/widgets/selectable_region_test.dart
    if ($LASTEXITCODE -ne 0) { throw "Flutter commit $revision unavailable" }

    $pubLock = Get-Content 'pubspec.lock' -Raw
    foreach ($name in @('material_ui', 'cupertino_ui')) {
        $block = [regex]::Match($pubLock, "(?ms)^  ${name}:\r?\n(.*?)(?=^  \S|\z)").Groups[1].Value
        $version = [regex]::Match($block, '(?m)^    version: "([0-9.]+)"').Groups[1].Value
        $sha = [regex]::Match($block, '(?m)^      sha256: "?([0-9a-f]{64})').Groups[1].Value
        if (!$version -or !$sha) { throw "Cannot read $name from pubspec.lock" }
        $lock[$name] = [ordered]@{version = $version; archiveSha256 = $sha}
        $url = "https://pub.dev/api/archives/$name-$version.tar.gz"
        Invoke-WebRequest $url -OutFile "$work/$name.tar.gz" -MaximumRetryCount 2
        if ((Get-FileHash "$work/$name.tar.gz").Hash -ne $sha) { throw "$url checksum mismatch" }
    }

    foreach ($profile in @('desktop', 'android', 'ios')) {
        . "$PSScriptRoot/patch_plan.ps1" $profile
        $folder = Join-Path $work $profile
        New-Item -ItemType Directory $folder | Out-Null
        tar -xf "$work/flutter.tar" -C $folder
        if ($LASTEXITCODE -ne 0) { throw 'Cannot extract Flutter' }
        $lock.flutter.clean = Get-YuriSourceHash "$folder/packages/flutter"
        Install-PatchSet $folder $patches
        $lock.flutter[$profile] = Get-YuriSourceHash "$folder/packages/flutter"
        foreach ($name in @('material_ui', 'cupertino_ui')) {
            $package = Join-Path $folder $name
            New-Item -ItemType Directory $package | Out-Null
            tar -xzf "$work/$name.tar.gz" -C $package lib
            if ($LASTEXITCODE -ne 0) { throw "Cannot extract $name" }
            $lock[$name].clean = Get-YuriSourceHash $package
            $plan = if ($name -eq 'material_ui') { $patches_material } else { $patches_cupertino }
            if ($plan) { Install-PatchSet $package $plan }
            $lock[$name][$profile] = Get-YuriSourceHash $package
        }
    }
    $json = $lock | ConvertTo-Json -Depth 4
    if ($Write) {
        [IO.File]::WriteAllText($lockFile, $json.Replace("`r`n","`n") + "`n")
    } elseif ((Get-Content $lockFile -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 4) -cne $json) {
        throw 'SDK lock mismatch. Review the sources before running verify_sdk_lock.ps1 -Write.'
    }
    Write-Host 'Verified desktop, Android and iOS framework and UI patches'
} finally {
    Pop-Location
    if (Test-Path $work) { Remove-Item $work -Recurse -Force }
}
