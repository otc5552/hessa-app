import 'dart:async';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/strings.dart';

/// A freehand board for the lesson screen that two people share.
///
/// Every stroke is broadcast over a Supabase realtime channel named after the
/// session, so the teacher and the student in the same lesson see each other's
/// writing as it happens. The board still works with no connection: the local
/// strokes are drawn immediately and the broadcast is best effort.
///
/// The channel is public, keyed by the session id: anyone who knows that id
/// could listen. Session ids are not shown to students, but if the board is
/// ever used for anything sensitive it should move to a private channel with
/// an RLS policy on realtime.messages.
class WhiteboardController extends ChangeNotifier {
  WhiteboardController({this.clientId = ''});

  /// Identifies this device's strokes so the echo of our own writing is never
  /// mistaken for the other side's.
  final String clientId;

  RealtimeChannel? channel;

  final List<WhiteboardStroke> _mine = [];
  final Map<String, WhiteboardStroke> _theirs = {};
  final List<Offset> _pending = [];
  Timer? _flush;
  int _seq = 0;
  String? _activeId;

  Color color = whiteboardColors.first;

  bool get isEmpty => _mine.isEmpty && _theirs.isEmpty;

  /// Everything to paint: our strokes, then theirs, in the order they arrived.
  List<WhiteboardStroke> get strokes => [..._mine, ..._theirs.values];

  void setColor(Color c) {
    color = c;
    notifyListeners();
  }

  void start(Offset point) {
    final id = '$clientId-${_seq++}';
    _activeId = id;
    _mine.add(WhiteboardStroke(id, color, [point]));
    _send({'t': 'start', 'id': id, 'c': whiteboardColors.indexOf(color), 'x': point.dx, 'y': point.dy});
    notifyListeners();
  }

  void extend(Offset point) {
    if (_activeId == null || _mine.isEmpty) return;
    _mine.last.points.add(point);
    _pending.add(point);
    _flush ??= Timer(const Duration(milliseconds: 40), () {
      _flush = null;
      if (_pending.isEmpty) return;
      final batch = List<Offset>.from(_pending);
      _pending.clear();
      _send({
        't': 'points',
        'id': _activeId,
        'pts': [for (final p in batch) [p.dx, p.dy]],
      });
    });
    notifyListeners();
  }

  void undo() {
    if (_mine.isEmpty) return;
    _mine.removeLast();
    _activeId = null;
    _send({'t': 'undo'});
    notifyListeners();
  }

  void clear() {
    if (isEmpty) return;
    _mine.clear();
    _theirs.clear();
    _activeId = null;
    _send({'t': 'clear'});
    notifyListeners();
  }

  /// A message from the other side of the lesson.
  void onRemote(Map<String, dynamic> m) {
    final type = m['t'];
    final id = m['id'] as String?;
    switch (type) {
      case 'start':
        if (id == null) return;
        final idx = (m['c'] as num?)?.toInt() ?? 0;
        final c = whiteboardColors[idx.clamp(0, whiteboardColors.length - 1)];
        _theirs[id] = WhiteboardStroke(id, c, [Offset((m['x'] as num).toDouble(), (m['y'] as num).toDouble())]);
      case 'points':
        final stroke = id == null ? null : _theirs[id];
        if (stroke == null) return;
        for (final p in (m['pts'] as List? ?? const [])) {
          final pair = p as List;
          stroke.points.add(Offset((pair[0] as num).toDouble(), (pair[1] as num).toDouble()));
        }
      case 'undo':
        if (_theirs.isNotEmpty) _theirs.remove(_theirs.keys.last);
      case 'clear':
        _theirs.clear();
    }
    notifyListeners();
  }

  void _send(Map<String, dynamic> payload) {
    final ch = channel;
    if (ch == null) return;
    // Best effort: a dropped broadcast must never interrupt the drawing.
    ch.sendBroadcastMessage(event: 'wb', payload: payload).ignore();
  }

  @override
  void dispose() {
    _flush?.cancel();
    super.dispose();
  }
}

class WhiteboardStroke {
  WhiteboardStroke(this.id, this.color, this.points);
  final String id;
  final Color color;
  final List<Offset> points;
}

const whiteboardColors = <Color>[
  Color(0xFF1F2A24),
  Color(0xFF1F6F4A),
  Color(0xFFB3261E),
  Color(0xFF1A4FA0),
  Color(0xFFB07A00),
];

class WhiteboardView extends StatelessWidget {
  const WhiteboardView({
    super.key,
    required this.controller,
    this.height = 260,
    this.fullWidth = false,
    this.trailing,
  });

  final WhiteboardController controller;
  final double height;
  final bool fullWidth;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(fullWidth ? 0 : 14),
        border: Border.all(color: const Color(0xFFD9E2DC)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: const Color(0xFFF3F6F4),
            child: Row(
              children: [
                for (final c in whiteboardColors)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      onTap: () => controller.setColor(c),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: controller.color == c ? Colors.black54 : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: 'تراجع',
                  visualDensity: VisualDensity.compact,
                  onPressed: controller.undo,
                  icon: const Icon(Icons.undo, size: 20),
                ),
                IconButton(
                  tooltip: 'مسح',
                  visualDensity: VisualDensity.compact,
                  onPressed: controller.clear,
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) => controller.start(d.localPosition),
              onPanUpdate: (d) => controller.extend(d.localPosition),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => CustomPaint(
                  painter: _BoardPainter(controller.strokes),
                  size: Size.infinite,
                  child: controller.isEmpty
                      ? const Center(
                          child: Text(
                            'اكتب أو ارسم هنا بإصبعك',
                            style: TextStyle(color: AppColors.muted, fontSize: 13),
                          ),
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.strokes);
  final List<WhiteboardStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (stroke.points.length == 1) {
        canvas.drawPoints(PointMode.points, stroke.points, paint..strokeWidth = 4);
        continue;
      }
      final path = Path()..moveTo(stroke.points.first.dx, stroke.points.first.dy);
      for (final p in stroke.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => true;
}
