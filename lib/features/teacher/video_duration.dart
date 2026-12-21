// The clip's real length, read from the file itself. On a device that is the
// video_player engine; the web build (screenshot harness only) has no way to
// open a local file, and says so instead of guessing a number.
export 'video_duration_stub.dart' if (dart.library.io) 'video_duration_io.dart';
