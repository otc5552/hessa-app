import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'version.dart';

/// Self-update for a sideloaded APK.
///
/// The release the workflow publishes is the source of truth: tag `apk-latest`,
/// an `app-debug.apk` asset and a `version.txt` beside it carrying the same
/// version string this build knows. No token is needed, the repo is public.
///
/// Every failure here is silent by design: the app must open and work whether
/// or not GitHub answers.
const _repo = 'otc5552/hessa-app';
const _tag = 'apk-latest';

typedef HttpGetter = Future<String> Function(String url);

class UpdateInfo {
  const UpdateInfo({required this.version, required this.apkUrl, this.sizeBytes});
  final String version;
  final String apkUrl;
  final int? sizeBytes;
}

class UpdateException implements Exception {
  const UpdateException(this.messageAr);
  final String messageAr;
  @override
  String toString() => messageAr;
}

/// The updater is a platform channel into MainActivity, which owns the
/// FileProvider URI and the system installer intent.
class Installer {
  static const _channel = MethodChannel('hessa/installer');

  /// False when Android has not yet been told this app may install packages.
  /// The first update shows the permission prompt; the UI says so in advance.
  static Future<bool> canInstallPackages() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('canInstall');
      return ok ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens Android's "install unknown apps" screen for this app. The user has
  /// to switch it on once; after that the installer opens directly.
  static Future<void> requestInstallPermission() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestPermission');
    } catch (_) {}
  }

  /// Hands the downloaded APK to the system installer.
  static Future<void> install(String path) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw const UpdateException('التحديث متاح على أندرويد بس.');
    }
    try {
      await _channel.invokeMethod<void>('install', {'path': path});
    } on PlatformException catch (e) {
      throw UpdateException(e.message?.isNotEmpty == true
          ? 'مش قادر أفتح مثبّت أندرويد: ${e.message}'
          : 'مش قادر أفتح مثبّت أندرويد.');
    }
  }
}

class Updater {
  Updater({HttpClient? client, this.runningVersion = kAppVersion, HttpGetter? httpGet})
      : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 8)),
        _httpGet = httpGet;

  final HttpClient _client;
  final String runningVersion;
  /// Injected in tests so the parsing is proven without touching the network.
  final HttpGetter? _httpGet;

  Future<String> _fetch(String url) => _httpGet != null ? _httpGet(url) : _get(url);

  Future<String> _get(String url) async {
    final req = await _client.getUrl(Uri.parse(url));
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    req.headers.set(HttpHeaders.userAgentHeader, 'hessa-app');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw UpdateException('GitHub رد بحالة ${res.statusCode}.');
    }
    return res.transform(utf8.decoder).join();
  }

  /// Null means "nothing to do": no release, a malformed version, or no network.
  Future<UpdateInfo?> check() async {
    if (kIsWeb) return null;
    try {
      final body = await _fetch('https://api.github.com/repos/$_repo/releases/tags/$_tag');
      final release = jsonDecode(body) as Map<String, dynamic>;
      final assets = (release['assets'] as List? ?? const [])
          .cast<Map<String, dynamic>>();

      final apk = assets.where((a) => '${a['name']}'.endsWith('.apk')).toList();
      if (apk.isEmpty) return null;

      String? remoteVersion;
      final marker = assets.where((a) => a['name'] == 'version.txt').toList();
      if (marker.isNotEmpty) {
        final text = await _fetch('${marker.first['browser_download_url']}');
        remoteVersion = text.trim().split('\n').first.trim();
      }
      // No marker: fall back to a version inside the release name.
      remoteVersion ??= extractVersion('${release['name'] ?? ''}');

      if (remoteVersion == null) return null;
      if (!isNewerVersion(remoteVersion, running: runningVersion)) return null;

      return UpdateInfo(
        version: remoteVersion,
        apkUrl: '${apk.first['browser_download_url']}',
        sizeBytes: apk.first['size'] as int?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads to the app's temporary directory, which the FileProvider in the
  /// manifest exposes to the installer. Returns the file path.
  Future<String> download(UpdateInfo info, {void Function(double)? onProgress}) async {
    final dir = await Directory.systemTemp.createTemp('hessa_update');
    final file = File('${dir.path}/hessa-${info.version.replaceAll('+', '-')}.apk');
    try {
      final req = await _client.getUrl(Uri.parse(info.apkUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'hessa-app');
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw UpdateException('تنزيل التحديث فشل (${res.statusCode}). جرّب تاني.');
      }
      final total = res.contentLength > 0 ? res.contentLength : (info.sizeBytes ?? 0);
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 60))) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      if (received == 0) {
        throw const UpdateException('الملف اللي نزل فاضي. جرّب تاني.');
      }
      return file.path;
    } catch (e) {
      if (e is UpdateException) rethrow;
      throw const UpdateException('مش قادر أنزّل التحديث. اتأكد من الاتصال وجرّب تاني.');
    }
  }
}
