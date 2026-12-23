import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import 'whiteboard.dart';

/// Live lesson screen.
///
/// It does not pretend to work: it asks the server whether the room is ready
/// and, until the media client is wired in, it says plainly that the call is
/// not available in this version and points the student at the conversation
/// instead of drawing a fake call.
const kCallUnavailable = 'المكالمة المرئية مش متاحة دلوقتي.';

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
  Map<String, dynamic>? _token;
  late final WhiteboardController _board;
  RealtimeChannel? _boardChannel;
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

      Map<String, dynamic>? token;
      String? tokenError;
      try {
        final res = await db.functions.invoke('livekit-token', body: {'session_id': widget.sessionId});
        if (res.status == 200) {
          token = Map<String, dynamic>.from(res.data as Map);
        } else {
          tokenError = kCallUnavailable;
        }
      } catch (e) {
        final msg = e.toString();
        tokenError = msg.contains('404') ? kCallUnavailable : friendlyError(e);
      }

      setState(() {
        _context = row;
        _token = token;
        _error = tokenError;
      });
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
    return Scaffold(
      appBar: AppBar(title: Text(_context?['group_title'] as String? ?? 'الدرس المباشر')),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_context != null)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(children: [
                          Icon(Icons.meeting_room_outlined, color: AppColors.primary),
                          SizedBox(width: 8),
                          Text('الحصة المباشرة', style: TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                            'دخولك كـ ${_context!['participant_role'] == 'teacher' ? 'معلم' : 'طالب'}',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(_token != null ? Icons.videocam_outlined : Icons.videocam_off_outlined,
                            color: _token != null ? AppColors.primary : AppColors.warn),
                        const SizedBox(width: 8),
                        Text(
                          _token != null ? 'المكالمة مش متاحة في التطبيق دلوقتي' : 'المكالمة المرئية مش متاحة دلوقتي',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      const Text(
                        'الحصة المباشرة بالصوت والصورة مش متاحة في النسخة الحالية من التطبيق. '
                        'لحد ما تتاح، كل التواصل مع المعلم والطلاب بيتم من المحادثة.',
                        style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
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
