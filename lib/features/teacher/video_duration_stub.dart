/// Web: there is no local file to open, so the length is unknown. The upload
/// screen refuses the video instead of inventing a duration the database would
/// then trust.
Future<int?> videoDurationSeconds(String path) async => null;

const bool canReadVideoDuration = false;
