import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/router.dart';
import 'core/strings.dart';

const supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);
const supabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue:
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6Imhlc3NhLWxvY2FsIiwiaWF0IjoxNzk3NzgxNjcxLCJleHAiOjIxMTMxNDE2NzF9.7s_Mq6vJ4GagISEOytj36StCw9A0gEoLF-y1-QumqTo',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Staying signed in across a restart is a promise to the person, not an
  // implementation detail, so the two options that make it true are stated
  // here instead of being inherited from the library's defaults: the session
  // is written to the device and read back before the first frame, and the
  // token refreshes itself while the app is open.
  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
    authOptions: const FlutterAuthClientOptions(autoRefreshToken: true),
  );
  await _restoreUsableSession();
  runApp(const ProviderScope(child: HessaApp()));
}

/// The stored session comes back before the first frame, but its access token
/// may already be past its hour. The library refreshes it in the background
/// without anyone waiting for the result, so the first screens of the session
/// could fire queries with a dead token and get 401s - which looks exactly
/// like having been signed out. One awaited refresh here closes that window.
/// If it fails (offline, for instance) the stored session is left alone and the
/// app opens anyway; the next resume or request tries again.
Future<void> _restoreUsableSession() async {
  final auth = Supabase.instance.client.auth;
  final session = auth.currentSession;
  if (session == null || !session.isExpired) return;
  try {
    await auth.refreshSession();
  } catch (_) {
    // Keep the session we have; do not sign anybody out over a bad network.
  }
}

class HessaApp extends ConsumerWidget {
  const HessaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: hessaTheme(),
      routerConfig: router,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
