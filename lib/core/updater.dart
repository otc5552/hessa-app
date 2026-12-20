// One API, two implementations: the real updater on a device, a no-op on web.
export 'updater_stub.dart' if (dart.library.io) 'updater_io.dart';
