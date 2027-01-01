#!/usr/bin/env python3
"""Build Yuri with flutter/flutter#193372 on the project's pinned Flutter 3.47.9.

Run after the normal macOS dependency setup. The app and the Flutter framework
are staged separately so no SDK sources or project package mappings are edited.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
PATCH = ROOT / 'tool/flutter_193372.patch'
# https://github.com/flutter/flutter/pull/193372.diff (merged as b304cf18b686)
SHA256 = '9af79e5717cc6b05bf2d577706c22dbe9f605e164ae6321587b2d7f7deea8fac'


def local_path(uri):
    return Path(unquote(urlsplit(uri).path)).resolve()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--dev', action='store_true',
                        help='Build a separate local Yuri Dev with a one-time data snapshot.')
    modes.add_argument('--update-dev', action='store_true',
                       help='Update Dart UI only, retaining an existing Yuri Dev sandbox.')
    modes.add_argument('--rebuild-dev', action='store_true',
                        help='Rebuild the whole existing Dev app, preserving its sandbox.')
    modes.add_argument('--release-config', type=Path,
                        help='Apply release metadata from the CI build.ps1 step.')
    options = parser.parse_args()
    dev = options.dev or options.update_dev or options.rebuild_dev
    if dev:
        import dev_macos
        dev_macos.preflight(update=options.update_dev or options.rebuild_dev,
                            rebuild=options.rebuild_dev)
    config = json.loads((ROOT / '.dart_tool/package_config.json').read_text())
    if config.get('flutterVersion') != '3.47.9':
        raise SystemExit('Revalidate the Flutter patch before changing SDK versions.')
    if hashlib.sha256(PATCH.read_bytes()).hexdigest() != SHA256:
        raise SystemExit('Unexpected Flutter patch digest.')
    sdk = local_path(config['flutterRoot'])
    metadata = json.loads((sdk / 'bin/cache/flutter.version.json').read_text())
    if metadata.get('frameworkRevision') != 'c197ca5199e9ee5661e865596c9c07294dfab51c':
        raise SystemExit('The installed Flutter SDK differs from the validated revision.')
    flutter = sdk / 'bin/flutter'
    env = dict(os.environ, PUB_CACHE=str(local_path(config['pubCache'])),
               FLUTTER_ROOT=str(sdk), PATH=f"{sdk}/bin:{os.environ['PATH']}")
    output = ROOT / ('build/macos-dev' if dev else 'build/macos-semantics')
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='stage-', dir=output) as tmp:
        stage = Path(tmp)
        app = stage / 'app'
        framework = stage / 'packages/flutter'
        original = sdk / 'packages/flutter'
        for sub in ('lib', 'test/semantics', 'test/widgets'):
            (framework / sub).mkdir(parents=True)
        shutil.copytree(original / 'lib', framework / 'lib', dirs_exist_ok=True,
                        ignore=shutil.ignore_patterns('README*'))
        for file in ('pubspec.yaml', 'test/semantics/semantics_update_test.dart',
                     'test/widgets/button_tester.dart'):
            shutil.copy2(original / file, framework / file)
        subprocess.run(['patch', '-f', '-F', '0', '-p1', '-i', str(PATCH)],
                       cwd=stage, check=True)
        (app / '.dart_tool').mkdir(parents=True)
        for name in ('pubspec.yaml', 'pubspec.lock', 'l10n.yaml', '.metadata',
                     '.flutter-plugins-dependencies', '.dart_tool/package_graph.json'):
            shutil.copy2(ROOT / name, app / name)
        for name in ('lib', 'hook', 'macos', 'packages'):
            shutil.copytree(ROOT / name, app / name, symlinks=True,
                            ignore=shutil.ignore_patterns('README*', 'Pods', 'xcuserdata', '.dart_tool', 'build'))
        for name in ('third_party', 'assets'):
            (app / name).symlink_to(ROOT / name, target_is_directory=True)
        # Preserve the existing checksum-verified native runtime download cache.
        archives = Path('.dart_tool/hooks_runner/shared/yuri/build/onnxruntime/archives')
        if (ROOT / archives).is_dir():
            shutil.copytree(ROOT / archives, app / archives)
        # Local pub dependencies can use relative or absolute URIs. Pin the
        # staged app to its own source tree in both cases, just like Xcode.
        packages = {entry['name']: entry for entry in config['packages']}
        for name in ('yuri_runtime', 'yuri_runtime_native', 'yuri_runtime_ui'):
            directory = app / 'packages' / name
            if name not in packages or not (directory / 'pubspec.yaml').is_file():
                raise SystemExit(f'Missing runtime package {name}. Run flutter pub get first.')
            packages[name]['rootUri'] = directory.as_uri()
        packages['yuri']['rootUri'] = app.as_uri()
        package = packages['flutter']
        if local_path(package['rootUri']) != original.resolve():
            raise SystemExit('Unexpected Flutter package location.')
        package['rootUri'] = framework.as_uri()
        (app / '.dart_tool/package_config.json').write_text(json.dumps(config))
        shutil.copytree(framework / 'test', app / 'test')

        def run(*args):
            subprocess.run(args, cwd=app, env=env, check=True)

        if dev:
            dev_macos.configure(app)
        if options.update_dev:
            dev_macos.assemble(app, flutter, env, framework)
            return
        run(flutter, 'test', '--no-pub', '--reporter', 'expanded',
            'test/semantics/semantics_update_test.dart')
        defines = ['--dart-define=YURI_DEV=true'] if dev else []
        if options.release_config:
            metadata = json.loads(options.release_config.read_text(encoding='utf-8-sig'))
            defines.extend([
                '--dart-define-from-file=' + str(options.release_config.resolve()),
                '--build-name=' + metadata['pili.name'].split('+')[0].split('-')[0],
                '--build-number=' + str(metadata['pili.code']),
            ])
        run(flutter, 'build', 'macos', '--release', '--no-pub', *defines)
        settings = (app / 'macos/Flutter/ephemeral/Flutter-Generated.xcconfig').read_text()
        if (f'FLUTTER_APPLICATION_PATH={app}' not in settings.splitlines() or
                f'PACKAGE_CONFIG={app}/.dart_tool/package_config.json' not in settings.splitlines()):
            raise SystemExit('Xcode used a different project or package configuration.')
        source = framework / 'lib/src/semantics/semantics.dart'
        depfiles = (app / '.dart_tool/flutter_build').glob('*/kernel_snapshot_program.d')
        if not any(str(source) in dep.read_text().replace('\\ ', ' ') for dep in depfiles):
            raise SystemExit('Release kernel did not use the patched framework.')
        print('Release kernel input verified:', source, flush=True)
        bundle = app / 'build/macos/Build/Products/Release/Yuri.app'
        run('codesign', '--verify', '--deep', '--strict', bundle)
        run('lipo', '-archs', bundle / 'Contents/MacOS/Yuri')
        if options.rebuild_dev:
            dev_macos.replace_dev(bundle)
            return
        if dev:
            dev_macos.install(bundle)
            return
        target = output / 'Yuri.app'
        if target.exists():
            target.rename(stage / 'previous.app')
        try:
            bundle.rename(target)
        except BaseException:
            if (stage / 'previous.app').exists():
                (stage / 'previous.app').rename(target)
            raise
        print('Verified release:', target)


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    main()
