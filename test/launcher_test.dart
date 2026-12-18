@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:fpack/src/launcher.dart';
import 'package:fpack/src/version.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('fpack_launcher'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<String> script(String body) async {
    final f = File('${tmp.path}/core')..writeAsStringSync('#!/bin/sh\n$body\n');
    await Process.run('chmod', ['755', f.path]);
    return f.path;
  }

  test(
    'exit code, wrapper version, and install method are passed through',
    () async {
      final out = '${tmp.path}/out';
      final core = await script(
        'echo "\$FPACK_WRAPPER_VERSION|\$FPACK_INSTALL_METHOD|\$*" > $out\nexit 7',
      );
      expect(
        await runCore(core, ['build', 'apk'], installMethod: 'dart-install'),
        7,
      );
      expect(
        File(out).readAsStringSync().trim(),
        '$packageVersion|dart-install|build apk',
      );
    },
  );

  test('a core killed by a signal maps to 128+N', () async {
    final core = await script(r'kill -TERM $$');
    expect(await runCore(core, []), 143);
  });

  test('missing core is a clean error', () async {
    expect(await runCore('${tmp.path}/nope', []), 3);
  });

  test('package root contains the Go sources', () async {
    final root = await packageRoot();
    expect(File('$root/go/go.mod').existsSync(), isTrue);
  });

  group('dart install AOT package root resolution', () {
    test('resolves path source from JSON pubspec.lock next to bundle/', () {
      final srcDir = Directory('${tmp.path}/src_repo')..createSync();
      final bundleBin = Directory(
        '${tmp.path}/install/app-bundles/fpack/local/bundle/bin',
      )..createSync(recursive: true);
      final exe = File('${bundleBin.path}/fpack')..writeAsStringSync('');
      File(
        '${tmp.path}/install/app-bundles/fpack/local/pubspec.lock',
      ).writeAsStringSync(
        jsonEncode({
          'packages': {
            'fpack': {
              'dependency': 'direct main',
              'description': {'path': '${srcDir.path}/.', 'relative': false},
              'source': 'path',
              'version': packageVersion,
            },
          },
        }),
      );

      final linkDir = Directory('${tmp.path}/install/bin')
        ..createSync(recursive: true);
      final symlink = Link('${linkDir.path}/fpack')..createSync(exe.path);

      expect(
        packageRootFromExecutable(symlink.path),
        srcDir.resolveSymbolicLinksSync(),
      );
    });

    test('resolves path source from YAML pubspec.lock fallback', () {
      final srcDir = Directory('${tmp.path}/yaml_repo')..createSync();
      final lock =
          '''
packages:
  fpack:
    dependency: "direct main"
    description:
      path: "${srcDir.path}"
      relative: false
    source: path
    version: "$packageVersion"
''';
      expect(
        pathSourceFromLock(lock, tmp.path),
        srcDir.resolveSymbolicLinksSync(),
      );
    });

    test('falls back to bundle dir for hosted/git dart install', () {
      final bundleBin = Directory(
        '${tmp.path}/install/app-bundles/fpack/hosted/bundle/bin',
      )..createSync(recursive: true);
      final exe = File('${bundleBin.path}/fpack')..writeAsStringSync('');
      File(
        '${tmp.path}/install/app-bundles/fpack/hosted/pubspec.lock',
      ).writeAsStringSync(
        jsonEncode({
          'packages': {
            'fpack': {
              'dependency': 'direct main',
              'description': {'name': 'fpack', 'url': 'https://pub.dev'},
              'source': 'hosted',
              'version': packageVersion,
            },
          },
        }),
      );

      expect(
        packageRootFromExecutable(exe.path),
        Directory(
          '${tmp.path}/install/app-bundles/fpack/hosted/bundle',
        ).resolveSymbolicLinksSync(),
      );
    });
  });

  group('classifyInstallMethod', () {
    test('detects dart-install from app-bundles path', () {
      expect(
        classifyInstallMethod(
          resolvedViaPackageUri: false,
          executablePath:
              '/Users/me/Library/Application Support/Dart/install/app-bundles/fpack/local/bundle/bin/fpack',
        ),
        'dart-install',
      );
    });

    test('detects pub-global from global_packages script path', () {
      expect(
        classifyInstallMethod(
          resolvedViaPackageUri: true,
          executablePath: '/usr/local/bin/dart',
          scriptPath:
              '/Users/me/.pub-cache/global_packages/fpack/bin/fpack.dart-3.11.0.snapshot',
        ),
        'pub-global',
      );
    });

    test('returns null when running from a source checkout', () {
      expect(
        classifyInstallMethod(
          resolvedViaPackageUri: true,
          executablePath: '/usr/local/bin/dart',
          scriptPath: '/Users/me/develop/fpack/bin/fpack.dart',
        ),
        isNull,
      );
    });
  });
}
