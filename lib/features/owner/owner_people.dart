import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';
import 'owner_ui.dart';

/// الناس: who is on the platform and where their account stands. Read-only;
/// changing an account's state is the approvals queue's job, and the database
/// only lets an admin do it there.
class OwnerPeopleTab extends ConsumerWidget {
  const OwnerPeopleTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(ownerPeopleProvider);
    final data = rows.valueOrNull ?? const <Map<String, dynamic>>[];
    final students = data.where((r) => r['role'] == 'student').length;
    final teachers = data.where((r) => r['role'] == 'teacher').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('الناس', subtitle: 'آخر ٢٠٠ حساب سجّلوا، الأحدث الأول. للعرض فقط.'),
        if (data.isNotEmpty)
          OwnerStatsGrid(
            children: [
              OwnerStat(label: 'طلاب', value: fmtInt(students)),
              OwnerStat(label: 'معلمون', value: fmtInt(teachers)),
              OwnerStat(label: 'الإجمالي', value: fmtInt(data.length)),
            ],
          ),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerPeopleProvider),
            empty: 'مفيش حسابات لسه.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerPeopleProvider),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final r = list[i];
                  final role = r['role'] as String?;
                  final status = r['status'] as String?;
                  return AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${r['full_name'] ?? '—'}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${role == 'teacher' ? 'معلم' : role == 'admin' ? 'إدارة' : 'طالب'} • ${fmtDate(DateTime.parse(r['created_at'] as String))}',
                                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(label: statusLabel(status), tone: toneForStatus(status)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
