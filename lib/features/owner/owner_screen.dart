import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../auth/auth_repo.dart';
import 'owner_approvals.dart';
import 'owner_groups.dart';
import 'owner_people.dart';
import 'owner_reports.dart';
import 'owner_tickets.dart';
import 'owner_transfers.dart';
import 'owner_topups.dart';
import 'owner_ui.dart';

/// The owner surface inside the app: the four queues that cannot wait for a
/// desk, plus a read-only list of who is on the platform.
///
/// The role check here is for the person holding the phone, not for security.
/// Every query below is scoped in Postgres to `app.is_admin()`, so a build
/// with this screen in it still shows a non-admin nothing.
class OwnerScreen extends ConsumerWidget {
  const OwnerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    return profile.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        body: ErrorView(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(myProfileProvider),
        ),
      ),
      data: (p) {
        if (p == null || p['role'] != 'admin') return const OwnerDeniedScreen();
        return const OwnerConsole();
      },
    );
  }
}

class OwnerConsole extends ConsumerStatefulWidget {
  const OwnerConsole({super.key});

  @override
  ConsumerState<OwnerConsole> createState() => _OwnerConsoleState();
}

class _OwnerConsoleState extends ConsumerState<OwnerConsole> {
  int _index = 0;

  Future<void> _signOut() async {
    await ref.read(authRepoProvider).signOut();
    if (mounted) context.go('/role');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة المالك'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: S.logout,
            onPressed: _signOut,
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          OwnerTopupsTab(),
          OwnerApprovalsTab(),
          OwnerTransfersTab(),
          OwnerGroupsTab(),
          OwnerTicketsTab(),
          OwnerReportsTab(),
          OwnerPeopleTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'الشحن',
          ),
          NavigationDestination(
            icon: Icon(Icons.how_to_reg_outlined),
            selectedIcon: Icon(Icons.how_to_reg),
            label: 'الاعتمادات',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_outlined),
            selectedIcon: Icon(Icons.swap_horiz),
            label: 'التحويلات',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'المجموعات',
          ),
          NavigationDestination(
            icon: Icon(Icons.support_agent_outlined),
            selectedIcon: Icon(Icons.support_agent),
            label: 'الدعم',
          ),
          NavigationDestination(
            icon: Icon(Icons.flag_outlined),
            selectedIcon: Icon(Icons.flag),
            label: 'البلاغات',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'الناس',
          ),
        ],
      ),
    );
  }
}
