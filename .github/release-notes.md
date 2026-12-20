# Hessa — Android APK (rolling)

Debug build of the Hessa app (حِصّة), rebuilt on every push to `main`.

**Download:** `app-debug.apk` below. On the phone, open the file and allow
installing from this source, or `adb install -r app-debug.apk`.

- Debug-signed, not a Play Store build.
- `arm64-v8a` and `x86_64` are both included in the universal debug APK.
- `apk.sha256` sits beside it.
- The backend URL and anon key are compiled in from repository secrets at build
  time. If those secrets are empty the app installs but cannot reach a backend.
