import 'package:flutter_test/flutter_test.dart';
import 'package:hessa_app/core/version.dart';

void main() {
  group('compareVersions', () {
    test('an older remote build is not an update', () {
      expect(compareVersions('1.0.0+41', '1.0.0+42'), -1);
      expect(isNewerVersion('1.0.0+41', running: '1.0.0+42'), isFalse);
    });

    test('an equal build is not an update', () {
      expect(compareVersions('1.0.0+42', '1.0.0+42'), 0);
      expect(isNewerVersion('1.0.0+42', running: '1.0.0+42'), isFalse);
    });

    test('a newer build is an update', () {
      expect(compareVersions('1.0.0+43', '1.0.0+42'), 1);
      expect(isNewerVersion('1.0.0+43', running: '1.0.0+42'), isTrue);
      expect(isNewerVersion('1.1.0+1', running: '1.0.9+99'), isTrue);
    });

    test('a build without a build number compares on the name', () {
      expect(isNewerVersion('1.2.0', running: '1.0.0+7'), isTrue);
      expect(compareVersions('1.0.0', '1.0.0+7'), -1);
    });

    test('malformed versions never claim an update', () {
      for (final bad in ['', 'latest', 'v1', '1.0', 'abc+3', '1.0.0.0']) {
        expect(compareVersions(bad, '1.0.0+1'), isNull, reason: bad);
        expect(isNewerVersion(bad, running: '1.0.0+1'), isFalse, reason: bad);
      }
    });

    test('a v prefix and stray spaces are tolerated', () {
      expect(compareVersions(' v1.0.0+9 ', '1.0.0+8'), 1);
    });
  });
}
