import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../core/strings.dart';

/// A plain freehand board for the lesson screen: a finger or a stylus draws,
/// the toolbar changes the colour, undoes the last line, or clears.
///
/// It keeps its strokes in a controller the screen owns, so toggling the board
/// to full width does not wipe what is already drawn.
class WhiteboardController extends ChangeNotifier {
  final List<WhiteboardStroke> _strokes = [];
  Color color = const Color(0xFF1F2A24);

  List<WhiteboardStroke> get strokes => List.unmodifiable(_strokes);
  bool get isEmpty => _strokes.isEmpty;

  void start(Offset point) {
    _strokes.add(WhiteboardStroke(color, [point]));
    notifyListeners();
  }

  void extend(Offset point) {
    if (_strokes.isEmpty) return;
    _strokes.last.points.add(point);
    notifyListeners();
  }

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    if (_strokes.isEmpty) return;
    _strokes.clear();
    notifyListeners();
  }
}

class WhiteboardStroke {
  WhiteboardStroke(this.color, this.points);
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
                      onTap: () {
                        controller.color = c;
                        controller.notifyListeners();
                      },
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
