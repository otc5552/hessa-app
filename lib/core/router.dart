import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_screens.dart';
import '../features/auth/pending_screen.dart';
import '../features/call/call_screen.dart';
import '../features/inbox/inbox_screens.dart';
import '../features/profile/profile_screen.dart';
import '../features/owner/owner_screen.dart';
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
  final refresh = AuthRefresh(ref.watch(supabaseProvider).auth.onAuthStateChange);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/start',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loggedIn = Supabase.instance.client.auth.currentSession != null;
      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/role' || loc == '/signup' || loc == '/login';
      if (!loggedIn && !isAuthRoute) return '/role';
      if (loggedIn && (isAuthRoute || loc == '/')) return '/start';
      return null;
    },
    routes: [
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
      GoRoute(path: '/wallet', builder: (_, __) => const WalletScreen()),
      GoRoute(path: '/topup', builder: (_, __) => const TopUpScreen()),
      GoRoute(path: '/create-group', builder: (_, __) => const CreateGroupScreen()),
      GoRoute(path: '/documents', builder: (_, __) => const TeacherDocumentsScreen()),
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      GoRoute(path: '/owner', builder: (_, __) => const OwnerScreen()),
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
