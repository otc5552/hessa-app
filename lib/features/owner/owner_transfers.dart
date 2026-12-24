import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';
import 'owner_ui.dart';

/// Student transfers waiting for the owner. Approving calls
/// review_student_transfer, which books the seat through reserve_seat; if the
/// group filled up in the meantime the call fails and the transfer stays here.
class OwnerTransfersTab extends ConsumerStatefulWidget {
  const OwnerTransfersTab({super.key});

  @override
  ConsumerState<OwnerTransfersTab> createState() => _OwnerTransfersTabState();
}

class _OwnerTransfersTabState extends ConsumerState<OwnerTransfersTab> {
  String _filter = 'submitted';
  String? _busy;

  Future<void> _decide(Map<String, dynamic> row, String decision) async {
    if (decision == 'approve') {
      final ok = await confirmAction(
        context,
        title: 'اعتماد تحويل طالب',
        message:
            'هيتأكد مقعد ${row['student_name']} في «${row['group_title']}» بمبلغ ${egp(row['amount_egp'] as num?)}. '
            'لو المجموعة اكتملت، الاعتماد هيفشل والمقعد مش هيتأكد.',
        confirmLabel: 'اعتماد وتأكيد المقعد',
      );
      if (!ok || !mounted) return;
      await _run(row, decision, null);
      return;
    }
    final reason = await askReason(context, 'رفض تحويل الطالب');
    if (reason == null || !mounted) return;
    await _run(row, decision, reason);
  }

  Future<void> _run(Map<String, dynamic> row, String decision, String? reason) async {
    setState(() => _busy = row['id'] as String);
    try {
      await ref.read(ownerRepoProvider).reviewStudentTransfer(
            transferId: row['id'] as String,
            decision: decision,
            reason: reason,
          );
      ref.invalidate(ownerTransfersProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(decision == 'approve' ? 'تم اعتماد التحويل وتأكيد المقعد.' : 'تم تسجيل الرفض.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشل: ${friendlyError(e)}')));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(ownerTransfersProvider(_filter));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('تحويلات الطلاب',
            subtitle: 'الطالب بيحوّل على حساب المنصة ويرفع صورة التحويل. الاعتماد هو اللي بيفتح المقعد.'),
        OwnerFilters(
          value: _filter,
          onChanged: (v) => setState(() => _filter = v),
          options: const [
            ('submitted', 'بانتظار المراجعة'),
            ('approved', 'معتمد'),
            ('rejected', 'مرفوض'),
            ('all', 'الكل'),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerTransfersProvider),
            empty: 'مفيش تحويلات في الحالة دي.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerTransfersProvider),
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
    final status = r['status'] as String?;
    final pending = status == 'submitted';
    final busy = _busy == r['id'];
    final shot = r['screenshot_path'] as String?;
    // The name the student typed on the transfer, beside the one on his
    // account. A different name is not an error - a family member's wallet is
    // a real case - so both are shown rather than one being hidden.
    final typedName = (r['sender_name'] as String?)?.trim() ?? '';
    final registered = (r['student_name'] as String?)?.trim() ?? '';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['student_name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: statusLabel(status), tone: toneForStatus(status)),
            ],
          ),
          const SizedBox(height: 6),
          Text('${r['group_title']}',
              style: const TextStyle(fontSize: 13, color: AppColors.ink)),
          const SizedBox(height: 4),
          Text('${egp(r['amount_egp'] as num?)} • من ${r['sender_number']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          Text('الاسم على التحويل: ${typedName.isEmpty ? '—' : typedName}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          if (typedName.isNotEmpty && registered.isNotEmpty && typedName != registered)
            Text('الاسم المسجل في الحساب: $registered',
                style: const TextStyle(fontSize: 12.5, color: AppColors.warn)),
          Text(
            'التحويل: ${r['transfer_date'] ?? '—'} • وصل ${fmtDateTime(DateTime.parse(r['created_at'] as String))}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          if (r['decision_reason'] != null) ...[
            const SizedBox(height: 4),
            Text('السبب: ${r['decision_reason']}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (shot != null)
                OutlinedButton.icon(
                  onPressed: () => openOwnerFile(
                    context,
                    ref,
                    bucket: OwnerRepo.receiptsBucket,
                    path: shot,
                    label: 'صورة التحويل',
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('الصورة'),
                ),
              if (pending) ...[
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: busy ? null : () => _decide(r, 'approve'),
                  child: const Text('اعتماد'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    minimumSize: const Size(88, 44),
                  ),
                  onPressed: busy ? null : () => _decide(r, 'reject'),
                  child: const Text('رفض'),
                ),
              ],
            ],
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }
}
