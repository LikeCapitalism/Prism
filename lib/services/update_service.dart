import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

enum UpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  ready,
  failed,
}

class _Release {
  const _Release({
    required this.version,
    required this.page,
    this.asset,
    this.size,
    this.checksums,
  });

  final String version;
  final Uri page;
  final Uri? asset;
  final int? size;
  final Uri? checksums;

  String? get fileName => asset?.pathSegments.last;
}

class UpdateService extends ChangeNotifier {
  UpdateService(this.prefs);

  final SharedPreferences prefs;

  static const repo = String.fromEnvironment('PRISM_UPDATE_REPO');
  static const currentVersion = String.fromEnvironment(
    'PRISM_VERSION',
    defaultValue: '0.0.0-local',
  );
  static const _channel = MethodChannel('prism/updater');
  static const _pendingKey = 'update_pending';
  static const _promptedKey = 'update_prompted';

  static bool get enabled => repo.isNotEmpty;

  static bool get canInstall =>
      Platform.isAndroid ||
      Platform.isWindows ||
      Platform.isLinux ||
      Platform.isMacOS;

  static String? get _assetSuffix {
    if (Platform.isAndroid) return '-android.apk';
    if (Platform.isWindows) return '-windows-x64.zip';
    if (Platform.isLinux) return '-linux-x64.tar.gz';
    if (Platform.isMacOS) return '-macos.zip';
    return null;
  }

  UpdateStatus status = UpdateStatus.idle;
  String? latestVersion;
  double progress = 0;
  String? error;
  Uri? releasePage;
  File? _file;
  _Release? _release;
  Timer? _timer;
  bool _busy = false;

  bool Function() autoUpdate = () => true;
  void Function(UpdateService service)? onPrompt;

  bool get manualMacInstall => Platform.isMacOS;

  void start() {
    if (!enabled) return;
    _timer?.cancel();
    Future<void>.delayed(const Duration(seconds: 4), check);
    _timer = Timer.periodic(const Duration(hours: 6), (_) => check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _set(UpdateStatus value) {
    status = value;
    notifyListeners();
  }

  static List<int> _parse(String version) {
    final core = version.split(RegExp('[-+]')).first;
    final parts = core.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return parts;
  }

  static bool isNewer(String candidate, String current) {
    final a = _parse(candidate);
    final b = _parse(current);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  Future<void> check({bool userInitiated = false}) async {
    if (!enabled || _busy) return;
    if (status == UpdateStatus.downloading || status == UpdateStatus.ready) {
      if (userInitiated) onPrompt?.call(this);
      return;
    }
    _busy = true;
    _set(UpdateStatus.checking);
    try {
      final release = await _fetchLatest();
      _release = release;
      latestVersion = release.version;
      releasePage = release.page;
      if (!isNewer(release.version, currentVersion)) {
        _set(UpdateStatus.upToDate);
        return;
      }
      error = null;
      _set(UpdateStatus.available);
      final auto = autoUpdate();
      if (auto && release.asset != null) {
        _busy = false;
        await download();
        return;
      }
      if (userInitiated || prefs.getString(_promptedKey) != release.version) {
        await prefs.setString(_promptedKey, release.version);
        onPrompt?.call(this);
      }
    } catch (e) {
      Logs().w('Update check failed', e);
      error = 'Couldn’t reach the update server.';
      _set(UpdateStatus.failed);
    } finally {
      _busy = false;
    }
  }

  Future<_Release> _fetchLatest() async {
    final response = await http.get(
      Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Prism',
      },
    );
    if (response.statusCode != 200) {
      throw HttpException('Release lookup failed (${response.statusCode})');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final tag = (json['tag_name'] as String? ?? '').replaceFirst('v', '');
    final assets = (json['assets'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    Map<String, dynamic>? pick(bool Function(String) test) {
      for (final a in assets) {
        if (test(a['name'] as String? ?? '')) return a;
      }
      return null;
    }

    final suffix = _assetSuffix;
    final asset = suffix == null ? null : pick((n) => n.endsWith(suffix));
    final sums = pick((n) => n == 'SHA256SUMS');
    return _Release(
      version: tag,
      page: Uri.parse(
        json['html_url'] as String? ?? 'https://github.com/$repo',
      ),
      asset: asset == null
          ? null
          : Uri.parse(asset['browser_download_url'] as String),
      size: asset?['size'] as int?,
      checksums: sums == null
          ? null
          : Uri.parse(sums['browser_download_url'] as String),
    );
  }

  Future<Directory> _updatesDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/updates');
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> download() async {
    final release = _release;
    if (release == null || release.asset == null || _busy) return;
    _busy = true;
    progress = 0;
    error = null;
    _set(UpdateStatus.downloading);
    final client = http.Client();
    try {
      if (release.checksums == null) {
        throw const FormatException('This release has no checksums.');
      }
      final sums = await client.get(
        release.checksums!,
        headers: const {'User-Agent': 'Prism'},
      );
      final expected = _expectedHash(sums.body, release.fileName!);
      if (expected == null) {
        throw const FormatException('No checksum for this download.');
      }
      final dir = await _updatesDir();
      final file = File('${dir.path}/${release.fileName}');
      final response = await client.send(
        http.Request('GET', release.asset!)..headers['User-Agent'] = 'Prism',
      );
      if (response.statusCode != 200) {
        throw HttpException('Download failed (${response.statusCode})');
      }
      final total = response.contentLength ?? release.size ?? 0;
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          progress = received / total;
          notifyListeners();
        }
      }
      await sink.close();
      final actual = (await sha256.bind(file.openRead()).first).toString();
      if (actual != expected) {
        await file.delete();
        throw const FormatException('The download didn’t match its checksum.');
      }
      _file = file;
      await prefs.setString(_pendingKey, '${release.version}|${file.path}');
      if (Platform.isMacOS) await _unpackForMac(file, release.version);
      _set(UpdateStatus.ready);
      onPrompt?.call(this);
    } catch (e) {
      Logs().w('Update download failed', e);
      error = e is FormatException
          ? e.message
          : 'The download didn’t finish. Try again later.';
      _set(UpdateStatus.failed);
    } finally {
      client.close();
      _busy = false;
    }
  }

  static String? _expectedHash(String sums, String name) {
    for (final line in const LineSplitter().convert(sums)) {
      final parts = line.trim().split(RegExp(r'\s+\*?'));
      if (parts.length >= 2 && parts.last == name) {
        return parts.first.toLowerCase();
      }
    }
    return null;
  }

  Directory? _macFolder;

  Future<void> _unpackForMac(File zip, String version) async {
    final downloads = await getDownloadsDirectory();
    if (downloads == null) {
      throw const FormatException('Prism can’t reach your Downloads folder.');
    }
    final target = Directory('${downloads.path}/Prism $version');
    if (await target.exists()) await target.delete(recursive: true);
    await target.create(recursive: true);
    final result = await Process.run('/usr/bin/ditto', [
      '-x',
      '-k',
      zip.path,
      target.path,
    ]);
    if (result.exitCode != 0) {
      throw const FormatException('The update couldn’t be unpacked.');
    }
    _macFolder = target;
  }

  Future<bool> applyPendingOnLaunch() async {
    if (!enabled || !autoUpdate()) return false;
    if (!(Platform.isWindows || Platform.isLinux)) return false;
    final pending = prefs.getString(_pendingKey);
    if (pending == null) return false;
    final split = pending.indexOf('|');
    final version = pending.substring(0, split);
    final file = File(pending.substring(split + 1));
    if (!isNewer(version, currentVersion) || !await file.exists()) {
      await prefs.remove(_pendingKey);
      return false;
    }
    _file = file;
    return install();
  }

  Future<void> cleanUp() async {
    final pending = prefs.getString(_pendingKey);
    if (pending == null) return;
    final version = pending.substring(0, pending.indexOf('|'));
    if (isNewer(version, currentVersion)) return;
    await prefs.remove(_pendingKey);
    try {
      final dir = await _updatesDir();
      await dir.delete(recursive: true);
    } catch (_) {}
  }

  Future<bool> install() async {
    final file = _file;
    if (file == null) return false;
    try {
      if (Platform.isAndroid) {
        final allowed =
            await _channel.invokeMethod<bool>('canInstall') ?? false;
        if (!allowed) {
          await _channel.invokeMethod<void>('openInstallSettings');
          return false;
        }
        await _channel.invokeMethod<void>('install', {'path': file.path});
        return true;
      }
      if (Platform.isMacOS) {
        final folder = _macFolder;
        if (folder == null) return false;
        await launchUrl(Uri.directory(folder.path));
        return true;
      }
      final installDir = File(Platform.resolvedExecutable).parent;
      if (!await _writable(installDir)) {
        await _reveal(file);
        return false;
      }
      if (Platform.isWindows) {
        await _runWindowsSwap(file, installDir);
      } else {
        await _runLinuxSwap(file, installDir);
      }
      exit(0);
    } catch (e) {
      Logs().w('Update install failed', e);
      error = 'The update couldn’t be installed.';
      _set(UpdateStatus.failed);
      return false;
    }
  }

  static Future<bool> _writable(Directory dir) async {
    final probe = File('${dir.path}/.prism-update-probe');
    try {
      await probe.writeAsString('ok');
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _reveal(File file) async {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', ['/select,', file.path]);
    } else {
      await launchUrl(Uri.file(file.parent.path));
    }
  }

  static String _ps(String value) => "'${value.replaceAll("'", "''")}'";

  static String _sh(String value) => "'${value.replaceAll("'", r"'\''")}'";

  Future<void> _runWindowsSwap(File zip, Directory installDir) async {
    final dir = await _updatesDir();
    final script = File('${dir.path}/apply.ps1');
    await script.writeAsString(
      [
        r'$ErrorActionPreference = "SilentlyContinue"',
        'Wait-Process -Id $pid -Timeout 60',
        'Start-Sleep -Milliseconds 400',
        'Expand-Archive -LiteralPath ${_ps(zip.path)} -DestinationPath ${_ps(installDir.path)} -Force',
        'Remove-Item -LiteralPath ${_ps(zip.path)} -Force',
        'Start-Process -FilePath ${_ps(Platform.resolvedExecutable)}',
      ].join('\r\n'),
    );
    await Process.start('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-File',
      script.path,
    ], mode: ProcessStartMode.detached);
  }

  Future<void> _runLinuxSwap(File archive, Directory installDir) async {
    final dir = await _updatesDir();
    final script = File('${dir.path}/apply.sh');
    await script.writeAsString(
      [
        '#!/bin/sh',
        'while kill -0 $pid 2>/dev/null; do sleep 0.3; done',
        'tar -xzf ${_sh(archive.path)} -C ${_sh(installDir.path)} && rm -f ${_sh(archive.path)}',
        'nohup ${_sh(Platform.resolvedExecutable)} >/dev/null 2>&1 &',
      ].join('\n'),
    );
    await Process.start('/bin/sh', [
      script.path,
    ], mode: ProcessStartMode.detached);
  }

  Future<void> openReleasePage() async {
    final page = releasePage ?? Uri.parse('https://github.com/$repo/releases');
    await launchUrl(page, mode: LaunchMode.externalApplication);
  }
}
