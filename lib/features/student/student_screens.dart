import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/brand.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../inbox/inbox_screens.dart';
import '../update/update_banner.dart';
import '../auth/auth_repo.dart';
import 'pay_group_screen.dart';
import 'student_repo.dart';

final studentRepoProvider = Provider<StudentRepo>((ref) => StudentRepo(ref.watch(supabaseProvider)));

final openGroupsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(studentRepoProvider).openGroups();
});

final teacherDirectoryProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(studentRepoProvider).teachers();
});

final myBookingsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(studentRepoProvider).myBookings();
});

/// The groups where at least one lesson has already ended. A lesson, not the
/// whole group, is what earns the right to rate the teacher.
final myEndedGroupsProvider = FutureProvider<Set<String>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db.from('lesson_sessions').select('group_id').eq('status', 'ended');
  return {for (final r in (rows as List)) r['group_id'] as String};
});

/// booking_id -> the review the student already wrote.
final myReviewsProvider = FutureProvider<Map<String, Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('reviews')
      .select('id, booking_id, rating, comment, created_at')
      .eq('student_id', db.auth.currentUser!.id);
  return {for (final r in (rows as List)) r['booking_id'] as String: Map<String, dynamic>.from(r)};
});

class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> {
  int _tab = 0;
  final _search = TextEditingController();
  String _query = '';
  Future<List<Map<String, dynamic>>>? _results;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _runSearch(String q) {
    setState(() {
      _query = q.trim();
      _results = _query.length < 2
          ? null
          : (_tab == 0
              ? ref.read(studentRepoProvider).searchGroups(_query)
              : ref.read(studentRepoProvider).searchTeachers(_query));
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);
    final student = ref.watch(myStudentProfileProvider).valueOrNull;
    final groups = ref.watch(openGroupsProvider);
    final teachers = ref.watch(teacherDirectoryProvider);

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
          IconButton(icon: const Icon(Icons.chat_bubble_outline), onPressed: () => context.push('/chats')),
          IconButton(icon: const Icon(Icons.event_note_outlined), onPressed: () => context.push('/bookings')),
          const NotificationBell(),
          IconButton(icon: const Icon(Icons.person_outline), onPressed: () => context.push('/profile')),
        ],
      ),
      body: BrandBackground(
        scrim: 0.6,
        child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(openGroupsProvider);
          ref.invalidate(teacherDirectoryProvider);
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
            ref.watch(stagesProvider).maybeWhen(
                  data: (rows) {
                    final sid = student?['stage_id'];
                    final name = rows.firstWhere((s) => s['id'] == sid,
                        orElse: () => const {})['name_ar'];
                    return Text(name == null ? 'اختار مرحلتك من حسابك' : 'مرحلتك: $name',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted));
                  },
                  orElse: () => const SizedBox.shrink(),
                ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              onChanged: (v) {
                if (v.trim().isEmpty) _runSearch('');
              },
              decoration: InputDecoration(
                hintText: 'ابحث عن مجموعة أو معلم',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _search.clear();
                          _runSearch('');
                        },
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Seg(label: S.browse, selected: _tab == 0, onTap: () => setState(() { _tab = 0; if (_query.isNotEmpty) _runSearch(_query); })),
                const SizedBox(width: 8),
                _Seg(label: S.teachers, selected: _tab == 1, onTap: () => setState(() { _tab = 1; if (_query.isNotEmpty) _runSearch(_query); })),
              ],
            ),
            const SizedBox(height: 14),
            if (_results != null)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _results,
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                  }
                  if (snap.hasError) return ErrorView(message: friendlyError(snap.error!));
                  final rows = snap.data!;
                  if (rows.isEmpty) {
                    return const EmptyState(message: 'مفيش نتائج للبحث ده.', icon: Icons.search_off);
                  }
                  return Column(
                    children: [
                      for (final r in rows)
                        _tab == 0 ? _GroupCard(group: r) : _TeacherCard(teacher: r),
                    ],
                  );
                },
              )
            else if (_tab == 0)
              groups.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(openGroupsProvider)),
                data: (rows) => rows.isEmpty
                    ? const EmptyState(
                        message: 'مفيش مجموعات متاحة دلوقتي.\nجرّب تدور على معلم، أو ارجع بعدين لما معلمين جدد يفتحوا مجموعات.',
                        icon: Icons.groups_outlined)
                    : Column(children: [for (final g in rows) _GroupCard(group: g)]),
              )
            else
              teachers.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => ErrorView(
                    message: friendlyError(e), onRetry: () => ref.invalidate(teacherDirectoryProvider)),
                data: (rows) => rows.isEmpty
                    ? const EmptyState(message: 'مفيش معلمين معتمدين بعد.', icon: Icons.person_search_outlined)
                    : Column(children: [for (final t in rows) _TeacherCard(teacher: t)]),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? AppColors.primary : AppColors.line),
          ),
          child: Text(label,
              style: TextStyle(
                  color: selected ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});
  final Map<String, dynamic> group;

  @override
  Widget build(BuildContext context) {
    final booked = (group['booked_seats'] ?? 0) as int;
    final cap = (group['max_students'] ?? 4) as int;
    final starts = parseTs(group['starts_at']);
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
                label: booked >= cap ? S.full : '${cap - booked} ${S.freeSeats}',
                tone: booked >= cap ? ChipTone.danger : ChipTone.success,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${group['subject'] ?? ''} • ${group['stage'] ?? ''} • ${group['grade'] ?? ''}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.schedule, size: 15, color: AppColors.muted),
              const SizedBox(width: 4),
              Text(starts == null ? '' : fmtDateTime(starts),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              const Spacer(),
              Text(egp(seatPrice(group)),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              // The teacher's name is as long as the teacher made it, and the
              // seats chip has to stay on the card: the name gives way.
              Expanded(
                child: Text(group['teacher_name'] as String? ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              const SizedBox(width: 8),
              SeatsRow(booked: booked, cap: cap),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeacherCard extends StatelessWidget {
  const _TeacherCard({required this.teacher});
  final Map<String, dynamic> teacher;

  @override
  Widget build(BuildContext context) {
    final rating = (teacher['rating_avg'] ?? 0) as num;
    final platform = (teacher['platform_rating'] ?? 0) as num;
    final lessons = (teacher['lessons_completed'] ?? 0) as num;
    return AppCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: const Color(0xFFE7F0EE),
            child: Text(
              (teacher['full_name'] as String? ?? '?').characters.first,
              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(teacher['full_name'] as String? ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                  '${teacher['specialty'] ?? 'معلم'} • ${teacher['years_experience'] ?? 0} سنة خبرة',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(Icons.verified_outlined, size: 14, color: AppColors.primary),
                    const SizedBox(width: 3),
                    Text('تقييم المنصة ${platform.toStringAsFixed(1)}',
                        style: const TextStyle(fontSize: 12, color: AppColors.primary)),
                    Text(' • ${fmtInt(lessons)} حصة',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(Icons.star, size: 14, color: AppColors.accent),
                    const SizedBox(width: 3),
                    Text(
                        rating == 0
                            ? 'تقييم الطلاب — لسه'
                            : 'تقييم الطلاب ${rating.toStringAsFixed(1)} (${fmtInt(teacher['rating_count'] as num?)})',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(width: 10),
                    Text('${teacher['open_groups'] ?? 0} مجموعة مفتوحة',
                        style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GroupDetailsScreen extends ConsumerStatefulWidget {
  const GroupDetailsScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen> {
  bool _busy = false;
  String? _error;

  /// The seat is no longer taken by the student directly: the student pays the
  /// platform, the owner approves, and the approval books the seat.
  void _pay() => context.push('/pay/${widget.groupId}');

  @override
  Widget build(BuildContext context) {
    final future = ref.watch(groupDetailsProvider(widget.groupId));
    // The action lives in a bar of its own at the bottom, inside a SafeArea.
    // It used to be the last child of the scrolling list, where on a modern
    // Android build it draws underneath the system navigation bar and a tap on
    // it never arrives: the button looked alive and did nothing.
    final data = future.valueOrNull;
    final bookingNow = data?['booking'] as Map<String, dynamic>?;
    final groupNow = data?['group'] as Map<String, dynamic>?;
    final bookedNow = (groupNow?['booked_seats'] ?? 0) as int;
    final capNow = (groupNow?['max_students'] ?? 4) as int;
    final openNow = groupNow != null &&
        (groupNow['status'] == 'published' || groupNow['status'] == 'filling') &&
        bookedNow < capNow;

    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المجموعة')),
      bottomNavigationBar: data == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: bookingNow != null ? _cancelBar(bookingNow) : _payBar(openNow),
              ),
            ),
      body: future.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(groupDetailsProvider(widget.groupId))),
        data: (data) {
          if (data == null) return const EmptyState(message: 'المجموعة غير متاحة.');
          final g = data['group'] as Map<String, dynamic>;
          final booking = data['booking'] as Map<String, dynamic>?;
          // The platform's receiving account, the only wallet a student is
          // ever pointed at.
          final account = ref.watch(receivingAccountProvider).valueOrNull;
          final booked = (g['booked_seats'] ?? 0) as int;
          final cap = (g['max_students'] ?? 4) as int;
          final starts = parseTs(g['starts_at']);
          final teacherName =
              ((g['teacher_profiles'] as Map?)?['profiles'] as Map?)?['full_name'] as String? ?? '';

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(g['title'] as String? ?? '',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        ),
                        StatusChip(
                          label: booked >= cap ? S.full : '${cap - booked} ${S.freeSeats}',
                          tone: booked >= cap ? ChipTone.danger : ChipTone.success,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('${(g['subjects'] as Map?)?['name_ar'] ?? ''} • ${(g['educational_stages'] as Map?)?['name_ar'] ?? ''} • ${(g['grades'] as Map?)?['name_ar'] ?? ''}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    const SizedBox(height: 12),
                    _Row(icon: Icons.person_outline, text: 'المعلم: $teacherName'),
                    _Row(icon: Icons.schedule, text: starts == null ? '' : fmtDateTime(starts)),
                    _Row(icon: Icons.timer_outlined, text: '${g['duration_minutes']} دقيقة'),
                    _Row(icon: Icons.payments_outlined, text: 'سعر الطالب: ${egp(seatPrice(g))}'),
                    const SizedBox(height: 10),
                    SeatsRow(booked: booked, cap: cap),
                    if ((g['description'] as String?)?.isNotEmpty == true) ...[
                      const SizedBox(height: 12),
                      Text(g['description'] as String, style: const TextStyle(fontSize: 13, height: 1.5)),
                    ],
                  ],
                ),
              ),
              if (booking != null) ...[
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.check_circle, color: AppColors.success),
                          const SizedBox(width: 8),
                          const Text('أنت محجوز في المجموعة دي',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          const Spacer(),
                          StatusChip(
                            label: statusLabel(booking['seat_status'] as String?),
                            tone: toneForStatus(booking['seat_status'] as String?),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('رقم الحجز: ${booking['booking_number']}',
                          textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                          style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      // The money goes to the platform and nowhere else. This
                      // card used to print the teacher's own wallet, frozen at
                      // publish time, and told the student the transfer was
                      // between him and the teacher - the opposite of how the
                      // seat is actually bought.
                      if (account != null) ...[
                        const Divider(height: 20),
                        const Text('حوّل سعر المقعد على حساب المنصة:',
                            style: TextStyle(fontSize: 13, color: AppColors.muted)),
                        const SizedBox(height: 6),
                        SelectableText('${account['account_number']}',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                        Text(
                            '${account['account_holder_name'] ?? ''} • '
                            '${walletProviders[account['provider']] ?? account['provider'] ?? ''}',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        const SizedBox(height: 6),
                        const Text('التحويل على المنصة بس، والمقعد بيتأكد بعد ما الإدارة تراجع التحويل.',
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ],
                  ),
                ),
              ],
              if (booking != null) _LessonEntry(groupId: widget.groupId),
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorView(message: _error!),
              ],
              const SizedBox(height: 10),
              const Text(
                'بتحوّل على حساب المنصة اللي فوق، وترفع صورة التحويل، والمقعد بيتأكد بعد مراجعة الإدارة.',
                style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _payBar(bool open) {
    return FilledButton(
      onPressed: (open && !_busy) ? _pay : null,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
      child: _busy
          ? const SizedBox(
              height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : Text(open ? S.bookSeat : 'الحجز مغلق'),
    );
  }

  Widget _cancelBar(Map<String, dynamic> booking) {
    return OutlinedButton.icon(
      onPressed: _busy
          ? null
          : () async {
              final notice = await ref.read(studentRepoProvider).cancellationNotice();
              final account = ref.read(receivingAccountProvider).valueOrNull;
              if (!context.mounted) return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text(S.cancelBooking),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(notice.isEmpty ? S.noRefundNotice : notice,
                          style: const TextStyle(height: 1.6)),
                      // The one wallet the student is ever told about, read live
                      // so the words cannot drift from the account row.
                      if (account != null) ...[
                        const SizedBox(height: 12),
                        Text('التحويل على حساب المنصة بس: ${account['account_number']}',
                            style: const TextStyle(height: 1.6, fontWeight: FontWeight.w700)),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد الإلغاء'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              try {
                await ref.read(studentRepoProvider).cancelBooking(booking['id'] as String);
                ref.invalidate(groupDetailsProvider(widget.groupId));
                ref.invalidate(openGroupsProvider);
                ref.invalidate(myBookingsProvider);
              } catch (e) {
                if (mounted) setState(() => _error = friendlyError(e));
              }
            },
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.danger,
        minimumSize: const Size.fromHeight(50),
      ),
      icon: const Icon(Icons.close),
      label: const Text(S.cancelBooking),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

final groupDetailsProvider = FutureProvider.family<Map<String, dynamic>?, String>((ref, id) async {
  ref.watch(authStateProvider);
  final repo = ref.watch(studentRepoProvider);
  final group = await repo.group(id);
  if (group == null) return null;
  final booking = await repo.myBookingFor(id);
  return {'group': group, 'booking': booking};
});

/// What a seat costs: the price of the group's stage from educational_stages,
/// which is the number the platform charges. The group's own student_price_egp
/// is the older per-group price the teacher used to set, and it is only a
/// fallback for a group whose stage row has no price at all - a screen must
/// never print two different numbers for the same seat.
num seatPrice(Map<String, dynamic>? group) {
  if (group == null) return 0;
  // Two shapes reach this: the group row from lesson_groups, which carries the
  // stage as a nested object, and a row of v_open_groups, which carries the
  // stage price flat as stage_price_egp.
  final stage = group['educational_stages'] as Map?;
  final stagePrice = (stage?['student_price_egp'] as num?) ?? (group['stage_price_egp'] as num?);
  return stagePrice ?? (group['student_price_egp'] as num? ?? 0);
}

/// The group's next lesson session, when it has one that has not ended.
final groupSessionProvider = FutureProvider.family<Map<String, dynamic>?, String>((ref, groupId) async {
  final db = ref.watch(supabaseProvider);
  final rows = await db
      .from('lesson_sessions')
      .select('id, status, scheduled_start')
      .eq('group_id', groupId)
      .not('status', 'in', '(ended,cancelled)')
      .order('scheduled_start', ascending: false)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

/// "ادخل الحصة": the way into the live lesson and its whiteboard.
///
/// The call screen and the board were built and nothing in the app linked to
/// them: a student who had paid and held a seat had no way to enter the lesson
/// they had paid for. The join RPC does the real gatekeeping (teacher, or a
/// student with a confirmed seat), so this is only the door.
class _LessonEntry extends ConsumerWidget {
  const _LessonEntry({required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(groupSessionProvider(groupId)).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () => context.push('/call/${session['id']}'),
        icon: const Icon(Icons.videocam_outlined),
        label: const Text('ادخل الحصة'),
      ),
    );
  }
}

class MyBookingsScreen extends ConsumerWidget {
  const MyBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(S.myBookings)),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(myBookingsProvider),
        child: bookings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(myBookingsProvider))]),
          data: (rows) => rows.isEmpty
              ? const EmptyState(message: 'مفيش حجوزات بعد.', icon: Icons.event_available_outlined)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    for (final b in rows)
                      AppCard(
                        onTap: () => context.push('/group/${b['group_id']}'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text((b['lesson_groups'] as Map?)?['title'] as String? ?? '',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                ),
                                StatusChip(
                                  label: statusLabel(b['seat_status'] as String?),
                                  tone: toneForStatus(b['seat_status'] as String?),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${((b['lesson_groups'] as Map?)?['subjects'] as Map?)?['name_ar'] ?? ''} • '
                              '${((b['lesson_groups'] as Map?)?['teacher_profiles'] as Map?)?['profiles']?['full_name'] ?? ''}',
                              style: const TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Text(
                                  parseTs((b['lesson_groups'] as Map?)?['starts_at']) == null
                                      ? ''
                                      : fmtDateTime(parseTs((b['lesson_groups'] as Map?)?['starts_at'])!),
                                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                                ),
                                const Spacer(),
                                Text(b['booking_number'] as String? ?? '',
                                    textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                              ],
                            ),
                            _ReviewRow(booking: b),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The review row on a booking: stars already given, or a "rate the teacher"
/// action once the lesson is done. The RPC refuses anything but a completed
/// booking the student holds, so the button is a shortcut, not the rule.
class _ReviewRow extends ConsumerWidget {
  const _ReviewRow({required this.booking});
  final Map<String, dynamic> booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myReviewsProvider).valueOrNull ?? const {};
    final review = mine[booking['id'] as String];
    final status = (booking['lesson_groups'] as Map?)?['status'] as String?;
    final endedGroups = ref.watch(myEndedGroupsProvider).valueOrNull ?? const <String>{};
    final groupId = booking['group_id'] as String?;
    final satALesson = booking['seat_status'] == 'completed' ||
        status == 'completed' ||
        (groupId != null && endedGroups.contains(groupId));
    final canRate = review == null && satALesson;

    if (review == null && !canRate) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          if (review != null) ...[
            for (var i = 1; i <= 5; i++)
              Icon(i <= (review['rating'] as num).toInt() ? Icons.star : Icons.star_border,
                  size: 16, color: const Color(0xFFE0A200)),
            const SizedBox(width: 6),
            const Text('تقييمك للمعلم', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ] else
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: () => _openReviewSheet(context, ref),
              icon: const Icon(Icons.star_border, size: 18),
              label: const Text('قيّم المعلم'),
            ),
        ],
      ),
    );
  }

  Future<void> _openReviewSheet(BuildContext context, WidgetRef ref) async {
    var rating = 5;
    final comment = TextEditingController();
    String? error;
    var busy = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('قيّم المعلم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text((booking['lesson_groups'] as Map?)?['title'] as String? ?? '',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setSheet(() => rating = i),
                      icon: Icon(i <= rating ? Icons.star : Icons.star_border,
                          size: 30, color: const Color(0xFFE0A200)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: comment,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'تعليق (اختياري)'),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        setSheet(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await ref.read(supabaseProvider).rpc('submit_review', params: {
                            'p_booking_id': booking['id'],
                            'p_rating': rating,
                            'p_comment': comment.text.trim().isEmpty ? null : comment.text.trim(),
                          });
                          ref.invalidate(myReviewsProvider);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('شكرًا، تم حفظ تقييمك.')));
                          }
                        } catch (e) {
                          setSheet(() {
                            busy = false;
                            error = friendlyError(e);
                          });
                        }
                      },
                child: busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('إرسال التقييم'),
              ),
            ],
          ),
        ),
      ),
    );
    comment.dispose();
  }
}
