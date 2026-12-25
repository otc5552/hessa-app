import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/providers.dart';
import '../../core/brand.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../inbox/inbox_screens.dart';
import '../update/update_banner.dart';
import '../auth/auth_repo.dart';
import 'teacher_repo.dart';

final teacherRepoProvider = Provider<TeacherRepo>((ref) => TeacherRepo(ref.watch(supabaseProvider)));
final creditAccountProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(teacherRepoProvider).creditAccount();
});
final myGroupsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(teacherRepoProvider).myGroups();
});
final myTopupsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(teacherRepoProvider).myTopups();
});
final walletMethodsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(teacherRepoProvider).walletMethods();
});

class TeacherHomeScreen extends ConsumerWidget {
  const TeacherHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    final teacher = ref.watch(myTeacherProfileProvider);
    final credit = ref.watch(creditAccountProvider);
    final groups = ref.watch(myGroupsProvider);
    final settings = ref.watch(settingsProvider).valueOrNull ?? const <String, dynamic>{};
    // The charge per published group is a platform setting; the card prints it
    // instead of a literal 40, so changing the setting changes the words too.
    final charge = settingNumber(settings, 'group_charge_egp', 40);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: const [
            BrandMark(size: 30, radius: 8),
            SizedBox(width: 8),
            Text(S.appName),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => context.push('/chats'),
          ),
          const NotificationBell(),
          IconButton(
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: BrandBackground(
        scrim: 0.6,
        child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(creditAccountProvider);
          ref.invalidate(myGroupsProvider);
          ref.invalidate(myTeacherProfileProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const UpdateBanner(),
            profile.when(
              data: (p) => Text('أهلًا ${p?['full_name'] ?? ''}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
              loading: () => const SizedBox(height: 28),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 4),
            teacher.when(
              data: (t) {
                final status = t?['status'] as String? ?? 'draft';
                final approved = status == 'approved';
                return Row(
                  children: [
                    StatusChip(
                      label: approved ? S.accountActive : statusLabel(status),
                      tone: approved ? ChipTone.success : ChipTone.warn,
                    ),
                    const SizedBox(width: 8),
                    if (!approved)
                      const Expanded(
                        child: Text('مش هتقدر تنشر مجموعات قبل اعتماد الإدارة.',
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ),
                  ],
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 16),
            credit.when(
              loading: () => const AppCard(child: LinearProgressIndicator()),
              error: (e, _) => AppCard(child: ErrorView(message: friendlyError(e))),
              data: (c) {
                final available = (c?['available_balance'] ?? 0) as num;
                final collected = (c?['collected_balance'] ?? 0) as num;
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.primaryDark],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('رصيد المنصة',
                          style: TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 6),
                      Text(egp(available),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('مستهلك ${egp(collected)}',
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          const SizedBox(width: 14),
                          Text('${egp(charge)} لكل مجموعة',
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                minimumSize: const Size.fromHeight(42),
                              ),
                              onPressed: () => context.push('/topup'),
                              icon: const Icon(Icons.add_card_outlined, size: 18),
                              label: const Text(S.topUp),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                                minimumSize: const Size.fromHeight(42),
                              ),
                              onPressed: () => context.push('/wallet'),
                              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                              label: const Text(S.walletMethod),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            AppCard(
              onTap: () => context.push('/documents'),
              child: Row(
                children: [
                  const Icon(Icons.badge_outlined, color: AppColors.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('أوراق الاعتماد', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const Text('ارفع الأربع أوراق', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_left, size: 18),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const _TeacherReviewsCard(),
            const SizedBox(height: 18),
            Row(
              children: [
                const Text(S.myGroups,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => context.push('/create-group'),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(S.createGroup),
                ),
              ],
            ),
            groups.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => ErrorView(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(myGroupsProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const EmptyState(message: 'مفيش مجموعات بعد. اعمل أول مجموعة.');
                }
                return Column(
                  children: [for (final g in rows) _TeacherGroupCard(group: g)],
                );
              },
            ),
          ],
        ),
      ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/create-group'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(S.createGroup),
      ),
    );
  }
}

class _TeacherGroupCard extends StatelessWidget {
  const _TeacherGroupCard({required this.group});
  final Map<String, dynamic> group;

  @override
  Widget build(BuildContext context) {
    final booked = (group['booked_seats'] ?? 0) as int;
    final cap = (group['max_students'] ?? 4) as int;
    final starts = parseTs(group['starts_at']);
    final subject = (group['subjects'] as Map?)?['name_ar'] ?? '';
    final stage = (group['educational_stages'] as Map?)?['name_ar'] ?? '';
    return AppCard(
      onTap: () => context.push('/group/${group['id']}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(group['title'] as String? ?? '',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              StatusChip(
                label: statusLabel(group['status'] as String?),
                tone: toneForStatus(group['status'] as String?),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('$subject • $stage', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.schedule, size: 15, color: AppColors.muted),
              const SizedBox(width: 4),
              Text(starts == null ? '' : fmtDateTime(starts),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              const Spacer(),
              SeatsRow(booked: booked, cap: cap),
            ],
          ),
        ],
      ),
    );
  }
}

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methods = ref.watch(walletMethodsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(S.walletMethod)),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(walletMethodsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const AppCard(
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.primary),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'ده رقم المحفظة اللي المنصة بتحوّل عليه فلوسك. الطلاب بيدفعوا للمنصة بس '
                      'ومش بيشوفوا رقمك، فلازم الرقم يكون صح ومفيهوش غلط.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            ),
            methods.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
              error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(walletMethodsProvider)),
              data: (rows) => rows.isEmpty
                  ? const EmptyState(message: 'مفيش وسيلة استقبال أموال بعد.', icon: Icons.account_balance_wallet_outlined)
                  : Column(
                      children: [
                        for (final m in rows)
                          AppCard(
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE7F0EE),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.wallet_outlined, color: AppColors.primary),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(walletProviders[m['provider']] ?? m['provider'] as String,
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text(m['account_number'] as String? ?? '',
                                          textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                                          style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                                      Text(m['account_holder_name'] as String? ?? '',
                                          style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                                    ],
                                  ),
                                ),
                                StatusChip(
                                  label: statusLabel(m['status'] as String?),
                                  tone: toneForStatus(m['status'] as String?),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddWalletSheet(context, ref),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('إضافة وسيلة'),
      ),
    );
  }

  void _showAddWalletSheet(BuildContext context, WidgetRef ref) {
    final number = TextEditingController();
    final holder = TextEditingController();
    var provider = 'vodafone_cash';
    String? error;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('وسيلة استقبال أموال جديدة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: provider,
                decoration: const InputDecoration(labelText: S.walletProvider),
                items: [
                  for (final e in walletProviders.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => provider = v ?? provider),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: number,
                textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: S.walletNumber),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: holder,
                decoration: const InputDecoration(labelText: S.walletHolder),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: const TextStyle(color: AppColors.danger)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (!isEgyptianWalletNumber(number.text)) {
                    setState(() => error =
                        'رقم المحفظة لازم يكون ١١ رقم ويبدأ بـ 010 أو 011 أو 012 أو 015.');
                    return;
                  }
                  if (holder.text.trim().isEmpty) {
                    setState(() => error = 'اكتب اسم صاحب المحفظة.');
                    return;
                  }
                  try {
                    await ref.read(teacherRepoProvider).addWalletMethod(
                          provider: provider,
                          number: number.text,
                          holder: holder.text,
                        );
                    ref.invalidate(walletMethodsProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    setState(() => error = friendlyError(e));
                  }
                },
                child: const Text(S.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TopUpScreen extends ConsumerStatefulWidget {
  const TopUpScreen({super.key});

  @override
  ConsumerState<TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends ConsumerState<TopUpScreen> {
  final _amount = TextEditingController(text: '40');
  final _sending = TextEditingController();
  String _provider = 'vodafone_cash';
  DateTime _date = DateTime.now();
  Uint8List? _receiptBytes;
  String? _receiptName;
  bool _busy = false;
  String? _error;
  bool _done = false;

  @override
  void dispose() {
    _amount.dispose();
    _sending.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _receiptBytes = bytes;
      _receiptName = file.name;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_receiptBytes == null) throw Exception('ارفق صورة التحويل أولًا.');
      final amount = num.tryParse(_amount.text.trim()) ?? 0;
      if (amount < 40) throw Exception('الحد الأدنى للشحن ٤٠ جنيه.');
      final repo = ref.read(teacherRepoProvider);
      final upload = await repo.uploadReceipt(_receiptBytes!, 'jpg');
      await repo.submitTopUp(
        amount: amount,
        provider: _provider,
        sendingNumber: _sending.text,
        transferDate: _date,
        receiptPath: upload.path,
        receiptSha: upload.sha,
      );
      ref.invalidate(myTopupsProvider);
      setState(() => _done = true);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topups = ref.watch(myTopupsProvider);
    final account = ref.watch(receivingAccountProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text(S.topUp)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (account != null)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('حوّل على رقم المنصة', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        '${walletProviders[account['provider']] ?? account['provider']} — ${account['account_number']}',
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('باسم ${account['account_holder_name'] ?? 'حِصّة'}',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  if ((account['instructions_ar'] as String?)?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(account['instructions_ar'] as String,
                        style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
                  ],
                ],
              ),
            ),
          if (account != null) const SizedBox(height: 10),
          if (_done)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.hourglass_top, color: AppColors.warn),
                      const SizedBox(width: 8),
                      const Text('طلبك قيد المراجعة',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const Spacer(),
                      StatusChip(label: S.pendingReview, tone: ChipTone.warn),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(S.topUpPending, style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _done = false;
                      _receiptBytes = null;
                      _receiptName = null;
                    }),
                    child: const Text('إرسال طلب آخر'),
                  ),
                ],
              ),
            )
          else ...[
            const AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('حوّل المبلغ على محفظة المنصة ثم أرسل الطلب.',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text('الإدارة بتراجع الإيصال وتضيف الرصيد بعد التأكد من وصول المبلغ.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
              decoration: const InputDecoration(labelText: S.amount, helperText: 'الحد الأدنى ٤٠ جنيه'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _provider,
              decoration: const InputDecoration(labelText: S.walletProvider),
              items: [
                for (final e in walletProviders.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _provider = v ?? _provider),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sending,
              textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
              decoration: const InputDecoration(labelText: S.sendingNumber),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _date = picked);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: S.transferDate),
                child: Text(fmtDate(_date)),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.image_outlined),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              label: Text(_receiptName == null ? S.attachReceipt : 'تم إرفاق: $_receiptName'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorView(message: _error!),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text(S.submitTopUp),
            ),
          ],
          const SizedBox(height: 20),
          const SectionHeader(S.topUpHistory),
          topups.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(myTopupsProvider)),
            data: (rows) => rows.isEmpty
                ? const EmptyState(message: 'مفيش طلبات شحن بعد.')
                : Column(
                    children: [
                      for (final t in rows)
                        AppCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(t['topup_number'] as String? ?? '',
                                        textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    const SizedBox(height: 3),
                                    Text('${egp((t['amount_egp'] ?? 0) as num)} • ${fmtDate(parseTs(t['submitted_at'])!)}',
                                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                                    if (t['decision_reason'] != null)
                                      Text(t['decision_reason'] as String,
                                          style: const TextStyle(fontSize: 12, color: AppColors.danger)),
                                  ],
                                ),
                              ),
                              StatusChip(
                                label: statusLabel(t['status'] as String?),
                                tone: toneForStatus(t['status'] as String?),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _title = TextEditingController();
  final _seats = TextEditingController(text: '4');
  bool _foundationStage = false;
  final _desc = TextEditingController();
  String? _subjectId;
  String? _stageId;
  String? _gradeId;
  DateTime _when = DateTime.now().add(const Duration(days: 2));
  int _duration = 60;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _seats.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider);
    final stages = ref.watch(stagesProvider);
    final grades = ref.watch(gradesProvider(_stageId));
    final credit = ref.watch(creditAccountProvider).valueOrNull;
    // the seat band is a platform setting, per stage; the form only displays it
    final settings = ref.watch(settingsProvider).valueOrNull ?? const {};
    int settingInt(String key, int fallback) {
      final v = settings[key];
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }
    final minSeatsFoundation = settingInt('group_seats_min_foundation', 3);
    final minSeatsDefault = settingInt('group_seats_min_default', 4);
    final maxSeats = settingInt('group_seats_max', 10);
    final minSeats = _foundationStage ? minSeatsFoundation : minSeatsDefault;
    // The charge per published group comes from the same settings row the
    // server charges from, so the words cannot drift from the money.
    final charge = settingInt('group_charge_egp', 40);
    final available = (credit?['available_balance'] ?? 0) as num;
    // What a student pays is the stage's price.
    num? stagePriceOf(String? id) {
      for (final s in stages.valueOrNull ?? const <Map<String, dynamic>>[]) {
        if (s['id'] == id) return s['student_price_egp'] as num?;
      }
      return null;
    }
    final stagePrice = stagePriceOf(_stageId);

    return Scaffold(
      appBar: AppBar(title: const Text(S.createGroup)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppCard(
            child: Row(
              children: [
                Icon(available >= charge ? Icons.check_circle_outline : Icons.warning_amber_outlined,
                    color: available >= charge ? AppColors.success : AppColors.warn),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    available >= charge
                        ? 'رصيدك المتاح ${egp(available)} — النشر هيستهلك ${egp(charge)}.'
                        : 'رصيدك المتاح ${egp(available)}. ${S.needCredit} النشر محتاج ${egp(charge)}.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: S.groupTitle, hintText: 'مراجعة الجبر — الصف الثاني الإعدادي'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _desc,
            maxLines: 3,
            decoration: const InputDecoration(labelText: S.description),
          ),
          const SizedBox(height: 12),
          subjects.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (rows) => DropdownButtonFormField<String>(
              value: _subjectId,
              decoration: const InputDecoration(labelText: S.subject),
              items: [
                for (final s in rows)
                  DropdownMenuItem(value: s['id'] as String, child: Text(s['name_ar'] as String)),
              ],
              onChanged: (v) => setState(() => _subjectId = v),
            ),
          ),
          const SizedBox(height: 12),
          stages.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (rows) => DropdownButtonFormField<String>(
              value: _stageId,
              decoration: const InputDecoration(labelText: S.stage),
              items: [
                for (final s in rows)
                  DropdownMenuItem(value: s['id'] as String, child: Text(s['name_ar'] as String)),
              ],
              onChanged: (v) => setState(() {
                _stageId = v;
                _gradeId = null;
                // التأسيس allows 3 seats; every other stage starts at 4
                final picked = rows.firstWhere((s) => s['id'] == v, orElse: () => const {});
                _foundationStage = '${picked['code'] ?? ''}' == 'foundation';
                final min = _foundationStage ? minSeatsFoundation : minSeatsDefault;
                final current = int.tryParse(_seats.text.trim()) ?? min;
                if (current < min || current > maxSeats) _seats.text = '$min';
              }),
            ),
          ),
          const SizedBox(height: 12),
          grades.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (rows) => DropdownButtonFormField<String>(
              value: _gradeId,
              decoration: const InputDecoration(labelText: S.grade),
              items: [
                for (final g in rows)
                  DropdownMenuItem(value: g['id'] as String, child: Text(g['name_ar'] as String)),
              ],
              onChanged: _stageId == null ? null : (v) => setState(() => _gradeId = v),
            ),
          ),
          // The price per student used to be a field here. It stopped deciding
          // anything when the platform moved the price to the stage: a student
          // pays educational_stages.student_price_egp, whatever the teacher
          // types. A field that sets nothing invites an argument, so it is
          // hidden; the column stays and the app stores the stage's price in it
          // so the row agrees with what is actually charged.
          const SizedBox(height: 12),
          TextField(
            controller: _seats,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'عدد المقاعد',
              helperText: _foundationStage
                  ? 'التأسيس: من $minSeatsFoundation إلى $maxSeats مقاعد. الحصة بتفتح حتى لو مكتملتش.'
                  : 'من $minSeatsDefault إلى $maxSeats مقاعد. الحصة بتفتح حتى لو مكتملتش.',
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _when,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 120)),
              );
              if (date == null || !mounted) return;
              final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
              if (time == null) return;
              setState(() => _when = DateTime(date.year, date.month, date.day, time.hour, time.minute));
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: S.dateTime),
              child: Text(fmtDateTime(_when)),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _duration,
            decoration: const InputDecoration(labelText: 'مدة الحصة'),
            items: const [
              DropdownMenuItem(value: 45, child: Text('٤٥ دقيقة')),
              DropdownMenuItem(value: 60, child: Text('٦٠ دقيقة')),
              DropdownMenuItem(value: 90, child: Text('٩٠ دقيقة')),
            ],
            onChanged: (v) => setState(() => _duration = v ?? 60),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            ErrorView(message: _error!),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_title.text.trim().isEmpty || _subjectId == null || _stageId == null || _gradeId == null) {
                      setState(() => _error = 'املأ اسم المجموعة والمادة والمرحلة والصف.');
                      return;
                    }
                    // The seat price is the stage's price, set by the platform.
                    final price = stagePrice;
                    if (price == null || price <= 0) {
                      setState(() => _error = 'سعر المرحلة مش متسجل. كلّم الإدارة.');
                      return;
                    }
                    final seats = int.tryParse(_seats.text.trim());
                    if (seats == null || seats < minSeats || seats > maxSeats) {
                      setState(() => _error = 'عدد المقاعد من $minSeats لـ $maxSeats.');
                      return;
                    }
                    setState(() {
                      _busy = true;
                      _error = null;
                    });
                    try {
                      await ref.read(teacherRepoProvider).createGroup(
                            title: _title.text,
                            description: _desc.text,
                            subjectId: _subjectId!,
                            stageId: _stageId!,
                            gradeId: _gradeId!,
                            startsAt: _when,
                            durationMinutes: _duration,
                            priceEgp: price.toInt(),
                            seats: seats,
                          );
                      ref.invalidate(myGroupsProvider);
                      ref.invalidate(creditAccountProvider);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نشر المجموعة. المقاعد اللي اخترتها متاحة.')),
                        );
                        context.pop();
                      }
                    } catch (e) {
                      setState(() => _error = friendlyError(e));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: _busy
                ? const SizedBox(
                    height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text(S.publish),
          ),
          const SizedBox(height: 10),
          Text(
            'سعر المقعد بتحدده المنصة حسب المرحلة${stagePrice == null ? '' : ' (${egp(stagePrice)} للمرحلة دي)'}. '
            'النشر يستهلك ${egp(charge)} من رصيدك ولا يُرد عند الإلغاء.',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}


/// The platform's own receiving account, read from the database so the number
/// the teacher sees is the same one the owner maintains.
final receivingAccountProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final rows = await ref
      .watch(supabaseProvider)
      .from('platform_receiving_accounts')
      .select('provider, account_number, account_holder_name, instructions_ar')
      .eq('is_active', true)
      .order('created_at', ascending: false)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

final myReviewsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('reviews')
      .select('id, rating, comment, created_at, visibility')
      .eq('teacher_id', db.auth.currentUser!.id)
      .order('created_at', ascending: false)
      .limit(20);
  return List<Map<String, dynamic>>.from(rows);
});

/// What students said. Empty until a lesson is completed and rated, and the
/// card says so rather than hiding.
class _TeacherReviewsCard extends ConsumerWidget {
  const _TeacherReviewsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(myReviewsProvider);
    return reviews.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (rows) {
        final visible = rows.where((r) => r['visibility'] == 'published').toList();
        final avg = visible.isEmpty
            ? 0.0
            : visible.fold<num>(0, (a, r) => a + (r['rating'] as num)) / visible.length;
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('تقييمات الطلاب', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (visible.isNotEmpty) ...[
                    const Icon(Icons.star, size: 16, color: Color(0xFFE0A200)),
                    const SizedBox(width: 4),
                    Text('${avg.toStringAsFixed(1)} (${visible.length})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              if (visible.isEmpty)
                const Text('لسه مفيش تقييمات. التقييم بيتفتح للطالب بعد ما الحصة تخلص.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted))
              else
                for (final r in visible.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Icon(i <= (r['rating'] as num).toInt() ? Icons.star : Icons.star_border,
                                  size: 14, color: const Color(0xFFE0A200)),
                            const SizedBox(width: 6),
                            Text(fmtDate(parseTs(r['created_at'])!),
                                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                          ],
                        ),
                        if ((r['comment'] as String?)?.isNotEmpty == true)
                          Text(r['comment'] as String, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
