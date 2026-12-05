# Windows ClearType engine

The Windows x64 release workflow builds Flutter 3.47.9 from its pinned source
and applies `cleartype.patch`. The patch requests LCD text through SkParagraph
and gives the Windows compositor framebuffer the matching RGB or BGR geometry.
The Windows DirectWrite font manager supplies the glyph masks.

The engine reads Windows font smoothing and display rotation once per process.
ClearType must be enabled in Windows. Failed queries, disabled ClearType and any
attached rotated desktop display use grayscale antialiasing. Restart the app
after changing these settings or the display layout.

Only the framebuffer presented 1 to 1 to the window receives pixel geometry.
Transparent saveLayers, raster caches, image exports and offscreen textures keep
their default grayscale fallback. Some animated or cached text will therefore
use grayscale rendering. The app supplies an opaque root background on Windows.

## Build

Use Windows x64 with the Visual Studio 2022 C++ desktop tools and Windows SDK
Debugging Tools. The first engine build needs at least 30 GiB of free space.
The build script checks the Flutter revision and hashes the patch and resulting
engine archive. Its verification step checks the DLL shipped in the app bundle.

```powershell
python lib/scripts/windows_cleartype_engine.py prepare --work-dir C:\ep-engine
flutter build windows --release
python lib/scripts/windows_cleartype_engine.py verify --bundle build/windows/x64/runner/Release
```

The regular Windows release workflow performs these steps automatically. Debug
and profile builds use the stock Flutter engine. Update the source pins and
revalidate the patch before upgrading Flutter.

## Verify

The patched engine adds four `SkiaParagraphBuilderTests.ClearType*` tests. They
cover default and span font edging, Windows preferences, Impeller, and actual
DirectWrite RGB/BGR pixels at 100%, 125%, 150% and 200% scale. The pixel test
injects its font edging through a private test constructor, so it does not
change Windows settings or depend on the CI session's font smoothing settings.
It also checks grayscale pixels on unknown-geometry surfaces and transparent
saveLayers. The engine builder runs this filter before caching an archive.

Native app acceptance still requires checking a packaged release on Windows.
Inspect white and black text on opaque backgrounds, comments while scrolling,
route transitions, opacity animations and dialogs. Repeat with Windows
ClearType disabled and re-enabled, restarting the app each time, and with
125%, 150% and 200% desktop DPI. Confirm the rotated-display fallback and check
for color fringes around translucent content. This repository change has only
received source-level and mocked platform-logic validation on macOS so far.
