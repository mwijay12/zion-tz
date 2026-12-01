import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Fine film grain laid over a flat or shaded surface.
///
/// A fragment shader cannot be tiled cheaply over arbitrary widgets, and an
/// image asset would add ~80 KB to the APK for something that is noise by
/// definition. So the grain is drawn: a [CustomPainter] stamps a deterministic
/// cloud of 1px dots, which is indistinguishable from film grain at phone
/// densities and costs nothing to ship.
///
/// WHY NOT RANDOM EVERY FRAME
/// --------------------------
/// Animated grain reads as television static — distracting behind text. The
/// pattern is seeded once and then *panned* slowly, which is what real grain
/// does when the camera moves, and it lets the painter reuse the same point
/// cloud instead of regenerating it.
///
/// The seed is fixed, so the texture is identical on every launch: a screen
/// that shimmers differently each time looks like a rendering bug.
class GrainOverlay extends StatefulWidget {
  /// How visible the grain is, 0..1. Above ~0.18 it starts to look like dirt.
  final double opacity;

  /// Dots per 10,000 logical pixels. Higher is denser and slower to paint.
  final int density;

  /// Pan the grain slowly. Ignored when animations are disabled.
  final bool animated;

  /// Colour of the dots. Black on light surfaces, white on dark ones.
  final Color color;

  const GrainOverlay({
    super.key,
    this.opacity = 0.12,
    this.density = 9,
    this.animated = true,
    this.color = Colors.white,
  });

  @override
  State<GrainOverlay> createState() => _GrainOverlayState();
}

class _GrainOverlayState extends State<GrainOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pan;

  @override
  void initState() {
    super.initState();
    _pan = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.animated && !reduce) {
      if (!_pan.isAnimating) _pan.repeat();
    } else if (_pan.isAnimating) {
      _pan.stop();
    }
  }

  @override
  void dispose() {
    _pan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _pan,
          builder: (context, _) => CustomPaint(
            painter: _GrainPainter(
              offset: _pan.value,
              opacity: widget.opacity,
              density: widget.density,
              color: widget.color,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  final double offset;
  final double opacity;
  final int density;
  final Color color;

  _GrainPainter({
    required this.offset,
    required this.opacity,
    required this.density,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0) return;
    final count = (size.width * size.height / 10000 * density).round();
    if (count <= 0) return;

    // Deterministic cloud, shifted by the pan value. Wrapping both axes keeps
    // the texture seamless as it drifts.
    final random = math.Random(0x5A17);
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..strokeWidth = 1;
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      // The pan displacement is sub-pixel per dot and the same for all, so the
      // cloud slides as one sheet instead of boiling.
      final dx = (x + offset * 18) % size.width;
      final dy = (y + offset * 11) % size.height;
      points.add(Offset(dx, dy));
    }
    canvas.drawPoints(ui.PointMode.points, points, paint);
  }

  @override
  bool shouldRepaint(_GrainPainter old) =>
      old.offset != offset ||
      old.opacity != opacity ||
      old.density != density ||
      old.color != color;
}
