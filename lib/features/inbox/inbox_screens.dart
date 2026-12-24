import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';

class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () => context.push('/notifications'),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none),
          if (count > 0)
            Positioned(
              left: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 10, height: 1.3)),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------
final notificationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final rows = await ref
      .watch(supabaseProvider)
      .from('notifications')
      .select('id, kind, title, body, data, is_read, created_at')
      .order('created_at', ascending: false)
      .limit(60);
  return List<Map<String, dynamic>>.from(rows);
});

final unreadCountProvider = FutureProvider<int>((ref) async {
  ref.watch(authStateProvider);
  final rows = await ref
      .watch(supabaseProvider)
      .from('notifications')
      .select('id')
      .eq('is_read', false);
  return (rows as List).length;
});

IconData iconForKind(String kind) => switch (kind) {
      'topup_approved' || 'topup_submitted' => Icons.account_balance_wallet_outlined,
      'topup_reject' || 'topup_request_resubmission' => Icons.report_gmailerrorred_outlined,
      'teacher_approved' || 'teacher_pending_review' => Icons.verified_user_outlined,
      'seat_booked' => Icons.event_seat_outlined,
      'new_booking' => Icons.person_add_alt_1_outlined,
      'lesson_scheduled' => Icons.event_available_outlined,
      'report_reviewed' || 'report_closed' => Icons.flag_outlined,
      'lesson_report' => Icons.flag_outlined,
      'group_full' => Icons.groups_outlined,
      'lesson_started' => Icons.play_circle_outline,
      'message' => Icons.chat_bubble_outline,
      'new_review' => Icons.star_outline,
      'booking_cancelled' => Icons.event_busy_outlined,
      _ => Icons.notifications_none,
    };

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  void _open(BuildContext context, Map<String, dynamic> n) {
    final data = (n['data'] as Map?) ?? const {};
    switch (n['kind']) {
      case 'message':
        final id = data['conversation_id'];
        if (id != null) context.push('/chat/$id');
      case 'seat_booked' || 'new_booking' || 'lesson_scheduled' || 'group_full' || 'lesson_started':
        final id = data['group_id'];
        if (id != null) context.push('/group/$id');
      case 'topup_approved' || 'topup_reject' || 'topup_request_resubmission':
        context.push('/topup');
      case 'new_review':
        context.push('/teacher');
      case 'lesson_report' || 'report_reviewed' || 'report_closed':
        // A report notification opens nothing: the details stay with the
        // platform, and the reporter already has the outcome in the card.
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(supabaseProvider).rpc('mark_notifications_read');
              ref.invalidate(notificationsProvider);
              ref.invalidate(unreadCountProvider);
            },
            child: const Text('تحديد الكل كمقروء'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadCountProvider);
        },
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(notificationsProvider))]),
          data: (rows) => rows.isEmpty
              ? const EmptyState(message: 'مفيش إشعارات بعد.', icon: Icons.notifications_none)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final n = rows[i];
                    final unread = n['is_read'] != true;
                    return AppCard(
                      onTap: () async {
                        await ref
                            .read(supabaseProvider)
                            .from('notifications')
                            .update({'is_read': true, 'read_at': DateTime.now().toIso8601String()}).eq('id', n['id']);
                        ref.invalidate(notificationsProvider);
                        ref.invalidate(unreadCountProvider);
                        if (context.mounted) _open(context, n);
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: unread ? const Color(0xFFE7F0EE) : const Color(0xFFF1F3F1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(iconForKind(n['kind'] as String? ?? ''),
                                size: 20, color: unread ? AppColors.primary : AppColors.muted),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n['title'] as String? ?? '',
                                    style: TextStyle(
                                        fontWeight: unread ? FontWeight.w700 : FontWeight.w500, fontSize: 14)),
                                if ((n['body'] as String?)?.isNotEmpty == true)
                                  Text(n['body'] as String,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                                const SizedBox(height: 3),
                                Text(fmtDateTime(parseTs(n['created_at'])!),
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                              ],
                            ),
                          ),
                          if (unread)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Conversations (one thread per booking, plus support)
// ---------------------------------------------------------------------------
final conversationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final db = ref.watch(supabaseProvider);
  final me = db.auth.currentUser!.id;
  final mine = await db.from('conversation_members').select('conversation_id, last_read_at').eq('profile_id', me);
  final ids = [for (final r in (mine as List)) r['conversation_id']];
  if (ids.isEmpty) return [];
  final rows = await db
      .from('conversations')
      .select('id, type, title, last_message_at, group_id, booking_id')
      .inFilter('id', ids)
      .order('last_message_at', ascending: false, nullsFirst: false);
  final out = <Map<String, dynamic>>[];
  for (final c in (rows as List)) {
    final last = await db
        .from('messages')
        .select('body, created_at, sender_id')
        .eq('conversation_id', c['id'])
        .order('created_at', ascending: false)
        .limit(1);
    final others = await db
        .from('conversation_members')
        .select('profile_id, profiles(full_name)')
        .eq('conversation_id', c['id'])
        .neq('profile_id', me);
    out.add({
      ...c,
      'last': last.isEmpty ? null : last.first,
      'other_name': others.isEmpty ? '' : ((others.first['profiles'] as Map?)?['full_name'] ?? ''),
    });
  }
  return out;
});

class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('المحادثات')),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(conversationsProvider))]),
        data: (rows) => rows.isEmpty
            ? const EmptyState(message: 'مفيش محادثات. المحادثة بتفتح مع حجزك.', icon: Icons.chat_bubble_outline)
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final c = rows[i];
                  final last = c['last'] as Map<String, dynamic>?;
                  return AppCard(
                    onTap: () => context.push('/chat/${c['id']}'),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: const Color(0xFFE7F0EE),
                          child: Icon(
                              c['type'] == 'support'
                                  ? Icons.support_agent
                                  : c['type'] == 'group'
                                      ? Icons.groups_outlined
                                      : Icons.person_outline,
                              size: 20, color: AppColors.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c['type'] == 'support'
                                    ? 'الدعم'
                                    // A group room is the group's room: naming it
                                    // after one of its members would be a lie as
                                    // soon as a second student joins.
                                    : c['type'] == 'group'
                                        ? (c['title'] as String? ?? 'المجموعة')
                                        : (c['other_name'] as String? ?? '').isEmpty
                                            ? (c['title'] as String? ?? '')
                                            : c['other_name'] as String,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                              Text(last?['body'] as String? ?? (c['title'] as String? ?? ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        if (last?['created_at'] != null)
                          Text(fmtDate(parseTs(last!['created_at'])!),
                              style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// The room itself: its type, its title, and the names of its members, so a
/// group room can say who said what instead of showing anonymous bubbles.
final conversationInfoProvider = FutureProvider.family<Map<String, dynamic>?, String>((ref, id) async {
  final db = ref.watch(supabaseProvider);
  final rows = await db.from('conversations').select('id, type, title').eq('id', id).limit(1);
  if (rows.isEmpty) return null;
  final members = await db
      .from('conversation_members')
      .select('profile_id, profiles(full_name)')
      .eq('conversation_id', id);
  final names = <String, String>{
    for (final m in (members as List))
      m['profile_id'] as String: ((m['profiles'] as Map?)?['full_name'] as String? ?? ''),
  };
  return {...Map<String, dynamic>.from(rows.first), 'names': names};
});

final threadProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, conversationId) async {
  final rows = await ref
      .watch(supabaseProvider)
      .from('messages')
      .select('id, sender_id, body, created_at, is_system')
      .eq('conversation_id', conversationId)
      .order('created_at');
  return List<Map<String, dynamic>>.from(rows);
});

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final db = ref.read(supabaseProvider);
      await db.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': db.auth.currentUser!.id,
        'body': body,
      });
      _text.clear();
      ref.invalidate(threadProvider(widget.conversationId));
      ref.invalidate(conversationsProvider);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider)?.id;
    final thread = ref.watch(threadProvider(widget.conversationId));
    final info = ref.watch(conversationInfoProvider(widget.conversationId)).valueOrNull;
    final isGroupRoom = info?['type'] == 'group';
    final names = (info?['names'] as Map?)?.cast<String, String>() ?? const <String, String>{};
    return Scaffold(
      appBar: AppBar(title: const Text('المحادثة')),
      body: Column(
        children: [
          Expanded(
            child: thread.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorView(message: friendlyError(e)),
              data: (rows) => rows.isEmpty
                  ? const EmptyState(message: 'ابدأ المحادثة.', icon: Icons.chat_bubble_outline)
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final m = rows[i];
                        final mine = m['sender_id'] == me;
                        return Align(
                          alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            constraints: const BoxConstraints(maxWidth: 280),
                            decoration: BoxDecoration(
                              color: mine ? AppColors.primary : Colors.white,
                              border: mine ? null : Border.all(color: AppColors.line),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (isGroupRoom && !mine)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Text(
                                      names[m['sender_id'] as String?] ?? '',
                                      style: const TextStyle(
                                          fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
                                    ),
                                  ),
                                Text(m['body'] as String? ?? '',
                                    style: TextStyle(color: mine ? Colors.white : AppColors.ink, height: 1.4)),
                                const SizedBox(height: 4),
                                Text(fmtTime(parseTs(m['created_at'])!),
                                    style: TextStyle(
                                        fontSize: 10, color: mine ? Colors.white70 : AppColors.muted)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'اكتب رسالة…'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send),
                    style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Support tickets
// ---------------------------------------------------------------------------
final ticketsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authStateProvider);
  final rows = await ref
      .watch(supabaseProvider)
      .from('support_tickets')
      .select('id, subject, category, status, priority, created_at')
      .order('created_at', ascending: false);
  return List<Map<String, dynamic>>.from(rows);
});

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _category = 'general';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_subject.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = 'اكتب الموضوع والرسالة.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = ref.read(supabaseProvider);
      final me = db.auth.currentUser!.id;
      final row = await db
          .from('support_tickets')
          .insert({'profile_id': me, 'subject': _subject.text.trim(), 'category': _category})
          .select('id')
          .single();
      await db.from('support_ticket_messages').insert({
        'ticket_id': row['id'],
        'sender_id': me,
        'body': _body.text.trim(),
      });
      _subject.clear();
      _body.clear();
      ref.invalidate(ticketsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال طلب الدعم.')));
      }
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openTicket(Map<String, dynamic> t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => TicketThreadSheet(ticketId: t['id'] as String, subject: t['subject'] as String? ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tickets = ref.watch(ticketsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('المساعدة والدعم')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const AppCard(
            child: Text(
              'ابعت مشكلتك وهنراجعها. لو المشكلة في حجز أو دفع، اكتب رقم الحجز.',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
          TextField(controller: _subject, decoration: const InputDecoration(labelText: 'الموضوع')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _category,
            decoration: const InputDecoration(labelText: 'النوع'),
            items: const [
              DropdownMenuItem(value: 'general', child: Text('عام')),
              DropdownMenuItem(value: 'booking', child: Text('حجز')),
              DropdownMenuItem(value: 'payment', child: Text('دفع')),
              DropdownMenuItem(value: 'account', child: Text('حساب')),
            ],
            onChanged: (v) => setState(() => _category = v ?? 'general'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _body, maxLines: 4, decoration: const InputDecoration(labelText: 'الرسالة')),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _create,
            child: _busy
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('إرسال'),
          ),
          const SizedBox(height: 20),
          const SectionHeader('طلباتي'),
          tickets.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
            error: (e, _) => ErrorView(message: friendlyError(e)),
            data: (rows) => rows.isEmpty
                ? const EmptyState(message: 'مفيش طلبات دعم.', icon: Icons.support_agent)
                : Column(
                    children: [
                      for (final t in rows)
                        AppCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => _openTicket(t),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(t['subject'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                                    Text(fmtDateTime(parseTs(t['created_at'])!),
                                        style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                                  ],
                                ),
                              ),
                              StatusChip(label: statusLabel(t['status'] as String?), tone: toneForStatus(t['status'] as String?)),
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


final ticketThreadProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, ticketId) async {
  final rows = await ref
      .watch(supabaseProvider)
      .from('support_ticket_messages')
      .select('id, sender_id, body, created_at')
      .eq('ticket_id', ticketId)
      .order('created_at');
  return List<Map<String, dynamic>>.from(rows);
});

/// The student's side of a ticket: what they wrote and what support answered.
class TicketThreadSheet extends ConsumerStatefulWidget {
  const TicketThreadSheet({super.key, required this.ticketId, required this.subject});
  final String ticketId;
  final String subject;

  @override
  ConsumerState<TicketThreadSheet> createState() => _TicketThreadSheetState();
}

class _TicketThreadSheetState extends ConsumerState<TicketThreadSheet> {
  final _reply = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty) return;
    setState(() => _busy = true);
    try {
      final db = ref.read(supabaseProvider);
      await db.from('support_ticket_messages').insert({
        'ticket_id': widget.ticketId,
        'sender_id': db.auth.currentUser!.id,
        'body': body,
      });
      _reply.clear();
      ref.invalidate(ticketThreadProvider(widget.ticketId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider)?.id;
    final thread = ref.watch(ticketThreadProvider(widget.ticketId));
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.subject, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: thread.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
              error: (e, _) => ErrorView(message: friendlyError(e)),
              data: (rows) => ListView(
                shrinkWrap: true,
                children: [
                  for (final m in rows)
                    Align(
                      alignment: m['sender_id'] == me ? Alignment.centerLeft : Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        constraints: const BoxConstraints(maxWidth: 280),
                        decoration: BoxDecoration(
                          color: m['sender_id'] == me ? AppColors.primary : const Color(0xFFF1F3F1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m['body'] as String? ?? '',
                                style: TextStyle(color: m['sender_id'] == me ? Colors.white : AppColors.ink, height: 1.4)),
                            const SizedBox(height: 3),
                            Text(fmtTime(parseTs(m['created_at'])!),
                                style: TextStyle(
                                    fontSize: 10, color: m['sender_id'] == me ? Colors.white70 : AppColors.muted)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(hintText: 'أضف ردك…'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.send),
                style: IconButton.styleFrom(backgroundColor: AppColors.primary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
