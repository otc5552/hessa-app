import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../auth/auth_repo.dart';

/// What a new account sees until the owner approves it. It says where the
/// account stands and what happens next, and it can check again.
class PendingScreen extends ConsumerWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    final status = profile.valueOrNull?['status'] as String? ?? 'pending';
    final rejected = status == 'rejected' || status == 'suspended';

    return Scaffold(
      appBar: AppBar(
        title: const Text(S.appName),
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
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        children: [
          Icon(rejected ? Icons.block : Icons.hourglass_top,
              size: 56, color: rejected ? AppColors.danger : AppColors.warn),
          const SizedBox(height: 16),
          Text(
            rejected ? 'حسابك موقوف' : 'حسابك مستني موافقة الإدارة',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(
            rejected
                ? 'مش قادر تستخدم التطبيق بالحساب ده. كلّم الدعم لو فيه حاجة ناقصة.'
                : 'كل حساب جديد بيمر على مراجعة سريعة قبل ما يشتغل. مش هتقدر تحجز أو تنشر أو تبعت رسائل قبل الموافقة.',
            style: const TextStyle(fontSize: 14, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 18),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('حالة الحساب', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatusChip(
                      label: statusLabel(status),
                      tone: toneForStatus(status),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status == 'pending' ? 'بنراجع بياناتك' : 'اتواصل مع الدعم',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => ref.invalidate(myProfileProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('تحقق من الحالة'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.push('/support'),
            child: const Text('محتاج مساعدة؟ كلّم الدعم'),
          ),
        ],
      ),
    );
  }
}
