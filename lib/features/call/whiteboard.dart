import 'dart:async';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/strings.dart';

/// A freehand board for the whole lesson.
///
/// Anybody in the lesson draws on the same board, whatever the number of
/// people: the strokes are rows against the session, so the board is a property
/// of the lesson and not of the two phones that happen to be connected.
///
/// How it holds together:
///   * the live drawing rides the realtime channel `whiteboard:<session>`, which
///     is what puts a stroke under the finger without a round trip;
///   * every finished stroke is written to `whiteboard_strokes`, which is the
///     truth. A joiner reads the board before it subscribes, so somebody who
///     arrives ten minutes late sees the drawing, not a blank canvas;
///   * a phone that drops and comes back reads the board again on re-subscribe
///     and merges, so a reconnect never wipes it;
///   * undo removes the caller's own last stroke, and the row behind it, so it
///     can never take somebody else's line with twenty people watching. Clear
///     is the teacher's alone.
class WhiteboardController extends ChangeNotifier {
  WhiteboardController({
    required this.db,
    required this.sessionId,
    required this.selfId,
    this.clientId = '',
    this.canClear = false,
  });

  final SupabaseClient db;
  final String sessionId;
  final String selfId;

  /// Identifies this device's strokes so the echo of our own writing is never
  /// mistaken for somebody else's.
  final String clientId;

  /// Only the teacher may wipe the board.
  bool canClear;

  RealtimeChannel? channel;
  bool _subscribed = false;
  bool _started = false;

  /// Every stroke on the board, in the order it was drawn.
  final Map<String, WhiteboardStroke> _all = {};
  final List<Offset> _pending = [];
  Timer? _flush;
  int _seq = 0;
  String? _activeId;

  /// Strokes drawn while the write failed, to be written on the next load.
  final Set<String> _unsaved = {};

  Color color = whiteboardColors.first;

  bool get isEmpty => _all.isEmpty;

  List<WhiteboardStroke> get strokes => _all.values.toList();

  void setColor(Color c) {
    color = c;
    notifyListeners();
  }

  /// Reads the board, then joins the live channel. Reading first is the whole
  /// point: a late joiner must not see a blank canvas for the first seconds.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await reload();
    final ch = db.channel(
      'whiteboard:$sessionId',
      opts: const RealtimeChannelConfig(self: false),
    );
    ch.onBroadcast(event: 'wb', callback: onRemote);
    ch.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        // A reconnect: whatever happened while we were away is in the table.
        if (_all.isNotEmpty) reload();
      } else {
        _subscribed = false;
      }
    });
    channel = ch;
  }

  /// Loads the board from the database and merges it with anything local that
  /// has not been written yet.
  Future<void> reload() async {
    // Try the stragglers first, so the read below includes them.
    for (final id in _unsaved.toList()) {
      final stroke = _all[id];
      if (stroke == null) {
        _unsaved.remove(id);
        continue;
      }
      if (await _persist(stroke)) _unsaved.remove(id);
    }
    try {
      final rows = await db
          .from('whiteboard_strokes')
          .select('id, author_id, color_index, points, created_at')
          .eq('session_id', sessionId)
          .order('created_at');
      final merged = <String, WhiteboardStroke>{};
      for (final row in rows) {
        final id = row['id'] as String;
        final existing = _all[id];
        if (existing != null) {
          merged[id] = existing;
          continue;
        }
        merged[id] = WhiteboardStroke(
          id,
          whiteboardColors[((row['color_index'] as num?)?.toInt() ?? 0)
              .clamp(0, whiteboardColors.length - 1)],
          _pointsFrom(row['points']),
          authorId: row['author_id'] as String? ?? '',
        );
      }
      // Keep local strokes the database has not got yet (drawn a moment ago).
      for (final entry in _all.entries) {
        merged.putIfAbsent(entry.key, () => entry.value);
      }
      _all
        ..clear()
        ..addAll(merged);
      notifyListeners();
    } catch (_) {
      // Offline: keep what we have and let the next reload catch up.
    }
  }

  List<Offset> _pointsFrom(Object? raw) {
    final points = <Offset>[];
    for (final p in (raw as List? ?? const [])) {
      if (p is List && p.length >= 2) {
        points.add(Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()));
      }
    }
    return points;
  }

  void startStroke(Offset point) {
    final id = '$selfId-${_seq++}';
    _activeId = id;
    final stroke = WhiteboardStroke(id, color, [point], authorId: selfId);
    _all[id] = stroke;
    _send({'t': 'start', 'id': id, 'c': whiteboardColors.indexOf(color), 'x': point.dx, 'y': point.dy});
    notifyListeners();
  }

  void extend(Offset point) {
    final id = _activeId;
    if (id == null) return;
    final stroke = _all[id];
    if (stroke == null) return;
    stroke.points.add(point);
    _pending.add(point);
    // One message per 80ms: with a classroom of people drawing, message rate is
    // what the realtime plan counts, not the size of a stroke.
    _flush ??= Timer(const Duration(milliseconds: 80), () {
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

  /// The finger came up: the stroke is finished, so it becomes a row.
  Future<void> end() async {
    final id = _activeId;
    _activeId = null;
    if (id == null) return;
    final stroke = _all[id];
    if (stroke == null || stroke.points.isEmpty) return;
    _send({'t': 'end', 'id': id});
    if (!await _persist(stroke)) _unsaved.add(id);
  }

  Future<bool> _persist(WhiteboardStroke stroke) async {
    try {
      // Insert, not upsert: the row policies let a person write their own
      // stroke and nobody else's, and an upsert that lands on an existing row
      // needs an update grant the board does not have (and should not).
      await db.from('whiteboard_strokes').insert({
        'id': stroke.id,
        'session_id': sessionId,
        'author_id': selfId,
        'color_index': whiteboardColors.indexOf(stroke.color).clamp(0, whiteboardColors.length - 1),
        'points': [
          for (final p in stroke.points) [p.dx, p.dy]
        ],
      });
      return true;
    } catch (e) {
      // A duplicate id means it is already saved, which is what we wanted.
      final text = e.toString();
      return text.contains('23505') || text.contains('duplicate key');
    }
  }

  /// Removes the caller's own last stroke, here, in the database, and on every
  /// other board. Somebody else's line is never touched.
  Future<void> undo() async {
    String? mine;
    for (final entry in _all.entries.toList().reversed) {
      if (entry.value.authorId == selfId) {
        mine = entry.key;
        break;
      }
    }
    if (mine == null) return;
    _all.remove(mine);
    _activeId = null;
    _send({'t': 'undo', 'id': mine});
    notifyListeners();
    try {
      await db.from('whiteboard_strokes').delete().eq('id', mine);
    } catch (_) {
      // The board is already correct here; the next reload settles the rest.
    }
  }

  /// The teacher wipes the board. Everybody else's button is not shown.
  Future<void> clear() async {
    if (!canClear || _all.isEmpty) return;
    _all.clear();
    _activeId = null;
    _send({'t': 'clear'});
    notifyListeners();
    try {
      await db.from('whiteboard_strokes').delete().eq('session_id', sessionId);
    } catch (_) {}
  }

  /// A message from somebody else in the lesson.
  void onRemote(Map<String, dynamic> m) {
    final type = m['t'];
    final id = m['id'] as String?;
    final author = m['from'] as String? ?? '';
    switch (type) {
      case 'start':
        if (id == null) return;
        final idx = (m['c'] as num?)?.toInt() ?? 0;
        final c = whiteboardColors[idx.clamp(0, whiteboardColors.length - 1)];
        _all[id] = WhiteboardStroke(id, c,
            [Offset((m['x'] as num).toDouble(), (m['y'] as num).toDouble())],
            authorId: author);
      case 'points':
        final stroke = id == null ? null : _all[id];
        if (stroke == null) return;
        for (final p in (m['pts'] as List? ?? const [])) {
          final pair = p as List;
          stroke.points.add(Offset((pair[0] as num).toDouble(), (pair[1] as num).toDouble()));
        }
      case 'undo':
        if (id != null) _all.remove(id);
      case 'clear':
        _all.clear();
      case 'sync':
        // Somebody joined and wants the board; the database answers that, so
        // nothing to do here.
        break;
    }
    notifyListeners();
  }

  void _send(Map<String, dynamic> payload) {
    final ch = channel;
    if (ch == null || !_subscribed) return;
    // Best effort: a dropped broadcast must never interrupt the drawing.
    ch.sendBroadcastMessage(event: 'wb', payload: {...payload, 'from': selfId}).ignore();
  }

  @override
  void dispose() {
    _flush?.cancel();
    final ch = channel;
    if (ch != null) db.removeChannel(ch);
    super.dispose();
  }
}

class WhiteboardStroke {
  WhiteboardStroke(this.id, this.color, this.points, {this.authorId = ''});
  final String id;
  final Color color;
  final List<Offset> points;
  final String authorId;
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
                if (controller.canClear)
                  IconButton(
                    tooltip: 'مسح السبورة للكل',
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
              onPanStart: (d) => controller.startStroke(d.localPosition),
              onPanUpdate: (d) => controller.extend(d.localPosition),
              onPanEnd: (_) => controller.end(),
              onPanCancel: () => controller.end(),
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
