import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';
import 'owner_ui.dart';

/// المجموعات والعمولات: read-only on purpose. The 40 EGP charge is taken by
/// the database when a group is published, and the only way to reverse one is
/// an admin decision recorded in the audit log, not a button in a phone app.
class OwnerGroupsTab extends ConsumerWidget {
  const OwnerGroupsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(ownerGroupsProvider);
    final data = rows.valueOrNull ?? const <Map<String, dynamic>>[];
    final collected = data.fold<num>(0, (sum, g) {
      final c = g['commission'] as Map<String, dynamic>?;
      if (c == null || c['status'] != 'collected') return sum;
      return sum + ((c['amount_egp'] as num?) ?? 0);
    });
    final without = data.where((g) => g['commission'] == null).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('المجموعات والعمولات',
            subtitle: '٤٠ ج.م لكل مجموعة، تُستهلك عند النشر ولا تُرد إلا بقرار إداري. الشاشة دي للعرض فقط.'),
        if (data.isNotEmpty)
          OwnerStatsGrid(
            children: [
              OwnerStat(label: 'مجموعات', value: fmtInt(data.length)),
              OwnerStat(label: 'عمولات محصلة', value: egp(collected), tone: AppColors.success),
              OwnerStat(label: 'بدون عمولة', value: fmtInt(without), tone: AppColors.warn),
            ],
          ),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerGroupsProvider),
            empty: 'مفيش مجموعات لسه.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerGroupsProvider),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: list.length,
                itemBuilder: (context, i) => _card(list[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> g) {
    final status = g['status'] as String?;
    final commission = g['commission'] as Map<String, dynamic>?;
    final seats = '${g['booked_seats'] ?? 0}/${g['max_students'] ?? 0}';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${g['title']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: statusLabel(status), tone: toneForStatus(status)),
            ],
          ),
          const SizedBox(height: 6),
          Text('المعلم: ${g['teacher_name']}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          Text('$seats مقعد • ${egp(g['student_price_egp'] as num?)} للطالب',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          Text('الموعد: ${fmtDateTime(DateTime.parse(g['starts_at'] as String))}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                commission == null ? Icons.remove_circle_outline : Icons.check_circle_outline,
                size: 17,
                color: commission == null ? AppColors.muted : AppColors.success,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  commission == null
                      ? 'بدون عمولة'
                      : 'عمولة ${egp(commission['amount_egp'] as num?)} • ${statusLabel(commission['status'] as String?)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: commission == null ? AppColors.muted : AppColors.success,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
