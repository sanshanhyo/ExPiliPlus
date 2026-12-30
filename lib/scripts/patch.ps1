# Local shells keep the private SDK and Pub cache in this PowerShell process.
# Run from the repository root: & ./lib/scripts/patch.ps1 macOS
# Then use flutter test --no-pub or flutter build in the same shell.
param(
    [Parameter(Mandatory)]
    [ValidateSet('android', 'ios', 'linux', 'macos', 'windows')]
    [string]$platform,
    [switch]$HostedRunner,
    [switch]$PrepareSdkOnly,
    [switch]$Offline
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path "$PSScriptRoot/../..").Path
$platform = $platform.ToLowerInvariant()
. "$PSScriptRoot/patch_helpers.ps1"

. "$PSScriptRoot/patch_plan.ps1" $platform
$lock = Get-Content "$PSScriptRoot/sdk.lock.json" -Raw | ConvertFrom-Json
$profile = if ($platform -in @('android', 'ios')) { $platform } else { 'desktop' }

Push-Location $repository
try {
    $revision = (Get-Content "$PSScriptRoot/flutter_revision" -Raw).Trim()
    if ($revision -cne $lock.flutter.revision) { throw 'Flutter revision differs from sdk.lock.json' }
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
        $private = Join-Path $env:RUNNER_TEMP "yuri-$platform-$stamp"
    } else {
        $private = Join-Path $HOME ".cache/yuri/$platform-$($revision.Substring(0, 10))-$stamp"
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

    Install-YuriSource $sdk $patches $lock.flutter $profile packages/flutter
    if ($PrepareSdkOnly) {
        Write-Host "FLUTTER_ROOT=$sdk"
        Write-Host "PUB_CACHE=$env:PUB_CACHE"
        return
    }

    $getArgs = @('pub', 'get', '--enforce-lockfile')
    if ($Offline) { $getArgs += '--offline' }
    & (Join-Path $bin $(if ($IsWindows) { 'flutter.bat' } else { 'flutter' })) @getArgs
    if ($LASTEXITCODE -ne 0) { throw 'Flutter dependency resolution failed' }

    $config = (Get-Content '.dart_tool/package_config.json' -Raw | ConvertFrom-Json)
    foreach ($name in @('material_ui', 'cupertino_ui')) {
        $root = Get-HostedPackageRoot $config $name $env:PUB_CACHE
        if ((Split-Path $root -Leaf) -cne "$name-$($lock.$name.version)") { throw "Unexpected version of $name" }
        $plan = if ($name -eq 'material_ui') { $patches_material } else { $patches_cupertino }
        Install-YuriSource $root $plan $lock.$name $profile
    }
    Write-Host "Patched Flutter $sdk and isolated Pub cache $env:PUB_CACHE"
} finally {
    Pop-Location
}
