import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import 'owner_repo.dart';
import 'owner_ui.dart';

/// الدعم والتذاكر: the one place a student's or teacher's question gets
/// answered. The reply lands in the app they already have.
class OwnerTicketsTab extends ConsumerStatefulWidget {
  const OwnerTicketsTab({super.key});

  @override
  ConsumerState<OwnerTicketsTab> createState() => _OwnerTicketsTabState();
}

class _OwnerTicketsTabState extends ConsumerState<OwnerTicketsTab> {
  String _filter = 'open';

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(ownerTicketsProvider(_filter));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OwnerHeader('الدعم والتذاكر', subtitle: 'رسائل الطلاب والمعلمين. الرد هنا بيوصلهم في التطبيق.'),
        OwnerFilters(
          value: _filter,
          onChanged: (v) => setState(() => _filter = v),
          options: const [
            ('open', 'مفتوحة'),
            ('pending', 'قيد المعالجة'),
            ('resolved', 'تم الحل'),
            ('closed', 'مقفولة'),
            ('all', 'الكل'),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: OwnerAsync<List<Map<String, dynamic>>>(
            value: rows,
            onRetry: () => ref.invalidate(ownerTicketsProvider),
            empty: 'مفيش تذاكر في التصنيف ده.',
            builder: (context, list) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(ownerTicketsProvider),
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

  Widget _card(Map<String, dynamic> t) {
    final status = t['status'] as String?;
    return AppCard(
      onTap: () => _openThread(t),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${t['subject']}',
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
          Text('${t['who']} • ${t['category'] ?? '—'}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          Text(fmtDateTime(DateTime.parse(t['created_at'] as String)),
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ],
      ),
    );
  }

  void _openThread(Map<String, dynamic> t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _TicketSheet(
        ticketId: t['id'] as String,
        subject: '${t['subject']}',
        who: '${t['who']}',
        onChanged: () => ref.invalidate(ownerTicketsProvider),
      ),
    );
  }
}

class _TicketSheet extends ConsumerStatefulWidget {
  const _TicketSheet({
    required this.ticketId,
    required this.subject,
    required this.who,
    required this.onChanged,
  });

  final String ticketId;
  final String subject;
  final String who;
  final VoidCallback onChanged;

  @override
  ConsumerState<_TicketSheet> createState() => _TicketSheetState();
}

class _TicketSheetState extends ConsumerState<_TicketSheet> {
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
      await ref.read(ownerRepoProvider).reply(widget.ticketId, body);
      _reply.clear();
      ref.invalidate(ownerTicketThreadProvider(widget.ticketId));
      widget.onChanged();
      if (mounted) FocusScope.of(context).unfocus();
    } catch (e) {
      _toast('فشل: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String status) async {
    setState(() => _busy = true);
    try {
      await ref.read(ownerRepoProvider).setTicketStatus(widget.ticketId, status);
      widget.onChanged();
      _toast(status == 'resolved' ? 'التذكرة اتقفلت كمحلولة.' : 'التذكرة اتقفلت.');
    } catch (e) {
      _toast('فشل: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(ownerTicketThreadProvider(widget.ticketId));
    final height = MediaQuery.sizeOf(context).height * 0.85;
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.subject,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(widget.who, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: OwnerAsync<List<Map<String, dynamic>>>(
                value: thread,
                onRetry: () => ref.invalidate(ownerTicketThreadProvider(widget.ticketId)),
                empty: 'مفيش رسائل في التذكرة دي.',
                builder: (context, list) => ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final m = list[i];
                    final mine = m['mine'] == true;
                    return Align(
                      alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFFE7F0EE) : const Color(0xFFF4F5F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${m['body']}', style: const TextStyle(fontSize: 13.5, height: 1.6)),
                            const SizedBox(height: 4),
                            Text(
                              fmtDateTime(DateTime.parse(m['created_at'] as String)),
                              style: const TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _reply,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(hintText: 'رد على الطالب…'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _busy ? null : _send,
                        icon: const Icon(Icons.send),
                        tooltip: 'إرسال',
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : () => _setStatus('resolved'),
                          child: const Text('تم الحل'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : () => _setStatus('closed'),
                          child: const Text('قفل التذكرة'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
