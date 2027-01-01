# Run from the checkout after flutter build windows --flavor dev.
$ErrorActionPreference = 'Stop'
$bundle = (Resolve-Path 'build/windows/x64/dev/runner/Release').Path
$exe = Get-Item -LiteralPath (Join-Path $bundle 'yuri_dev.exe')
if ($exe.VersionInfo.ProductName -cne 'Yuri Dev' -or
    $exe.VersionInfo.CompanyName -cne 'Yuri Dev' -or
    $exe.VersionInfo.OriginalFilename -cne 'yuri_dev.exe' -or
    (Test-Path -LiteralPath (Join-Path $bundle 'expiliplus.exe'))) {
    throw 'The Windows Dev runner does not have an isolated executable and AppData identity.'
}
foreach ($file in 'data/app.so', 'data/icudtl.dat', 'data/flutter_assets/AssetManifest.bin',
         'yuri_lua.dll', 'flutter_windows.dll') {
    if (!(Test-Path -LiteralPath (Join-Path $bundle $file) -PathType Leaf)) {
        throw "Missing runtime file $file"
    }
}
$version = $env:native_version
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "Missing or invalid version: $version" }
$output = (New-Item -ItemType Directory -Force 'build/dev-windows').FullName
$name = "Yuri-Dev-$version-Windows-x64"
$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe'
if (!(Test-Path $compiler)) { $compiler = (Get-Command ISCC.exe).Source }
& $compiler /Qp "/DDevVersion=$version" "/DOutputPath=$output" "/DBundlePath=$bundle" 'windows/packaging/exe/dev.iss'
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup failed' }

# Include hidden resources too, and write standard forward-slash zip paths.
$zipFile = Join-Path $output "$name.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($bundle, $zipFile, [IO.Compression.CompressionLevel]::Optimal, $false)
$files = foreach ($file in "$name.zip", "$name-Setup.exe") {
    $item = Get-Item -LiteralPath (Join-Path $output $file)
    [ordered]@{name=$item.Name; bytes=$item.Length; sha256=(Get-FileHash $item.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
}
[ordered]@{
    channel='dev'
    platform='windows-x64'
    version=$version
    build=[int]$env:version_code
    revision=$env:GITHUB_SHA
    builtAt=[DateTime]::UtcNow.ToString('o')
    files=$files
} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $output "$name.json") -Encoding utf8
