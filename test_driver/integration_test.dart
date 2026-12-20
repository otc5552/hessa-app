import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

/// Saves every screenshot the test asks for into build/screenshots/, which the
/// workflow uploads as an artifact.
Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final dir = Directory('build/screenshots')..createSync(recursive: true);
      File('${dir.path}/$name.png').writeAsBytesSync(bytes);
      return true;
    },
  );
}
