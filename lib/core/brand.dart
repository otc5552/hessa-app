import 'package:flutter/material.dart';

import 'strings.dart';

/// The mark from his own artwork: one square image, never stretched, always
/// drawn at its own aspect ratio.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 96, this.radius});
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/brand/mark.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );
    if (radius == null) return image;
    return ClipRRect(borderRadius: BorderRadius.circular(radius!), child: image);
  }
}

/// A light wash of the same artwork behind a screen. The image is already a
/// heavily blurred, desaturated, lifted version of the mark, so anything drawn
/// on top of it keeps its contrast; the extra white scrim is there for the
/// busiest part of the wash.
class BrandBackground extends StatelessWidget {
  const BrandBackground({super.key, required this.child, this.scrim = 0.45});
  final Widget child;
  final double scrim;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: AppColors.bg)),
        Positioned.fill(
          child: Image.asset('assets/brand/background.jpg', fit: BoxFit.cover),
        ),
        Positioned.fill(
          child: ColoredBox(color: Colors.white.withOpacity(scrim)),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}
