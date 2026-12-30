# No SDK/network required. Verify that only the resolved copy is modified.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../lib/scripts/patch_helpers.ps1"
$fixture = Join-Path ([IO.Path]::GetTempPath()) "expili-patch-$([guid]::NewGuid())"
$root = Join-Path $fixture 'pub'
$target = Join-Path $root 'hosted/pub.dev/material_ui-1.11.0'
$other = Join-Path $root 'hosted/pub.dev/material_ui-1.9.0'
try {
    New-Item -ItemType Directory -Force $target,$other | Out-Null
    $file = Join-Path $target 'example.txt'
    $patch = Join-Path $fixture 'fixture.patch'
    [IO.File]::WriteAllText($file, "before`n")
    [IO.File]::WriteAllText($patch, "--- a/example.txt`r`n+++ b/example.txt`r`n@@ -1 +1 @@`r`n-before`r`n+after`r`n")
    $hash = Get-PatchFingerprint @($patch)
    [IO.File]::WriteAllText($patch, [IO.File]::ReadAllText($patch).Replace("`r`n", "`n"))
    if ($hash -cne (Get-PatchFingerprint @($patch))) { throw 'Patch line endings changed cache key' }
    $config = @{ packages = @(@{ name = 'material_ui'; rootUri = ([uri]::new($target)).AbsoluteUri }) }
    $resolved = Get-HostedPackageRoot $config 'material_ui' $root
    if ($resolved -ne $target) { throw "Selected wrong package $resolved" }
    Install-PatchSet $resolved @($patch)
    Install-PatchSet $resolved @($patch)
    if ((Get-Content $file -Raw) -ne "after`n") { throw 'Patch did not apply cleanly' }
    if ($hash -ne (Get-PatchFingerprint @($patch))) { throw 'Source patch changed' }
    if (!(Test-Path $other)) { throw 'Unrelated package removed' }
    $rejected = $false
    try { Get-HostedPackageRoot $config 'material_ui' (Join-Path $fixture 'other') } catch { $rejected = $true }
    if (!$rejected) { throw 'External cache should be rejected' }
    [IO.File]::WriteAllText($file, "unexpected`n")
    $rejected = $false
    try { Install-PatchSet $resolved @($patch) 2>$null } catch { $rejected = $true }
    if (!$rejected -or (Get-Content $file -Raw) -ne "unexpected`n") { throw 'Conflict not preserved' }
    # Verify clean/first-run/retry and reject changes outside the patched hunk.
    $lib = Join-Path $fixture 'lib'
    New-Item -ItemType Directory $lib | Out-Null
    $dart = Join-Path $lib 'fixture.dart'
    [IO.File]::WriteAllText($dart, "after`r`n")
    $expected = Get-YuriSourceHash $fixture
    [IO.File]::WriteAllText($dart, "before`r`n")
    $hashes = @{ clean = Get-YuriSourceHash $fixture; desktop = $expected }
    [IO.File]::WriteAllText($patch, "--- a/lib/fixture.dart`n+++ b/lib/fixture.dart`n@@ -1 +1 @@`n-before`n+after`n")
    Install-YuriSource $fixture @($patch) $hashes desktop
    Install-YuriSource $fixture @($patch) $hashes desktop
    if ((Get-YuriSourceHash $fixture) -cne $expected) { throw 'Source tree hash mismatch' }
    [IO.File]::WriteAllText((Join-Path $lib 'unrelated.dart'), 'unexpected')
    $rejected = $false
    try { Install-YuriSource $fixture @($patch) $hashes desktop } catch { $rejected = $true }
    if (!$rejected) { throw 'An untracked source outside the patch was accepted' }

    Write-Output 'PASS: exact package selection, private cache, normalized patch, retry and conflicts'
} finally {
    Remove-Item -Recurse -Force $fixture
}
