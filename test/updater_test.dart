import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hessa_app/core/updater.dart';

const _release = {
  'name': 'Hessa APK 1.0.0+57',
  'tag_name': 'apk-latest',
  'assets': [
    {
      'name': 'apk.sha256',
      'size': 80,
      'browser_download_url': 'https://github.com/otc5552/hessa-app/releases/download/apk-latest/apk.sha256',
    },
    {
      'name': 'app-debug.apk',
      'size': 157631884,
      'browser_download_url': 'https://github.com/otc5552/hessa-app/releases/download/apk-latest/app-debug.apk',
    },
  ],
};

void main() {
  test('a newer release with a version.txt marker is an update', () async {
    final payload = Map<String, dynamic>.from(_release)
      ..['assets'] = [
        ...(_release['assets'] as List),
        {
          'name': 'version.txt',
          'size': 9,
          'browser_download_url': 'https://example.invalid/version.txt',
        },
      ];
    final updater = Updater(runningVersion: '1.0.0+56', httpGet: (url) async {
      if (url.endsWith('version.txt')) return '1.0.0+57\n';
      return jsonEncode(payload);
    });
    final info = await updater.check();
    expect(info, isNotNull);
    expect(info!.version, '1.0.0+57');
    expect(info.apkUrl, endsWith('app-debug.apk'));
    expect(info.sizeBytes, 157631884);
  });

  test('the same build is not an update', () async {
    final updater = Updater(runningVersion: '1.0.0+57', httpGet: (url) async {
      if (url.endsWith('version.txt')) return '1.0.0+57';
      return jsonEncode(_release);
    });
    expect(await updater.check(), isNull);
  });

  test('an older release is not an update', () async {
    final updater = Updater(runningVersion: '1.0.0+58', httpGet: (url) async {
      if (url.endsWith('version.txt')) return '1.0.0+57';
      return jsonEncode(_release);
    });
    expect(await updater.check(), isNull);
  });

  test('without a marker it falls back to the release name', () async {
    final updater = Updater(runningVersion: '1.0.0+56', httpGet: (url) async => jsonEncode(_release));
    final info = await updater.check();
    expect(info?.version, '1.0.0+57');
  });

  test('a malformed release never claims an update', () async {
    final broken = Map<String, dynamic>.from(_release)..['name'] = 'latest build';
    final updater = Updater(runningVersion: '1.0.0+1', httpGet: (url) async => jsonEncode(broken));
    expect(await updater.check(), isNull);
  });

  test('a release with no apk asset is ignored', () async {
    final noApk = Map<String, dynamic>.from(_release)..['assets'] = const [];
    final updater = Updater(runningVersion: '1.0.0+1', httpGet: (url) async => jsonEncode(noApk));
    expect(await updater.check(), isNull);
  });

  test('a network failure is silent, not a crash', () async {
    final updater = Updater(runningVersion: '1.0.0+1', httpGet: (url) async => throw Exception('offline'));
    expect(await updater.check(), isNull);
  });
}
