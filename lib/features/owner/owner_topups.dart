import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';
import 'owner_ui.dart';

/// اعتماد الشحن: the only place a teacher's transfer becomes balance. The
/// amount is shown again in the confirmation, because a wrong tap here adds
/// money to someone's wallet.
class OwnerTopupsTab extends ConsumerStatefulWidget {
  const OwnerTopupsTab({super.key});

  @override
  ConsumerState<OwnerTopupsTab> createState() => _OwnerTopupsTabState();
}

class _OwnerTopupsTabState extends ConsumerState<OwnerTopupsTab> {
  String _filter = 'submitted';
  String? _busy;

  Future<void> _approve(Map<String, dynamic> row) async {
    final amount = row['amount_egp'] as num?;
    final ok = await confirmAction(
      context,
      title: 'اعتماد الشحن',
      message:
          'هيتضاف ${egp(amount)} لرصيد ${row['teacher_name']} مرة واحدة، واسمك بيتسجل في السجل. متأكد؟',
      confirmLabel: 'اعتماد وإضافة الرصيد',
    );
    if (!ok || !mounted) return;
    await _run(row, () async {
      await ref.read(ownerRepoProvider).reviewTopup(
            topupId: row['id'] as String,
            decision: 'approve',
            approvedAmount: amount,
          );
      _toast('تم اعتماد الشحن وإضافة الرصيد.');
    });
  }

  Future<void> _reject(Map<String, dynamic> row) async {
    final reason = await askReason(context, 'رفض طلب الشحن');
    if (reason == null || !mounted) return;
    await _run(row, () async {
      await ref.read(ownerRepoProvider).reviewTopup(
            topupId: row['id'] as String,
            decision: 'reject',
            reason: reason,
          );
      _toast('تم تسجيل الرفض.');
    });
  }

  Future<void> _run(Map<String, dynamic> row, Future<void> Function() action) async {
    setState(() => _busy = row['id'] as String);
    try {
      await action();
      ref.invalidate(ownerTopupsProvider);
    } catch (e) {
      _toast('فشل: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(ownerTopupsProvider(_filter));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('طلبات شحن الرصيد',
            subtitle: 'اعتماد الطلب يضيف الرصيد مرة واحدة فقط. راجع الإيصال قبل الاعتماد.'),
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
            onRetry: () => ref.invalidate(ownerTopupsProvider),
            empty: 'مفيش طلبات في الحالة دي.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerTopupsProvider),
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
    final receipt = r['receipt_path'] as String?;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['teacher_name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: statusLabel(status), tone: toneForStatus(status)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${egp(r['amount_egp'] as num?)} • ${r['topup_number'] ?? '—'}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'من ${r['payer_provider'] ?? '—'} ${r['payer_account_number'] ?? ''}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          Text(
            'التحويل: ${r['transfer_date'] ?? '—'} • أُرسل ${fmtDateTime(DateTime.parse(r['submitted_at'] as String))}',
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
              if (receipt != null)
                OutlinedButton.icon(
                  onPressed: () => openOwnerFile(
                    context,
                    ref,
                    bucket: OwnerRepo.receiptsBucket,
                    path: receipt,
                    label: 'إيصال التحويل',
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('الإيصال'),
                ),
              if (pending) ...[
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: busy ? null : () => _approve(r),
                  child: const Text('اعتماد'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    minimumSize: const Size(88, 44),
                  ),
                  onPressed: busy ? null : () => _reject(r),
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
