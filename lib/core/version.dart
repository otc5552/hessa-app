/// The running build's version, in the form `1.0.0+42`.
///
/// The build workflow passes the same value it writes into version.txt beside
/// the APK, so the app and the release always speak about the same build.
const String kAppVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0+1');

/// Compare two versions of the form `1.2.3` or `1.2.3+45`.
///
/// Returns 1 when [a] is newer, -1 when it is older, 0 when they are the same,
/// and null when either side is not a version at all - a malformed remote value
/// must never make the app claim an update exists.
int? compareVersions(String a, String b) {
  final pa = _parse(a);
  final pb = _parse(b);
  if (pa == null || pb == null) return null;
  for (var i = 0; i < 3; i++) {
    if (pa.name[i] != pb.name[i]) return pa.name[i] > pb.name[i] ? 1 : -1;
  }
  if (pa.build != pb.build) return pa.build > pb.build ? 1 : -1;
  return 0;
}

/// True only when [remote] is a well-formed version strictly newer than the
/// running build.
bool isNewerVersion(String remote, {String running = kAppVersion}) {
  final cmp = compareVersions(remote, running);
  return cmp != null && cmp > 0;
}

/// Pulls a version out of free text such as "Hessa APK 1.0.0+57".
/// Returns null when there is none, so a release named "latest build" cannot
/// be mistaken for an update.
String? extractVersion(String text) {
  final m = RegExp(r'(\d+\.\d+\.\d+(?:\+\d+)?)').firstMatch(text);
  if (m == null) return null;
  final candidate = m.group(1)!;
  return _parse(candidate) == null ? null : candidate;
}

class _Version {
  const _Version(this.name, this.build);
  final List<int> name;
  final int build;
}

final _versionRe = RegExp(r'^\s*v?(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?\s*$');

_Version? _parse(String raw) {
  final m = _versionRe.firstMatch(raw);
  if (m == null) return null;
  return _Version(
    [
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    ],
    m.group(4) == null ? 0 : int.parse(m.group(4)!),
  );
}
