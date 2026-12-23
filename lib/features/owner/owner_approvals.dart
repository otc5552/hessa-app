import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../teacher/documents_screen.dart' show docBucket, docKinds, isVideoDoc;
import 'owner_repo.dart';
import 'owner_ui.dart';

/// الاعتمادات: every new account waits here. A teacher cannot be approved
/// until the five documents are in, the ID has not expired, and a wallet is
/// waiting for review — the same three conditions the database enforces.
class OwnerApprovalsTab extends ConsumerStatefulWidget {
  const OwnerApprovalsTab({super.key});

  @override
  ConsumerState<OwnerApprovalsTab> createState() => _OwnerApprovalsTabState();
}

class _OwnerApprovalsTabState extends ConsumerState<OwnerApprovalsTab> {
  String? _openId;
  String? _busy;

  Future<void> _approve(Map<String, dynamic> row) async {
    final isTeacher = row['role'] == 'teacher';
    final ok = await confirmAction(
      context,
      title: isTeacher ? 'اعتماد معلم' : 'اعتماد حساب',
      message: isTeacher
          ? 'هيتم اعتماد ${row['full_name']} كمعلم، ويقدر يفتح مجموعات وينشر. متأكد؟'
          : 'هيتم اعتماد حساب ${row['full_name']}، ويقدر يحجز. متأكد؟',
      confirmLabel: 'اعتماد',
    );
    if (!ok || !mounted) return;
    await _run(row, () async {
      final repo = ref.read(ownerRepoProvider);
      if (isTeacher) {
        await repo.reviewTeacher(row['id'] as String, 'approve');
      }
      await repo.reviewAccount(row['id'] as String, 'approve');
      _toast('تم اعتماد الحساب.');
      _openId = null;
    });
  }

  Future<void> _decide(Map<String, dynamic> row, String decision) async {
    final reason = await askReason(
      context,
      decision == 'suspend' ? 'إيقاف الحساب' : 'رفض الحساب',
    );
    if (reason == null || !mounted) return;
    await _run(row, () async {
      final repo = ref.read(ownerRepoProvider);
      if (row['role'] == 'teacher') {
        await repo.reviewTeacher(row['id'] as String, decision, reason: reason);
      }
      await repo.reviewAccount(row['id'] as String, decision, reason: reason);
      _toast(decision == 'suspend' ? 'تم إيقاف الحساب.' : 'تم رفض الحساب.');
      _openId = null;
    });
  }

  Future<void> _decideWallet(String walletId, String decision) async {
    final ok = await confirmAction(
      context,
      title: decision == 'approve' ? 'اعتماد وسيلة الاستلام' : 'رفض وسيلة الاستلام',
      message: decision == 'approve'
          ? 'بعد الاعتماد الطالب هيشوف بيانات المحفظة ويحوّل عليها. متأكد إن البيانات صح؟'
          : 'هيتم رفض وسيلة الاستلام، والمعلم لازم يرفع غيرها.',
      confirmLabel: decision == 'approve' ? 'اعتماد' : 'رفض',
      danger: decision != 'approve',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(ownerRepoProvider).reviewWallet(walletId, decision);
      ref.invalidate(ownerApprovalsProvider);
      _toast(decision == 'approve' ? 'تم اعتماد وسيلة الاستلام.' : 'تم رفض وسيلة الاستلام.');
    } catch (e) {
      _toast('فشل: ${friendlyError(e)}');
    }
  }

  Future<void> _run(Map<String, dynamic> row, Future<void> Function() action) async {
    setState(() => _busy = row['id'] as String);
    try {
      await action();
      ref.invalidate(ownerApprovalsProvider);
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
    final rows = ref.watch(ownerApprovalsProvider);
    final data = rows.valueOrNull ?? const <Map<String, dynamic>>[];
    final teachers = data.where((r) => r['role'] == 'teacher').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('الاعتمادات',
            subtitle: 'كل حساب جديد بيستنى موافقتك. المعلم مايترفعش غير لما أوراقه تكتمل وبطاقته تكون سارية.'),
        if (data.isNotEmpty)
          OwnerStatsGrid(
            children: [
              OwnerStat(label: 'مستني الموافقة', value: fmtInt(data.length), tone: AppColors.warn),
              OwnerStat(label: 'معلمون', value: fmtInt(teachers)),
              OwnerStat(label: 'طلاب', value: fmtInt(data.length - teachers)),
            ],
          ),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerApprovalsProvider),
            empty: 'مفيش حسابات مستنية. كله متعامل.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerApprovalsProvider),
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
    final id = r['id'] as String;
    final open = _openId == id;
    final busy = _busy == id;
    final isTeacher = r['role'] == 'teacher';
    final docs = List<Map<String, dynamic>>.from((r['docs'] ?? const []) as List);
    final missing = List<String>.from((r['missing'] ?? const []) as List);
    final wallet = r['wallet'] as Map<String, dynamic>?;
    final teacher = r['teacher'] as Map<String, dynamic>?;

    final expired = docs.any((d) {
      if (!'${d['document_type']}'.startsWith('national_id')) return false;
      final raw = d['national_id_expiry'];
      if (raw == null) return true;
      return DateTime.parse('$raw').isBefore(DateTime.now());
    });
    final canApprove = !isTeacher || (missing.isEmpty && !expired && wallet != null);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r['full_name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(label: isTeacher ? 'معلم' : 'طالب', tone: isTeacher ? ChipTone.info : ChipTone.neutral),
            ],
          ),
          const SizedBox(height: 4),
          Text('${r['phone'] ?? '—'} • ${r['email'] ?? '—'}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          Text('سجّل ${fmtDateTime(DateTime.parse(r['created_at'] as String))}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _openId = open ? null : id),
              child: Text(open ? 'إغلاق' : 'مراجعة'),
            ),
          ),
          if (open) ...[
            const Divider(height: 12),
            if (isTeacher) ...[
              Text(
                'المؤهل: ${teacher?['qualification'] ?? '—'} • خبرة ${teacher?['years_experience'] ?? 0} سنة',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              _walletLine(wallet),
              const SizedBox(height: 10),
              for (final kind in docKinds.keys)
                _DocRow(
                  label: docKinds[kind]!,
                  path: _pathOf(docs, kind),
                  expiry: kind.startsWith('national_id') ? _expiryOf(docs, kind) : null,
                  isVideo: isVideoDoc(kind),
                  durationSeconds: _intOf(docs, kind, 'duration_seconds'),
                  byteSize: _intOf(docs, kind, 'byte_size'),
                ),
              if (missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'ناقص: ${missing.map((m) => docKinds[m] ?? m).join('، ')}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
                  ),
                ),
              if (expired)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('البطاقة منتهية أو تاريخها مش متسجل — الاعتماد مقفول.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.danger)),
                ),
            ] else
              const Text('طالب: مفيش أوراق مطلوبة. الاعتماد بيفتح له الحجز.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: canApprove ? AppColors.success : const Color(0xFFBFC7C2),
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: canApprove && !busy ? () => _approve(r) : null,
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
                TextButton(
                  onPressed: busy ? null : () => _decide(r, 'suspend'),
                  child: const Text('إيقاف'),
                ),
              ],
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(),
              ),
          ],
        ],
      ),
    );
  }

  Widget _walletLine(Map<String, dynamic>? wallet) {
    if (wallet == null) {
      return const Text('محفظة الاستلام: مش موجودة',
          style: TextStyle(fontSize: 12.5, color: AppColors.danger));
    }
    final status = wallet['status'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'محفظة الاستلام: ${wallet['provider']} ${wallet['account_number']} (${statusLabel(status)})',
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        if (status == 'pending')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(120, 40),
                  ),
                  onPressed: () => _decideWallet(wallet['id'] as String, 'approve'),
                  child: const Text('اعتماد المحفظة'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  onPressed: () => _decideWallet(wallet['id'] as String, 'reject'),
                  child: const Text('رفض المحفظة'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String? _pathOf(List<Map<String, dynamic>> docs, String kind) {
    for (final d in docs) {
      if (d['document_type'] == kind) return d['storage_path'] as String?;
    }
    return null;
  }

  String? _expiryOf(List<Map<String, dynamic>> docs, String kind) {
    for (final d in docs) {
      if (d['document_type'] == kind) return d['national_id_expiry'] as String?;
    }
    return null;
  }

  int? _intOf(List<Map<String, dynamic>> docs, String kind, String field) {
    for (final d in docs) {
      if (d['document_type'] == kind) return d[field] as int?;
    }
    return null;
  }
}

class _DocRow extends ConsumerWidget {
  const _DocRow({
    required this.label,
    required this.path,
    this.expiry,
    this.isVideo = false,
    this.durationSeconds,
    this.byteSize,
  });

  final String label;
  final String? path;
  final String? expiry;
  final bool isVideo;
  final int? durationSeconds;
  final int? byteSize;

  String _meta() {
    if (!isVideo) return '';
    final parts = <String>[
      if (durationSeconds != null)
        'المدة ${durationSeconds! ~/ 60}:${(durationSeconds! % 60).toString().padLeft(2, '0')}',
      if (byteSize != null) '${(byteSize! / (1024 * 1024)).toStringAsFixed(1)} ميجا',
    ];
    return parts.isEmpty ? '' : ' • ${parts.join(' • ')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploaded = path != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            uploaded ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 17,
            color: uploaded ? AppColors.success : AppColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${expiry == null ? label : '$label • تنتهي $expiry'}${_meta()}',
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          if (uploaded)
            TextButton(
              onPressed: () => openOwnerFile(
                context,
                ref,
                bucket: docBucket,
                path: path!,
                label: label,
                isVideo: isVideo,
              ),
              child: Text(isVideo ? 'شاهد' : 'عرض'),
            ),
        ],
      ),
    );
  }
}
