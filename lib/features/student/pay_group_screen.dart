import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'student_screens.dart' show groupDetailsProvider, seatPrice;

/// The platform's own receiving account. There is no such number in the
/// platform settings; the row lives in `platform_receiving_accounts` and the
/// app reads it, so changing it in the dashboard changes it here.
final receivingAccountProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('platform_receiving_accounts')
      .select('provider, account_type, account_number, account_holder_name, instructions_ar')
      .eq('is_active', true)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

/// The student's latest proof for one group, so the screen can show "under
/// review" or the rejection instead of letting them send it twice.
final myTransferForGroupProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((ref, groupId) async {
  final db = ref.watch(supabaseProvider);
  final me = db.auth.currentUser?.id;
  if (me == null) return null;
  final rows = await db
      .from('student_transfers')
      .select('id, amount_egp, sender_number, status, decision_reason, created_at')
      .eq('student_id', me)
      .eq('group_id', groupId)
      .order('created_at', ascending: false)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

/// Student pays the platform, the owner approves, and the approval creates the
/// seat. Nothing on this screen books anything; that is the whole point.
class PayGroupScreen extends ConsumerStatefulWidget {
  const PayGroupScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<PayGroupScreen> createState() => _PayGroupScreenState();
}

class _PayGroupScreenState extends ConsumerState<PayGroupScreen> {
  final _amount = TextEditingController();
  final _sender = TextEditingController();
  final _senderName = TextEditingController();
  bool _nameTouched = false;
  XFile? _shot;
  bool _busy = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _amount.dispose();
    _sender.dispose();
    _senderName.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked != null) setState(() => _shot = picked);
  }

  Future<void> _submit() async {
    final senderName = _senderName.text.trim();
    // First, because it is the one the owner matches the transfer against.
    if (senderName.isEmpty) {
      setState(() => _error = 'اكتب اسمك زي ما سجلت دخولك في التطبيق.');
      return;
    }
    final amount = num.tryParse(_amount.text.trim());
    final sender = _sender.text.trim();
    if (amount == null || amount <= 0) {
      setState(() => _error = 'اكتب المبلغ اللي حوّلته.');
      return;
    }
    if (sender.length < 8) {
      setState(() => _error = 'اكتب الرقم اللي حوّلت منه.');
      return;
    }
    if (_shot == null) {
      setState(() => _error = 'ارفع صورة رسالة التحويل.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = ref.read(supabaseProvider);
      final me = db.auth.currentUser!.id;
      final bytes = Uint8List.fromList(await _shot!.readAsBytes());
      final ext = _shot!.name.contains('.') ? _shot!.name.split('.').last.toLowerCase() : 'jpg';
      // Same shape the teacher receipt upload uses (first folder is the user's
      // own id), because the bucket's write policy keys off that folder.
      final path = '$me/transfer-${DateTime.now().millisecondsSinceEpoch}.$ext';
      await db.storage.from('receipts').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: false,
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      await db.from('student_transfers').insert({
        'student_id': me,
        'group_id': widget.groupId,
        'amount_egp': amount,
        'sender_number': sender,
        'sender_name': senderName,
        'transfer_date': DateTime.now().toIso8601String().substring(0, 10),
        'screenshot_path': path,
      });
      ref.invalidate(myTransferForGroupProvider(widget.groupId));
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(groupDetailsProvider(widget.groupId));
    final account = ref.watch(receivingAccountProvider);
    final accountNow = account.valueOrNull;
    final mine = ref.watch(myTransferForGroupProvider(widget.groupId));
    // One source for the money: the seat price of the group's stage, which is
    // what the platform charges. The card, the amount field and the line under
    // the account number all read it, so they cannot disagree.
    final groupNow = (group.valueOrNull?['group'] as Map?)?.cast<String, dynamic>();
    final priceNow = seatPrice(groupNow);
    final stageName = ((groupNow?['educational_stages'] as Map?)?['name_ar']) as String?;
    // The name is prefilled with the one on the account, and the student can
    // change it (a family member's wallet is a real case) - so it is filled
    // once and never re-filled over what he typed.
    final registeredName = ref.watch(myProfileProvider).valueOrNull?['full_name'] as String?;
    if (!_nameTouched && _senderName.text.isEmpty && (registeredName?.isNotEmpty ?? false)) {
      _senderName.text = registeredName!;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('الدفع والتحويل')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          group.when(
            loading: () => const AppCard(child: LinearProgressIndicator()),
            error: (e, _) => AppCard(child: ErrorView(message: friendlyError(e))),
            data: (d) {
              // groupDetailsProvider answers {group, booking, target}. Reading
              // the price off the top level gave every pay screen an empty
              // title and "سعر المقعد: 0 ج.م", and left the amount field blank
              // on a screen whose whole job is telling the student how much to
              // transfer.
              final g = groupNow;
              if (_amount.text.isEmpty && priceNow > 0) {
                _amount.text = priceNow.toStringAsFixed(0);
              }
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${g?['title'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 6),
                    Text('سعر المقعد: ${egp(priceNow)}',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              );
            },
          ),
          account.when(
            loading: () => const AppCard(child: LinearProgressIndicator()),
            error: (e, _) => AppCard(child: ErrorView(message: friendlyError(e))),
            data: (a) {
              if (a == null) {
                return const AppCard(
                  child: Text('مفيش حساب استلام مضبوط للمنصة. كلّم الدعم.',
                      style: TextStyle(color: AppColors.danger)),
                );
              }
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('حوّل على الرقم ده', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    SelectableText('${a['account_number']}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${a['account_holder_name'] ?? ''} • ${a['provider'] ?? ''}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    const SizedBox(height: 8),
                    // This line used to be the row's own instructions_ar, which
                    // was written for teachers buying credit ("حوّل ٤٠ جنيه لكل
                    // مجموعة") and was shown to a student whose seat costs 120.
                    // The number now comes from the group itself - the same
                    // value the amount field is filled with - so the words and
                    // the amount cannot disagree.
                    Text(
                      priceNow <= 0
                          ? 'حوّل سعر مقعدك على الرقم ده، وبعدها اكتب الرقم اللي حوّلت منه وارفع صورة التحويل.'
                          : 'عشان تحجز مقعدك حوّل ${egp(priceNow)} على الرقم ده'
                              '${stageName == null ? '' : ' (سعر مقعد مرحلة $stageName)'}، '
                              'وبعدها اكتب الرقم اللي حوّلت منه وارفع صورة التحويل.',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
                    ),
                  ],
                ),
              );
            },
          ),
          mine.when(
            loading: () => const SizedBox.shrink(),
            error: (e, _) => const SizedBox.shrink(),
            data: (t) {
              if (t == null) return const SizedBox.shrink();
              final status = t['status'] as String?;
              if (status == 'submitted') {
                return const AppCard(
                  child: Row(
                    children: [
                      Icon(Icons.hourglass_top, color: AppColors.warn),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('تحويلك وصل وبانتظار مراجعة الإدارة. المقعد بيتأكد بعد الموافقة.',
                            style: TextStyle(fontSize: 13, height: 1.6)),
                      ),
                    ],
                  ),
                );
              }
              if (status == 'approved') {
                return const AppCard(
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, color: AppColors.success),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('تم اعتماد تحويلك والمقعد اتأكد.',
                            style: TextStyle(fontSize: 13, height: 1.6)),
                      ),
                    ],
                  ),
                );
              }
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.cancel, color: AppColors.danger),
                        SizedBox(width: 10),
                        Text('التحويل اترفض', style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    if (t['decision_reason'] != null) ...[
                      const SizedBox(height: 6),
                      Text('السبب: ${t['decision_reason']}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
                    ],
                    const SizedBox(height: 4),
                    const Text('مكانك محفوظ. ابعت تحويل صح تاني.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  ],
                ),
              );
            },
          ),
          if (_sent)
            const AppCard(
              child: Text('وصل الطلب. المقعد بيتأكد لما الإدارة تراجع التحويل.',
                  style: TextStyle(fontSize: 13, height: 1.6)),
            )
          else ...[
            const SizedBox(height: 4),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('بيانات التحويل', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  // The account number written out in the box the student reads
                  // while the wallet app is open - not a pointer to another
                  // screen. Read-only, so it cannot be edited into a wrong one.
                  if (accountNow != null) ...[
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'رقم حساب المنصة اللي بتحوّل عليه',
                        helperText: 'نفس الرقم اللي فوق، للنسخ.',
                      ),
                      child: SelectableText('${accountNow['account_number']}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'المبلغ اللي حوّلته (جنيه)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _sender,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.left,
                    decoration: const InputDecoration(labelText: 'الرقم اللي حوّلت منه'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _senderName,
                    onChanged: (_) => _nameTouched = true,
                    decoration: const InputDecoration(
                      labelText: 'اكتب اسمك زي ما سجلت دخولك في التطبيق',
                      helperText: 'عشان الإدارة تربط التحويل بحسابك من غير لبس.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(_shot == null ? 'صورة رسالة التحويل' : 'الصورة اتاختارت — غيّرها'),
                  ),
                  const SizedBox(height: 6),
                  const Text('لازم الصورة تبان فيها رقم المُحوِّل والمبلغ.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              ErrorView(message: _error!),
            ],
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('تم التحويل'),
            ),
            const SizedBox(height: 10),
            const Text(
              'المقعد بيتأكد بعد ما الإدارة تراجع التحويل. لو البيانات مش مطابقة بيترفض وتبعت تاني.',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }
}
