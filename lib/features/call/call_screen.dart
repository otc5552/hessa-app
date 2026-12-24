import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'live_call.dart';
import 'whiteboard.dart';

/// Live lesson screen.
///
/// The call and the board are the same room: the video panel on top, the
/// whiteboard underneath, both keyed by the lesson's session id. The call is a
/// real WebRTC call between the two phones; the board is drawn over a realtime
/// channel and keeps working when the call cannot connect.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  bool _busy = true;
  String? _error;
  Map<String, dynamic>? _context;
  late final WhiteboardController _board;
  RealtimeChannel? _boardChannel;
  LiveCallController? _call;
  bool _boardFull = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // One channel per lesson, named after the session, so the teacher and the
    // student in this room draw on the same board. `self: false` keeps our own
    // strokes out of the echo.
    final db = ref.read(supabaseProvider);
    final me = db.auth.currentUser?.id ?? 'anon';
    _board = WhiteboardController(clientId: me);
    final channel = db.channel(
      'whiteboard:${widget.sessionId}',
      opts: const RealtimeChannelConfig(self: false),
    );
    channel.onBroadcast(event: 'wb', callback: _board.onRemote).subscribe();
    _board.channel = channel;
    _boardChannel = channel;
  }

  @override
  void dispose() {
    _call?.dispose();
    final ch = _boardChannel;
    if (ch != null) ref.read(supabaseProvider).removeChannel(ch);
    _board.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = ref.read(supabaseProvider);
      final ctx = await db.rpc('lesson_join_context', params: {'p_session_id': widget.sessionId});
      final row = (ctx is List ? ctx.first : ctx) as Map<String, dynamic>;

      // The call needs a signed-in id to tell the two sides apart; without one
      // there is nothing to signal with.
      final me = db.auth.currentUser?.id;
      if (me == null) {
        setState(() => _error = 'لازم تسجل الدخول الأول.');
      } else {
        _call ??= LiveCallController(
          db: db,
          sessionId: widget.sessionId,
          selfId: me,
          selfName: (row['display_name'] as String?) ?? 'مشارك',
        );
        unawaited(_call!.start());
      }
      setState(() => _context = row);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_boardFull) {
      // Full width: the board takes the whole lesson screen, edge to edge, and
      // keeps every stroke drawn before the toggle.
      return Scaffold(
        appBar: AppBar(
          title: const Text('السبورة'),
          actions: [
            IconButton(
              tooltip: 'رجوع للحصة',
              icon: const Icon(Icons.close_fullscreen),
              onPressed: () => setState(() => _boardFull = false),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => WhiteboardView(
              controller: _board,
              height: constraints.maxHeight,
              fullWidth: true,
            ),
          ),
        ),
      );
    }
    final call = _call;
    return Scaffold(
      appBar: AppBar(title: Text(_context?['group_title'] as String? ?? 'الدرس المباشر')),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_context != null)
                  AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.meeting_room_outlined, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'دخولك كـ ${_context!['participant_role'] == 'teacher' ? 'معلم' : 'طالب'}',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                        ),
                        if (!relayConfigured)
                          const Tooltip(
                            message: 'المكالمة مباشرة بين الجهازين',
                            child: Icon(Icons.info_outline, size: 18, color: AppColors.muted),
                          ),
                      ],
                    ),
                  ),
                if (_error != null)
                  AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.warn),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_error!, style: const TextStyle(fontSize: 13))),
                      ],
                    ),
                  ),
                if (call != null)
                  AppCard(
                    child: AnimatedBuilder(
                      animation: call,
                      builder: (context, _) => LiveCallPanel(controller: call),
                    ),
                  ),
                const SizedBox(height: 2),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.draw_outlined, color: AppColors.primary),
                          const SizedBox(width: 8),
                          const Text('السبورة', style: TextStyle(fontWeight: FontWeight.w700)),
                          const Spacer(),
                          IconButton(
                            tooltip: 'السبورة بعرض الشاشة',
                            icon: const Icon(Icons.open_in_full),
                            onPressed: () => setState(() => _boardFull = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      WhiteboardView(controller: _board),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text(S.retry),
                ),
              ],
            ),
    );
  }
}
