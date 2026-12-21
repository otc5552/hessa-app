import 'dart:io';

import 'package:video_player/video_player.dart';

/// Reads the clip's own length. Returns null when the file cannot be opened,
/// so the caller can refuse it rather than send a duration it made up.
Future<int?> videoDurationSeconds(String path) async {
  final controller = VideoPlayerController.file(File(path));
  try {
    await controller.initialize();
    final d = controller.value.duration;
    if (d.inMilliseconds <= 0) return null;
    return (d.inMilliseconds / 1000).round();
  } catch (_) {
    return null;
  } finally {
    await controller.dispose();
  }
}

const bool canReadVideoDuration = true;
