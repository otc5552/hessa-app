import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../auth/auth_repo.dart';
import '../teacher/teacher_tier.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    final user = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          profile.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (p) => AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: const Color(0xFFE7F0EE),
                        child: Text(
                          (p?['full_name'] as String? ?? '؟').characters.first,
                          style: const TextStyle(
                              color: AppColors.primary, fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p?['full_name'] as String? ?? '',
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                            Text(user?.email ?? '',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      StatusChip(
                        label: statusLabel(p?['status'] as String?),
                        tone: toneForStatus(p?['status'] as String?),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Text('نوع الحساب: ${p?['role'] == 'teacher' ? S.roleTeacher : S.roleStudent}',
                      style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ),
          if (profile.valueOrNull?['role'] == 'teacher') ...[
            const _TierCard(),
            const SizedBox(height: 8),
            const _RatingCard(),
            const SizedBox(height: 8),
          ],
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_none),
                  title: const Text('الإشعارات'),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/notifications'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: const Text('المحادثات'),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/chats'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.support_agent),
                  title: const Text('المساعدة والدعم'),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/support'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('بلاغ عن مشكلة'),
                  subtitle: const Text('عن معلم أو طالب اتعاملت معاه'),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => context.push('/report'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('عن التطبيق', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                // Only what is true under the current rule: no fee number (the
                // 40 is undecided) and no seat maximum (it differs by stage).
                const Text(
                  'حِصّة بتجمع الطلاب في مجموعات صغيرة في مادة واحدة مع معلم معتمد. '
                  'عشان تحجز مقعدك بتحوّل سعر المقعد لمرحلتك على محفظة المنصة، '
                  'وترفع صورة التحويل، والمقعد بيتأكد بعد ما المنصة تراجع التحويل.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () async {
              await ref.read(authRepoProvider).signOut();
              if (context.mounted) context.go('/role');
            },
            icon: const Icon(Icons.logout),
            label: const Text(S.logout),
          ),
        ],
      ),
    );
  }
}

/// Two numbers that mean different things, side by side so nobody confuses
/// them: the platform rating, which the system derives from how many lessons
/// the teacher has actually taught, and the students' rating, which is the
/// average of what students chose to give.
class _RatingCard extends ConsumerWidget {
  const _RatingCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(myDirectoryRowProvider);
    return row.when(
      loading: () => const AppCard(child: LinearProgressIndicator()),
      error: (e, _) => const SizedBox.shrink(),
      data: (r) {
        final platform = (r?['platform_rating'] ?? 0) as num;
        final lessons = (r?['lessons_completed'] ?? 0) as num;
        final students = (r?['rating_avg'] ?? 0) as num;
        final count = (r?['rating_count'] ?? 0) as num;
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.star_outline, size: 20, color: AppColors.primary),
                  SizedBox(width: 8),
                  Text('تقييماتك', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 10),
              _RatingLine(
                icon: Icons.verified_outlined,
                color: AppColors.primary,
                label: 'تقييم المنصة',
                value: platform.toStringAsFixed(1),
                note: 'البرنامج بيحسبه من عدد حصصك: ${fmtInt(lessons)} حصة',
                stars: platform.toDouble(),
              ),
              const Divider(height: 18),
              _RatingLine(
                icon: Icons.star,
                color: const Color(0xFFE0A200),
                label: 'تقييم الطلاب',
                value: count == 0 ? '—' : students.toStringAsFixed(1),
                note: count == 0 ? 'لسه مفيش طالب قيّمك' : 'من ${fmtInt(count)} تقييم',
                stars: count == 0 ? null : students.toDouble(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RatingLine extends StatelessWidget {
  const _RatingLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.note,
    this.stars,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String note;
  final double? stars;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 8),
                  Text(value,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
                  if (stars != null) ...[
                    const SizedBox(width: 6),
                    for (var i = 1; i <= 5; i++)
                      Icon(i <= stars!.round() ? Icons.star : Icons.star_border,
                          size: 13, color: const Color(0xFFE0A200)),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(note, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Where the teacher stands, and how many lessons are left before the next
/// step. Counted from sessions that ended; the numbers come from the platform
/// settings, so this card changes when the owner changes them.
class _TierCard extends ConsumerWidget {
  const _TierCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = ref.watch(teacherTierProvider);
    return tier.when(
      loading: () => const AppCard(child: LinearProgressIndicator()),
      error: (e, _) => AppCard(child: ErrorView(message: friendlyError(e))),
      data: (t) {
        if (t == null) return const SizedBox.shrink();
        final next = t.nextMin;
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.military_tech_outlined, size: 20, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Text('درجتك', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  StatusChip(label: t.label, tone: ChipTone.info),
                ],
              ),
              const SizedBox(height: 8),
              Text('${fmtInt(t.lessons)} درس خلصته', style: const TextStyle(fontSize: 13)),
              if (next != null) ...[
                const SizedBox(height: 4),
                Text(
                  'فاضل ${fmtInt(next - t.lessons)} درس للدرجة اللي بعدها.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('وصلت لأعلى درجة.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ),
            ],
          ),
        );
      },
    );
  }
}
