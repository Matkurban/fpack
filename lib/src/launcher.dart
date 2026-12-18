import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'i18n.dart';
import 'platform.dart';
import 'resolver.dart';
import 'version.dart';

/// Resolves the native core and runs it with [args], inheriting stdio.
/// Returns the exit code to use.
Future<int> runFpack(List<String> args) async {
  initLang(args);
  final HostTarget host;
  try {
    host = HostTarget.current();
  } on UnsupportedError catch (e) {
    stderr.writeln('fpack: ${e.message}');
    return 3;
  }

  final info = await _resolvePackageContext();
  final resolver = CoreResolver(packageRoot: info.root, host: host);

  if (args.isNotEmpty && args.first == '--wrapper-info') {
    return _wrapperInfo(resolver, installMethod: info.installMethod);
  }

  final ResolvedCore core;
  try {
    core = await resolver.resolve();
  } on ResolveException catch (e) {
    stderr.writeln(e);
    return 3;
  }
  return runCore(core.path, args, installMethod: info.installMethod);
}

/// Starts [core] and forwards SIGINT/SIGTERM until it exits.
Future<int> runCore(
  String core,
  List<String> args, {
  String? installMethod,
}) async {
  final Process proc;
  try {
    proc = await Process.start(
      core,
      args,
      mode: ProcessStartMode.inheritStdio,
      environment: {
        'FPACK_WRAPPER_VERSION': packageVersion,
        if (installMethod != null && installMethod.isNotEmpty)
          'FPACK_INSTALL_METHOD': installMethod,
      },
    );
  } on ProcessException catch (e) {
    stderr.writeln(
      tr(
        'fpack: cannot start $core: ${e.message}\n'
            '  fix: delete the cached binary or run with FPACK_REBUILD=1',
        'fpack：无法启动 $core：${e.message}\n'
            '  修复：删除缓存的二进制文件，或设置 FPACK_REBUILD=1 重新构建',
      ),
    );
    return 3;
  }

  // A terminal Ctrl-C reaches both processes (same process group); the
  // core treats a burst as a single press. Signals sent only to this
  // process (kill, IDE stop buttons) are forwarded.
  final subs = <StreamSubscription<ProcessSignal>>[];
  void forward(ProcessSignal s) {
    subs.add(s.watch().listen((sig) => proc.kill(sig)));
  }

  forward(ProcessSignal.sigint);
  if (!Platform.isWindows) forward(ProcessSignal.sigterm);

  final code = await proc.exitCode;
  for (final s in subs) {
    await s.cancel();
  }
  // Child killed by a signal: report 128+N like a shell would.
  return code < 0 ? 128 - code : code;
}

/// Directory of this package (works for `dart install`, `dart pub global`,
/// git and path activation).
Future<String> packageRoot() async => (await _resolvePackageContext()).root;

Future<({String root, String? installMethod})> _resolvePackageContext() async {
  Uri? libUri;
  try {
    libUri = await Isolate.resolvePackageUri(
      Uri.parse('package:fpack/fpack.dart'),
    );
  } catch (_) {
    libUri = null;
  }

  final resolvedViaPackageUri = libUri != null && libUri.scheme == 'file';
  String? scriptPath;
  try {
    if (Platform.script.scheme == 'file') {
      scriptPath = Platform.script.toFilePath();
    }
  } catch (_) {}

  final installMethod = classifyInstallMethod(
    resolvedViaPackageUri: resolvedViaPackageUri,
    executablePath: Platform.resolvedExecutable,
    scriptPath: scriptPath,
  );

  if (resolvedViaPackageUri) {
    return (
      root: File.fromUri(libUri).parent.parent.path,
      installMethod: installMethod,
    );
  }

  // AOT binary (`dart install`) or compiled snapshot without package config.
  final exePath = Platform.resolvedExecutable.isNotEmpty
      ? Platform.resolvedExecutable
      : (scriptPath ?? '');
  return (
    root: packageRootFromExecutable(exePath),
    installMethod: installMethod,
  );
}

/// Infers how fpack was installed (`dart-install`, `pub-global`, or `null`
/// when running directly from a source checkout).
String? classifyInstallMethod({
  required bool resolvedViaPackageUri,
  required String executablePath,
  String? scriptPath,
}) {
  String norm(String p) => p.replaceAll('\\', '/').toLowerCase();
  final exe = norm(executablePath);
  final script = scriptPath == null ? '' : norm(scriptPath);

  if (exe.contains('/app-bundles/') ||
      script.contains('/app-bundles/') ||
      exe.contains('/dart/install/') ||
      script.contains('/dart/install/')) {
    return 'dart-install';
  }
  if (exe.contains('/global_packages/') ||
      script.contains('/global_packages/')) {
    return 'pub-global';
  }
  if (!resolvedViaPackageUri) {
    final base = exe.split('/').last;
    if (base.isNotEmpty && base != 'dart' && base != 'dart.exe') {
      return 'dart-install';
    }
  }
  return null;
}

/// Resolves the package root for an AOT-compiled executable.
///
/// For `dart install "fpack@{path: <dir>}"`, the executable lives at
/// `<data>/install/app-bundles/fpack/<id>/bundle/bin/fpack` and the adjacent
/// `<id>/pubspec.lock` records the original path source. Resolving that path
/// lets offline bundles (`prebuilt/`) and local Go fallback (`go/`) keep
/// working under `dart install`.
String packageRootFromExecutable(String executablePath) {
  var resolved = executablePath;
  try {
    if (resolved.isNotEmpty && File(resolved).existsSync()) {
      resolved = File(resolved).resolveSymbolicLinksSync();
    }
  } catch (_) {}

  final binDir = File(resolved).parent;
  final bundleDir = binDir.parent;
  for (final candidate in [bundleDir.parent, bundleDir]) {
    final lockFile = File(
      '${candidate.path}${Platform.pathSeparator}pubspec.lock',
    );
    if (lockFile.existsSync()) {
      try {
        final sourcePath = pathSourceFromLock(
          lockFile.readAsStringSync(),
          lockFile.parent.path,
        );
        if (sourcePath != null && Directory(sourcePath).existsSync()) {
          return sourcePath;
        }
      } catch (_) {}
    }
  }
  return bundleDir.path;
}

/// Extracts the `path` source directory for `fpack` from a `pubspec.lock`
/// file (supports both JSON emitted by `dart install` and YAML).
String? pathSourceFromLock(String content, String baseDir) {
  // 1. JSON format (Dart 3.12+ `dart install` app-bundle pubspec.lock).
  try {
    final decoded = jsonDecode(content);
    if (decoded is Map) {
      final packages = decoded['packages'];
      if (packages is Map) {
        final pkg = packages['fpack'];
        if (pkg is Map && pkg['source'] == 'path') {
          final desc = pkg['description'];
          if (desc is Map && desc['path'] is String) {
            return _normalizeLockPath(
              desc['path'] as String,
              baseDir,
              isRelative: desc['relative'] == true,
            );
          }
        }
      }
      return null;
    }
  } catch (_) {
    // Fall through to YAML parsing.
  }

  // 2. Minimal YAML fallback (zero external dependencies).
  var inPackages = false;
  var inFpack = false;
  var inDescription = false;
  String? source;
  String? rawPath;
  var isRelative = false;

  for (final rawLine in const LineSplitter().convert(content)) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final indent = rawLine.length - rawLine.trimLeft().length;

    if (indent == 0) {
      inPackages = trimmed == 'packages:';
      inFpack = false;
      inDescription = false;
      continue;
    }
    if (!inPackages) continue;

    if (indent == 2) {
      inFpack = trimmed == 'fpack:';
      inDescription = false;
      continue;
    }
    if (!inFpack) continue;

    if (indent == 4) {
      inDescription = trimmed == 'description:';
      if (trimmed.startsWith('source:')) {
        source = _unquoteYaml(trimmed.substring('source:'.length).trim());
      }
      continue;
    }
    if (inDescription && indent >= 6) {
      if (trimmed.startsWith('path:')) {
        rawPath = _unquoteYaml(trimmed.substring('path:'.length).trim());
      } else if (trimmed.startsWith('relative:')) {
        isRelative = trimmed.substring('relative:'.length).trim() == 'true';
      }
    }
  }

  if (source == 'path' && rawPath != null && rawPath.isNotEmpty) {
    return _normalizeLockPath(rawPath, baseDir, isRelative: isRelative);
  }
  return null;
}

String _unquoteYaml(String value) {
  if (value.length >= 2 &&
      ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'")))) {
    return value.substring(1, value.length - 1);
  }
  return value;
}

String _normalizeLockPath(
  String raw,
  String baseDir, {
  required bool isRelative,
}) {
  var p = isRelative ? '$baseDir${Platform.pathSeparator}$raw' : raw;
  try {
    final dir = Directory(p);
    if (dir.existsSync()) {
      return dir.resolveSymbolicLinksSync();
    }
  } catch (_) {}
  while (p.endsWith('/.') || p.endsWith(r'\.')) {
    p = p.substring(0, p.length - 2);
  }
  return p;
}

Future<int> _wrapperInfo(CoreResolver r, {String? installMethod}) async {
  final go = r.env['FPACK_GO'] == 'none' ? null : r.findGo();
  final b = StringBuffer()
    ..writeln('fpack wrapper $packageVersion')
    ..writeln('  host:      ${r.host.id}')
    ..writeln('  package:   ${r.packageRoot}')
    ..writeln(
      '  bundled:   ${r.bundledPath}'
      '${File(r.bundledPath).existsSync() ? '' : '  (missing)'}',
    )
    ..writeln(
      '  cache:     ${r.cachedPath}'
      '${File(r.cachedPath).existsSync() ? '' : '  (empty)'}',
    )
    ..writeln('  download:  ${r.downloadBase}')
    ..writeln(
      '  go:        ${go ?? '(not found)'}'
      '${go == null ? '' : ' (${await r.goVersion(go) ?? '?'}; only used '
                'when no verified prebuilt core is available)'}',
    )
    ..writeln(
      '  order:     FPACK_CORE → cache → bundled → download → local go build',
    );
  if (installMethod != null) {
    b.writeln('  install:   $installMethod');
  }
  try {
    final core = await r.resolve();
    b.writeln('  using:     $core');
    b.writeln('  core:      ${await r.coreVersion(core.path) ?? '?'}');
  } on ResolveException catch (e) {
    b.writeln('  using:     (none)\n$e');
    stdout.write(b);
    return 3;
  }
  stdout.write(b);
  return 0;
}
