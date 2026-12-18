# Keep both the SDK and the Pub package patch sets reproducible across platforms.
function Get-PatchFingerprint([string[]]$Paths) {
    $ordered = foreach ($file in $Paths) {
        "$file $((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash)"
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
        git -C $Directory apply --check $patch 2>$null
        if ($LASTEXITCODE -eq 0) {
            git -C $Directory apply $patch
            if ($LASTEXITCODE -ne 0) { throw "Failed to patch $Directory" }
        } else {
            # Reverse the order too, as some patches target the same file.
            [array]::Reverse($parts)
            [IO.File]::WriteAllText($patch, ($parts -join "`n") + "`n")
            git -C $Directory apply --reverse --check $patch
            if ($LASTEXITCODE -ne 0) { throw "Partial or incompatible patch set in $Directory" }
        }
    } finally {
        Remove-Item -LiteralPath $patch
    }
}
