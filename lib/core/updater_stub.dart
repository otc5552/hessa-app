// Web build: the self-updater is an Android feature. Everything here compiles
// and does nothing, so the app still builds for the screenshot harness.

const String kUnusedUpdaterStub = 'web';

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

class Installer {
  static Future<bool> canInstallPackages() async => true;
  static Future<void> requestInstallPermission() async {}
  static Future<void> install(String path) async {
    throw const UpdateException('التحديث متاح على أندرويد بس.');
  }
}

typedef HttpGetter = Future<String> Function(String url);

class Updater {
  Updater({Object? client, this.runningVersion = '', HttpGetter? httpGet});
  final String runningVersion;
  Future<UpdateInfo?> check() async => null;
  Future<String> download(UpdateInfo info, {void Function(double)? onProgress}) async {
    throw const UpdateException('التحديث متاح على أندرويد بس.');
  }
}
