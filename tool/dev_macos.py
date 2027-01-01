"""Side-by-side local Dev build support for build_macos_semantics.py."""
import base64
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
PRODUCTION = Path('/Applications/Yuri.app')
TARGET = Path.home() / 'Applications/Yuri Dev.app'
BASE = 'io.github.sanshanhyo.expiliplus'
DEV = BASE + '.dev'
CONTAINERS = Path.home() / 'Library/Containers'
ENTITLEMENTS = ROOT / 'macos/Runner/Release.entitlements'
BOXES = ('account', 'historyword', 'localcache', 'reply', 'setting',
         'userinfo', 'video', 'watchprogress')


def support(identifier):
    return CONTAINERS / identifier / 'Data/Library/Application Support' / identifier


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def info(bundle):
    return plistlib.loads((bundle / 'Contents/Info.plist').read_bytes())


def preflight(update=False, rebuild=False):
    if update:
        if TARGET.is_symlink() or info(TARGET)['CFBundleIdentifier'] != DEV:
            raise SystemExit('Unexpected Dev installation.')
        run('codesign', '--verify', '--deep', '--strict', TARGET)
        if not (support(DEV) / 'hive/setting.hive').is_file():
            raise SystemExit('Missing local Dev preferences.')
        # The helper is rebuilt separately on every update. Allow only its
        # reviewed Xcode build phase when the project file is locally modified.
        project = 'macos/Runner.xcodeproj/project.pbxproj'
        reviewed = '6daca2308c9c0b83c7d25fa6ca3408f0e1a4a03bac3a5bbce439b03aae6ab7b3'
        changes = run('git', 'status', '--porcelain', '--no-renames', '-uall',
                      '--', 'macos', 'pubspec.yaml', 'pubspec.lock', 'hook',
                      'third_party', cwd=ROOT,
                      stdout=subprocess.PIPE).stdout.decode().splitlines()
        if not rebuild and changes and (len(changes) != 1 or changes[0][3:] != project or
                        hashlib.sha256((ROOT / project).read_bytes()).hexdigest() != reviewed):
            raise SystemExit('Native inputs changed; use a full build.')
    elif TARGET.exists() or TARGET.is_symlink():
        raise SystemExit(f'Existing app will not be replaced: {TARGET}')
    if info(PRODUCTION)['CFBundleIdentifier'] != BASE:
        raise SystemExit('Unexpected production application.')
    run('codesign', '--verify', '--deep', '--strict', PRODUCTION)
    if not (support(BASE) / 'hive/setting.hive').is_file():
        raise SystemExit('Missing source preferences.')


def edit_once(file, before, after):
    data = file.read_text()
    if data.count(before) != 1:
        raise SystemExit(f'Dev build insertion point changed: {file.name}')
    file.write_text(data.replace(before, after))


def configure(app):
    # Only change the copied project. Keep channel names and Swift module intact.
    edit_once(app / 'macos/Runner/Configs/AppInfo.xcconfig',
              'PRODUCT_BUNDLE_IDENTIFIER = ' + BASE + '\n',
              'PRODUCT_BUNDLE_IDENTIFIER = ' + DEV + '\n')
    shutil.copy2(ROOT / 'tool/dev_bootstrap.dart', app / 'lib/dev_bootstrap.dart')
    main = app / 'lib/main.dart'
    edit_once(main, "import 'dart:io';",
              "import 'dart:io';\nimport 'dev_bootstrap.dart';")
    edit_once(main, '  await _initAppPath();',
              '  await _initAppPath();\n  await prepareDevContainer(appSupportDirPath);')
    edit_once(main, '  await OnboardingEntry.prepare();',
              '  await finishDevSeed(appSupportDirPath);\n  await OnboardingEntry.prepare();')


def sign(bundle, update=False):
    meta = info(bundle)
    if meta['CFBundleIdentifier'] != DEV:
        raise SystemExit('Unexpected Dev bundle identifier.')
    executable = bundle / 'Contents/MacOS' / meta['CFBundleExecutable']
    executable.rename(executable.with_name('Yuri Dev'))
    meta['CFBundleExecutable'] = 'Yuri Dev'
    meta['CFBundleDisplayName'] = meta['CFBundleName'] = 'Yuri Dev'
    (bundle / 'Contents/Info.plist').write_bytes(plistlib.dumps(meta))
    with tempfile.TemporaryDirectory() as tmp:
        run('codesign', '-d', '--extract-certificates=leaf', PRODUCTION, cwd=tmp,
            stderr=subprocess.DEVNULL)
        # macOS uses the SHA-1 certificate fingerprint as a codesign identity selector.
        identity = hashlib.sha1((Path(tmp) / 'leaf0').read_bytes()).hexdigest()
    def resign(item, *flags):
        run('codesign', '--force', '--sign', identity, '--timestamp=none', *flags, item,
            stderr=subprocess.PIPE)
    for framework in (bundle / 'Contents/Frameworks').glob('*.framework'):
        if not update or framework.name == 'App.framework':
            resign(framework)
    helper = bundle / 'Contents/Helpers/YuriLua'
    run('/bin/bash', ROOT / 'packages/yuri_runtime_native/macos/build.sh', helper, identity)
    archs = run('lipo', '-archs', helper, stdout=subprocess.PIPE).stdout.split()
    if set(archs) != {b'arm64', b'x86_64'}:
        raise SystemExit('Expected a universal Lua helper.')
    run('codesign', '--verify', '--strict', helper)
    resign(bundle, '--entitlements', ENTITLEMENTS)
    run('codesign', '--verify', '--deep', '--strict', bundle)
    actual = run('codesign', '-d', '--entitlements', ':-', bundle,
                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
    if plistlib.loads(actual) != plistlib.loads(ENTITLEMENTS.read_bytes()):
        raise SystemExit('Unexpected Dev sandbox capabilities.')


def snapshot(source):
    # Verify two identical complete reads before publishing any database files.
    result = {}
    for box in BOXES:
        file = source / 'hive' / (box + '.hive')
        if file.is_symlink():
            raise SystemExit('Expected a regular local database.')
        if file.is_file():
            result[file.name] = file.read_bytes()
    if not {'setting.hive', 'account.hive', 'userinfo.hive'} <= result.keys():
        raise SystemExit('Incomplete source storage.')
    return result


def seed(bundle):
    source, dest = support(BASE), support(DEV)
    run(bundle / 'Contents/MacOS' / info(bundle)['CFBundleExecutable'],
        env=dict(os.environ, YURI_PREPARE_CONTAINER='1'), timeout=30,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if not dest.is_dir() or dest.resolve() != dest or source.resolve() != source:
        raise SystemExit('Expected separate local sandbox directories.')
    if (dest / 'hive').is_dir():
        print('Existing Dev data retained.')
        return
    if any(dest.iterdir()):
        raise SystemExit('Unexpected existing Dev storage; refusing to overwrite.')
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix='.dev-') as tmp:
        stage = Path(tmp)
        for name in ('fonts', 'models'):
            folder = source / name
            if folder.is_dir() and not folder.is_symlink():
                shutil.copytree(folder, stage / name, symlinks=True,
                                ignore=lambda root, names: [
                                    n for n in names if (Path(root) / n).is_symlink()])
        for _ in range(5):
            files = snapshot(source)
            time.sleep(0.15)
            if files == snapshot(source):
                break
        else:
            raise SystemExit('Production data is changing. Retry once idle.')
        (stage / 'hive').mkdir(mode=0o700)
        for name, data in files.items():
            copy = stage / 'hive' / name
            copy.write_bytes(data)
            copy.chmod(0o600)
            if copy.read_bytes() != data:
                raise SystemExit('Failed verifying Dev snapshot.')
        (stage / '.dev-seed').touch(mode=0o600)
        stage.replace(dest)  # macOS can atomically replace an empty directory.
    print(f'Verified independent snapshot of {len(files)} local stores.')


def install(bundle):
    preflight()
    sign(bundle)
    TARGET.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=TARGET.parent, prefix='.yuri-') as tmp:
        staged = Path(tmp) / TARGET.name
        run('ditto', bundle, staged)
        run('codesign', '--verify', '--deep', '--strict', staged)
        seed(staged)
        if TARGET.exists() or TARGET.is_symlink():
            raise SystemExit('Dev destination was created during the build.')
        staged.rename(TARGET)
    print('Verified Dev:', TARGET)


def assemble(app, flutter, env, framework):
    # Rebuild AOT for both architectures and regenerate tree-shaken icon fonts.
    # This mode is for Dart edits against the same local native build only.
    cache = Path('.dart_tool/hooks_runner')
    for part in ('cnativeapi', 'objective_c', 'shared/cnativeapi', 'shared/objective_c'):
        src = ROOT / cache / part
        dst = app / cache / part
        if not src.is_dir() or dst.is_dir():
            continue
        shutil.copytree(src, dst, ignore=shutil.ignore_patterns('README*'))
        for file in dst.rglob('*.json'):
            file.write_text(file.read_text().replace(str(ROOT / cache), str(app / cache)))
    settings = dict(line.split('=', 1) for line in
                    (app / 'macos/Flutter/ephemeral/Flutter-Generated.xcconfig')
                    .read_text().splitlines() if '=' in line)
    defines = settings['DART_DEFINES'] + ',' + base64.b64encode(b'YURI_DEV=true').decode()
    output = app / 'output'
    run(flutter, 'assemble', '--no-version-check', f'--output={output}',
        '-dTargetPlatform=darwin', '-dTargetFile=lib/main.dart', '-dBuildMode=release',
        '-dConfiguration=Release', '-dDarwinArchs=arm64 x86_64',
        '-dTreeShakeIcons=true', '-dTrackWidgetCreation=true', '-dDartObfuscation=false',
        '-dAction=build', f'--DartDefines={defines}', f'-dSrcRoot={app}/macos',
        '-dXcodeBuildScript=build', 'release_macos_bundle_flutter_assets',
        cwd=app, env=env)
    deps = (app / '.dart_tool/flutter_build').glob('*/kernel_snapshot_program.d')
    source = framework / 'lib/src/semantics/semantics.dart'
    if not any(str(source) in dep.read_text().replace('\\ ', ' ') for dep in deps):
        raise SystemExit('Missing patched framework dependency.')
    fresh = output / 'App.framework'
    archs = run('lipo', '-archs', fresh / 'Versions/A/App', stdout=subprocess.PIPE)
    if set(archs.stdout.split()) != {b'arm64', b'x86_64'}:
        raise SystemExit('Expected a universal Dev build.')
    original = TARGET / 'Contents/Frameworks/App.framework'
    manifest = 'Versions/A/Resources/flutter_assets/NativeAssetsManifest.json'
    if json.loads((original / manifest).read_bytes()) != json.loads((fresh / manifest).read_bytes()):
        raise SystemExit('Native assets changed; use a full build.')
    print('Verified updated universal framework and native assets.', flush=True)
    update_dev(fresh)


def update_dev(fresh):
    preflight(update=True)
    with tempfile.TemporaryDirectory(dir=TARGET.parent, prefix='.yuri-') as tmp:
        staged = Path(tmp) / TARGET.name
        # Stage on the same volume. APFS clones share untouched framework
        # blocks until a write, without sharing file identity with the live app.
        run('/bin/cp', '-cR', TARGET, staged)
        old = staged / 'Contents/Frameworks/App.framework'
        old.rename(Path(tmp) / 'prior-framework')
        run('/bin/cp', '-cR', fresh, old)
        sign(staged, update=True)
        replace_staged_dev(staged, Path(tmp))


def replace_dev(bundle):
    preflight(update=True, rebuild=True)
    sign(bundle)
    with tempfile.TemporaryDirectory(dir=TARGET.parent, prefix='.yuri-') as tmp:
        staged = Path(tmp) / TARGET.name
        run('ditto', bundle, staged)
        run('codesign', '--verify', '--deep', '--strict', staged)
        replace_staged_dev(staged, Path(tmp))


def replace_staged_dev(staged, tmp):
    # Ask only this Dev bundle to terminate normally. Never terminate Yuri.
    run('/usr/bin/swift', '-e', f'''
import AppKit
let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "{DEV}")
for app in apps {{
    guard app.bundleURL?.resolvingSymlinksInPath().path == CommandLine.arguments[1] else {{
        exit(1)
    }}
    if !app.terminate() {{ exit(1) }}
}}
for _ in 0..<150 {{
    if NSRunningApplication.runningApplications(withBundleIdentifier: "{DEV}").isEmpty {{
        exit(0)
    }}
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
}}
exit(1)
''', TARGET)
    previous = TARGET.with_name('.previous-yuri-dev-' + Path(tmp).name)
    TARGET.rename(previous)
    try:
        staged.rename(TARGET)
        run('codesign', '--verify', '--deep', '--strict', TARGET)
        run('open', TARGET)
        for _ in range(100):
            result = subprocess.run(['pgrep', '-x', 'Yuri Dev'], capture_output=True)
            if result.returncode == 0:
                pid = result.stdout.splitlines()[0].decode()
                opened = subprocess.run(['lsof', '-Fn', '-p', pid], capture_output=True)
                if all(str(path).encode() in opened.stdout for path in (
                    TARGET / 'Contents/MacOS/Yuri Dev',
                    support(DEV) / 'hive/setting.hive',
                    support(DEV) / 'hive/account.hive',
                )):
                    break
            time.sleep(0.2)
        else:
            raise RuntimeError('Dev failed to open its existing storage.')
    except BaseException:
        if TARGET.exists():
            TARGET.rename(staged)
        previous.rename(TARGET)
        raise
    previous.rename(Path(tmp) / 'previous.app')
    print('Verified updated Yuri Dev:', TARGET)
