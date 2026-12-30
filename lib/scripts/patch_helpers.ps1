# Keep both the SDK and the Pub package patch sets reproducible across platforms.
function Get-PatchFingerprint([string[]]$Paths) {
    $ordered = foreach ($file in $Paths) {
        $source = (Get-Content -LiteralPath $file -Raw -Encoding utf8).Replace("`r`n", "`n")
        $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($source))
        "$($file.Replace('\', '/')) $([Convert]::ToHexString($hash))"
    }
    $digest = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($ordered -join "`n"))
    return [Convert]::ToHexString($digest).Substring(0, 16).ToLowerInvariant()
}

function New-IsolatedFlutterSdk([string]$SourceSdk, [string]$PrivateRoot, [string]$Revision) {
    $target = Join-Path $PrivateRoot 'flutter'
    if (!(Test-Path -LiteralPath $target)) {
        New-Item -ItemType Directory -Force $PrivateRoot | Out-Null
        git clone --quiet --no-hardlinks --no-checkout -- "$SourceSdk" "$target"
        if ($LASTEXITCODE -ne 0) { throw "Cannot copy Flutter from $SourceSdk" }
        git -C "$target" -c core.autocrlf=false checkout --quiet --detach $Revision
        if ($LASTEXITCODE -ne 0) { throw "Cannot check out pinned Flutter $Revision" }
    }
    $head = git -C "$target" rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $head -cne $Revision) { throw "Unexpected SDK in $target" }
    return $target
}

function Get-HostedPackageRoot($Config, [string]$Name, [string]$PubCache) {
    # Resolve the package actually selected by pub, never the last directory found.
    $package = @($Config.packages | Where-Object { $_.name -ceq $Name })
    if ($package.Count -ne 1) { throw "Expected a single resolved $Name" }
    $uri = [Uri]$package[0].rootUri
    if (!$uri.IsAbsoluteUri -or !$uri.IsFile) { throw "Expected hosted $Name in private cache" }
    $directory = (Resolve-Path -LiteralPath $uri.LocalPath).Path
    $relative = [IO.Path]::GetRelativePath((Join-Path $PubCache 'hosted'), $directory).Replace('\', '/')
    if ($relative -notmatch "^[^./][^/]*/$Name-[^/]+$") { throw "$Name resolved outside the private hosted cache" }
    return $directory
}

function Install-PatchSet([string]$Directory, [string[]]$Paths) {
    # A single combined patch lets git check related hunks in sequence and
    # prevents partially modifying a target when one of the patches is stale.
    $patch = [IO.Path]::GetTempFileName()
    try {
        [string[]]$parts = foreach ($file in $Paths) {
            (Get-Content -LiteralPath $file -Raw -Encoding utf8).Replace("`r`n", "`n").TrimEnd("`n")
        }
        [IO.File]::WriteAllText($patch, ($parts -join "`n") + "`n")
        # Hosted archives and Windows SDKs may use different working-tree
        # endings. Normalize Git's patch input even when autocrlf is disabled.
        $options = @('-C', $Directory, '-c', 'core.autocrlf=input', '-c', 'core.eol=lf', '-c', 'core.safecrlf=false')
        git @options apply --check $patch 2>$null
        if ($LASTEXITCODE -eq 0) {
            git @options apply $patch
            if ($LASTEXITCODE -ne 0) { throw "Failed to patch $Directory" }
        } else {
            # Reverse the order too, as some patches target the same file.
            [array]::Reverse($parts)
            [IO.File]::WriteAllText($patch, ($parts -join "`n") + "`n")
            git @options apply --reverse --check $patch
            if ($LASTEXITCODE -ne 0) { throw "Partial or incompatible patch set in $Directory" }
        }
    } finally {
        Remove-Item -LiteralPath $patch
    }
}

# Hash the actual Dart tree, not only the patch inputs. A partially changed cache
# can still pass git apply --reverse --check when edits fall outside its hunks.
function Get-YuriSourceHash([string]$PackageRoot) {
    $lib = (Resolve-Path -LiteralPath (Join-Path $PackageRoot 'lib')).Path
    [string[]]$files = [IO.Directory]::GetFiles($lib, '*.dart', [IO.SearchOption]::AllDirectories)
    if (!$files.Count) { throw "No Dart sources in $lib" }
    [string[]]$lines = foreach ($file in $files) {
        $relative = [IO.Path]::GetRelativePath($lib, $file).Replace('\', '/')
        $text = [IO.File]::ReadAllText($file).Replace("`r`n", "`n")
        $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))
        "$relative $([Convert]::ToHexString($hash))"
    }
    [array]::Sort($lines, [StringComparer]::Ordinal)
    $tree = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join "`n"))
    return [Convert]::ToHexString($tree).ToLowerInvariant()
}

function Install-YuriSource([string]$Root, [string[]]$Patches, $Hashes, [string]$Profile, [string]$Package = '.') {
    $directory = Join-Path $Root $Package
    $actual = Get-YuriSourceHash $directory
    if ($actual -ceq $Hashes.$Profile) { return }
    if ($actual -cne $Hashes.clean) {
        throw "Unexpected sources in $directory ($actual). Use a fresh Yuri cache or regenerate the reviewed SDK lock."
    }
    if ($Patches.Count) { Install-PatchSet $Root $Patches }
    $actual = Get-YuriSourceHash $directory
    if ($actual -cne $Hashes.$Profile) {
        throw "Yuri $Profile source mismatch in $directory ($actual). Verify the patch set against sdk.lock.json."
    }
}
