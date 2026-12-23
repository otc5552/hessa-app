import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_screens.dart';
import '../features/auth/pending_screen.dart';
import '../features/auth/reset_password_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/call/call_screen.dart';
import '../features/inbox/inbox_screens.dart';
import '../features/profile/profile_screen.dart';
import '../features/reports/report_screen.dart';
import '../features/owner/owner_screen.dart';
import '../features/owner/owner_ui.dart';
import '../features/student/pay_group_screen.dart';
import '../features/student/student_screens.dart';
import '../features/teacher/teacher_screens.dart';
import '../features/teacher/documents_screen.dart';
import 'providers.dart';

class AuthRefresh extends ChangeNotifier {
  AuthRefresh(Stream<AuthState> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }
  late final dynamic _sub;
  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  // A recovery link is the only thing that may put someone on the
  // new-password screen. The flag is set by a listener registered before the
  // router's own one, so the redirect below already sees it on that same auth
  // event instead of a frame later.
  final recovery = ref.read(recoveryPendingProvider.notifier);
  final recoverySub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) recovery.state = true;
  });
  ref.onDispose(recoverySub.cancel);

  final refresh = AuthRefresh(ref.watch(supabaseProvider).auth.onAuthStateChange);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: refresh,
    redirect: (context, state) async {
      final loggedIn = Supabase.instance.client.auth.currentSession != null;
      final loc = state.matchedLocation;
      // Coming back from a reset link, the only place to be is the screen that
      // sets the new password. Without this the recovery session counts as a
      // normal sign-in and the person lands on their home screen with the old
      // password still in place.
      if (ref.read(recoveryPendingProvider)) {
        return loc == '/reset-password' ? null : '/reset-password';
      }
      final isAuthRoute =
          loc == '/welcome' || loc == '/role' || loc == '/signup' || loc == '/login' || loc == '/reset-password';
      if (!loggedIn && !isAuthRoute) return '/welcome';
      if (loggedIn && (isAuthRoute || loc == '/')) return '/start';
      // The owner console is a role, not a link. A signed-in student or teacher
      // who reaches /owner is sent to the one plain answer instead of a screen
      // full of queries the database will refuse.
      if (loggedIn && loc == '/owner') {
        final role = await _roleOrNull(ref);
        if (role != null && role != 'admin') return '/owner-denied';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/reset-password', builder: (_, __) => const ResetPasswordScreen()),
      GoRoute(path: '/role', builder: (_, __) => const RoleSelectScreen()),
      GoRoute(
        path: '/signup',
        builder: (_, state) => SignupScreen(role: state.uri.queryParameters['role'] ?? 'student'),
      ),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/start', builder: (_, __) => const StartRouterScreen()),
      GoRoute(path: '/pending', builder: (_, __) => const PendingScreen()),
      GoRoute(path: '/onboarding/student', builder: (_, __) => const StudentOnboardingScreen()),
      GoRoute(path: '/onboarding/teacher', builder: (_, __) => const TeacherOnboardingScreen()),
      GoRoute(path: '/home', builder: (_, __) => const StudentHomeScreen()),
      GoRoute(path: '/teacher', builder: (_, __) => const TeacherHomeScreen()),
      GoRoute(
        path: '/group/:id',
        builder: (_, state) => GroupDetailsScreen(groupId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/bookings', builder: (_, __) => const MyBookingsScreen()),
      GoRoute(
        path: '/pay/:groupId',
        builder: (_, state) => PayGroupScreen(groupId: state.pathParameters['groupId']!),
      ),
      GoRoute(path: '/wallet', builder: (_, __) => const WalletScreen()),
      GoRoute(path: '/topup', builder: (_, __) => const TopUpScreen()),
      GoRoute(path: '/create-group', builder: (_, __) => const CreateGroupScreen()),
      GoRoute(path: '/documents', builder: (_, __) => const TeacherDocumentsScreen()),
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      GoRoute(path: '/report', builder: (_, __) => const ReportScreen()),
      GoRoute(path: '/owner', builder: (_, __) => const OwnerScreen()),
      GoRoute(path: '/owner-denied', builder: (_, __) => const OwnerDeniedScreen()),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/chats', builder: (_, __) => const ConversationsScreen()),
      GoRoute(
        path: '/chat/:conversationId',
        builder: (_, state) => ChatScreen(conversationId: state.pathParameters['conversationId']!),
      ),
      GoRoute(path: '/support', builder: (_, __) => const SupportScreen()),
      GoRoute(
        path: '/call/:sessionId',
        builder: (_, state) => CallScreen(sessionId: state.pathParameters['sessionId']!),
      ),
    ],
  );
});

/// The signed-in account's role, read once. A failure returns null so the
/// screen shows the error itself rather than the router bouncing in a loop.
Future<String?> _roleOrNull(Ref ref) async {
  try {
    final profile = await ref.read(myProfileProvider.future);
    return profile?['role'] as String?;
  } catch (_) {
    return null;
  }
}
