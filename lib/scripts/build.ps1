param(
    [string]$Platform = '',
    [string]$Tag = ''
)

try {
    $ErrorActionPreference = 'Stop'
    $commitHash = (git rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine source revision' }

    # Native builds, previews and release metadata use the same explicit pair.
    $versions = @(Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?)\+([1-9][0-9]*)\s*$')
    if ($versions.Count -ne 1) { throw 'semantic version not found in pubspec.yaml' }
    $releaseVersion = $versions[0].Matches[0].Groups[1].Value
    $versionCode = [int]$versions[0].Matches[0].Groups[2].Value
    if ($versionCode -gt 2100000000) { throw 'Invalid native build number' }

    $upstreamVersion = (Get-Content -Path 'UPSTREAM_VERSION' -Raw -Encoding UTF8).Trim()
    # Upstream uses both three- and four-part versions. Keep its full version
    # as provenance; ExPiliPlus/native versions remain independently validated.
    if ($upstreamVersion -notmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?$') {
        throw "invalid upstream version: $upstreamVersion"
    }

    $normalizedTag = $Tag.Trim()
    $isRelease = -not [string]::IsNullOrWhiteSpace($normalizedTag)
    if ($isRelease -and $normalizedTag -ne "v$releaseVersion") {
        throw "release tag '$Tag' does not match pubspec version 'v$releaseVersion'"
    }

    $nativeVersion = ($releaseVersion -split '-', 2)[0]
    $displayVersion = if ($isRelease) {
        $releaseVersion
    }
    else {
        "$releaseVersion+build.$versionCode"
    }

    $buildTime = [int]([DateTimeOffset]::Now.ToUnixTimeSeconds())
    $data = @{
        'pili.name' = $displayVersion
        'pili.code' = $versionCode
        'pili.upstream' = $upstreamVersion
        'pili.release' = $isRelease
        'pili.hash' = $commitHash
        'pili.time' = $buildTime
    }

    $data | ConvertTo-Json -Compress | Out-File 'pili_release.json' -Encoding UTF8

    if (-not [string]::IsNullOrWhiteSpace($env:GITHUB_ENV)) {
        Add-Content -Path $env:GITHUB_ENV -Value "version=$displayVersion"
        Add-Content -Path $env:GITHUB_ENV -Value "native_version=$nativeVersion"
        Add-Content -Path $env:GITHUB_ENV -Value "version_code=$versionCode"
        $isPrerelease = $releaseVersion.Contains('-').ToString().ToLowerInvariant()
        Add-Content -Path $env:GITHUB_ENV -Value "is_prerelease=$isPrerelease"
    }
}
catch {
    Write-Error "Prebuild Error: $($_.Exception.Message)"
    exit 1
}
