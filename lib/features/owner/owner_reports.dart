import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../reports/reports_repo.dart';
import 'owner_ui.dart';

/// البلاغات: reports a student filed about a teacher, or a teacher about a
/// student. Nothing here punishes anyone automatically; the owner reads it,
/// writes a note, and closes it.
class OwnerReportsTab extends ConsumerStatefulWidget {
  const OwnerReportsTab({super.key});

  @override
  ConsumerState<OwnerReportsTab> createState() => _OwnerReportsTabState();
}

class _OwnerReportsTabState extends ConsumerState<OwnerReportsTab> {
  String _filter = 'open';
  String? _busy;

  Future<void> _review(Map<String, dynamic> row, String status) async {
    final note = await askReason(
      context,
      status == 'closed' ? 'إغلاق البلاغ' : 'تمت المراجعة',
    );
    if (note == null || !mounted) return;
    setState(() => _busy = row['id'] as String);
    try {
      await ref.read(reportsRepoProvider).review(
            reportId: row['id'] as String,
            status: status,
            note: note.trim().isEmpty ? null : note.trim(),
          );
      ref.invalidate(ownerReportsProvider(_filter));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(status == 'closed' ? 'تم إغلاق البلاغ.' : 'تم تسجيل المراجعة.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل: ${friendlyError(e)}')));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(ownerReportsProvider(_filter));
    final data = rows.valueOrNull ?? const <Map<String, dynamic>>[];
    final aboutTeachers = data.where((r) => r['subject_role'] == 'teacher').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('البلاغات',
            subtitle: 'بلاغات الطلاب عن المعلمين، وبلاغات المعلمين عن الطلاب. تقرأ، تكتب ملاحظتك، وتغلق.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              for (final entry in const {
                'open': 'مفتوح',
                'reviewed': 'تمت المراجعة',
                'closed': 'مغلق',
                'all': 'الكل',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter == entry.key,
                  onSelected: (_) => setState(() => _filter = entry.key),
                ),
            ],
          ),
        ),
        if (data.isNotEmpty)
          OwnerStatsGrid(
            children: [
              OwnerStat(label: 'في القائمة', value: fmtInt(data.length)),
              OwnerStat(label: 'عن معلمين', value: fmtInt(aboutTeachers), tone: AppColors.warn),
              OwnerStat(label: 'عن طلاب', value: fmtInt(data.length - aboutTeachers)),
            ],
          ),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerReportsProvider(_filter)),
            empty: _filter == 'open' ? 'مفيش بلاغات مفتوحة. تمام.' : 'مفيش بلاغات في القائمة دي.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerReportsProvider(_filter)),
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

  Widget _card(Map<String, dynamic> r) {
    final busy = _busy == r['id'];
    final status = '${r['status']}';
    final aboutTeacher = r['subject_role'] == 'teacher';
    final tone = switch (status) {
      'open' => ChipTone.warn,
      'reviewed' => ChipTone.info,
      _ => ChipTone.neutral,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['reporter_name']} → ${r['subject_name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: reportStatuses[status] ?? status, tone: tone),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusChip(
                label: reportKinds[r['kind']] ?? '${r['kind']}',
                tone: aboutTeacher ? ChipTone.danger : ChipTone.info,
              ),
              StatusChip(
                label: aboutTeacher ? 'بلاغ عن معلم' : 'بلاغ عن طالب',
                tone: ChipTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('${r['details']}', style: const TextStyle(fontSize: 13.5, height: 1.6)),
          const SizedBox(height: 6),
          Text(
            'من ${r['reporter_role'] == 'teacher' ? 'معلم' : 'طالب'} • '
            '${fmtDateTime(DateTime.parse(r['created_at'] as String))}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          if (r['owner_note'] != null && '${r['owner_note']}'.trim().isNotEmpty) ...[
            const Divider(height: 16),
            Text('ملاحظتك: ${r['owner_note']}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ],
          if (status != 'closed')
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => _review(r, 'reviewed'),
                    child: const Text('تمت المراجعة'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => _review(r, 'closed'),
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
