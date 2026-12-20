import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';

/// Live lesson screen.
///
/// It does not pretend to work. It asks the server for a room token; if the
/// token function or LiveKit is not configured it says exactly that, and it
/// always shows who is allowed in the room. When a token does come back, the
/// media client (livekit_client) still has to be wired in - that is the next
/// piece, and the screen says so instead of drawing a fake call.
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

  @override
  void initState() {
    super.initState();
    _load();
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
        } else if (res.status == 404) {
          tokenError = 'دالة التذاكر (livekit-token) مش منشورة على السيرفر بعد.';
        } else if (res.status == 501) {
          tokenError = 'دالة التذاكر موجودة، بس مفاتيح LiveKit مش متظبطة على السيرفر.';
        } else {
          tokenError = 'دالة التذاكر ردت بحالة ${res.status}.';
        }
      } catch (e) {
        final msg = e.toString();
        tokenError = msg.contains('404')
            ? 'دالة التذاكر (livekit-token) مش منشورة على السيرفر بعد.'
            : friendlyError(e);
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
                          Text('الغرفة', style: TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 8),
                        Text('${_context!['room_name']}',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 4),
                        Text(
                            'دخولك كـ ${_context!['participant_role'] == 'teacher' ? 'معلم' : 'طالب'}',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                if (_token != null)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(children: [
                          Icon(Icons.check_circle, color: AppColors.success),
                          SizedBox(width: 8),
                          Text('السيرفر جهّز تذكرة دخول للغرفة',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 8),
                        Text('${_token!['url']}',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        const SizedBox(height: 8),
                        const Text(
                          'الصوت والصورة لسه مش متوصلين في النسخة دي: محتاج livekit_client وشاشة المشاركين. '
                          'التذكرة نفسها حقيقية ومحدودة بالغرفة دي.',
                          style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                        ),
                      ],
                    ),
                  )
                else
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(children: [
                          Icon(Icons.videocam_off_outlined, color: AppColors.warn),
                          SizedBox(width: 8),
                          Text('الاتصال المرئي مش متفعّل على السيرفر',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 8),
                        const Text(
                          'عشان المكالمة تشتغل لازم مشروع LiveKit ومفاتيحه على السيرفر، وبعدها دالة التذاكر تتنشر. '
                          'مش هيظهرلك اتصال وهمي.',
                          style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(_error!, style: const TextStyle(fontSize: 11, color: AppColors.danger)),
                        ],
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
