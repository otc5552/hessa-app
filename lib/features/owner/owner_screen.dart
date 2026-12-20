import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../auth/auth_repo.dart';

/// The owner surface is the dashboard, not the student or teacher app. An
/// admin account lands here: the counts come from the database and the button
/// opens the dashboard itself.
const kOwnerDashboardUrl = String.fromEnvironment(
  'OWNER_DASHBOARD_URL',
  defaultValue: 'https://otc5552.github.io/hessa-admin/',
);

final ownerCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final db = ref.watch(supabaseProvider);
  final pending = await db.from('profiles').select('id').eq('status', 'pending');
  final students = await db.from('profiles').select('id').eq('role', 'student');
  final teachers = await db.from('profiles').select('id').eq('role', 'teacher');
  final tickets = await db.from('support_tickets').select('id').eq('status', 'open');
  return {
    'pending': (pending as List).length,
    'students': (students as List).length,
    'teachers': (teachers as List).length,
    'tickets': (tickets as List).length,
  };
});

class OwnerScreen extends ConsumerWidget {
  const OwnerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(ownerCountsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة المالك'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: S.logout,
            onPressed: () async {
              await ref.read(authRepoProvider).signOut();
              if (context.mounted) context.go('/role');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const AppCard(
            child: Text(
              'حسابك حساب إدارة. الاعتمادات والطلبات والمحادثات كلها في لوحة المالك على الويب — التطبيق ده للطلاب والمعلمين.',
              style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
            ),
          ),
          const SizedBox(height: 12),
          counts.when(
            loading: () => const AppCard(child: LinearProgressIndicator()),
            error: (e, _) => AppCard(child: ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(ownerCountsProvider))),
            data: (c) => AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الأرقام دلوقتي', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  _row('حسابات مستنية موافقتك', c['pending'] ?? 0, AppColors.warn),
                  _row('طلاب', c['students'] ?? 0, AppColors.ink),
                  _row('معلمون', c['teachers'] ?? 0, AppColors.ink),
                  _row('تذاكر دعم مفتوحة', c['tickets'] ?? 0, AppColors.warn),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              final ok = await launchUrl(Uri.parse(kOwnerDashboardUrl), mode: LaunchMode.externalApplication);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('مش قادر أفتح المتصفح. افتح اللوحة من برّه.')),
                );
              }
            },
            icon: const Icon(Icons.open_in_browser),
            label: const Text('افتح لوحة المالك'),
          ),
          const SizedBox(height: 8),
          SelectableText(kOwnerDashboardUrl,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
              textDirection: TextDirection.ltr),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => ref.invalidate(ownerCountsProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('تحديث الأرقام'),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, int value, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
            Text('$value', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color)),
          ],
        ),
      );
}
