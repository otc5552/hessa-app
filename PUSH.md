# Push and run (for the worker with GitHub access)

1. Create a repository on otc5552's account: `hessa-app` (private is fine).
2. The repo root is the `hessa_app/` folder in this archive. Initialise a git
   repo there on branch `main`, commit everything, point it at the new
   repository's URL and push. (The agent that prepared this archive cannot add a
   remote itself; that is why this step is written as instructions.)
3. Repository secrets (Settings -> Secrets -> Actions):
   - `SUPABASE_URL` - the project URL, e.g. https://xxxx.supabase.co
   - `SUPABASE_ANON_KEY` - the anon key
   Until these exist the APK builds but points at nothing, and the emulator job is skipped.
4. Pushing to `main` triggers `.github/workflows/android.yml`:
   - Java 17 + Flutter stable, `flutter pub get`, `flutter analyze`, `flutter test`
   - `flutter build apk --debug` with the two dart-defines
   - publishes `app-debug.apk` + `apk.sha256` to the rolling release tag `apk-latest`
   Public link: https://github.com/otc5552/hessa-app/releases/download/apk-latest/app-debug.apk
5. `.github/workflows/ui-screenshots.yml` boots an Android emulator and runs
   `integration_test/app_test.dart` through `flutter drive`, uploading
   `build/screenshots/` as the `hessa-screens` artifact. Same two secrets, and a
   backend that allows signup.

Nothing here needs an Android SDK on the build box; the workflows install it.
