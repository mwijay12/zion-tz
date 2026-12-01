import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Flowing silk fabric, drawn by a fragment program on the GPU.
///
/// The Dart counterpart of the React Bits `<Silk />` component the leadership
/// portal uses (`sayuni-portal/src/components/ui/Silk.tsx`). Both derive from
/// the same shader, so the sign-in surface of the app and of the portal show
/// the same cloth rather than two vaguely similar gradients.
///
/// WHEN TO USE IT
/// --------------
/// Behind onboarding and the sign-in screen only. It is a full-surface shader
/// with an animation clock, so it does not belong on a scrolling content page
/// — the app's other motion is `flutter_animate` reveals, which cost nothing
/// when idle.
///
/// COST WHEN IDLE
/// --------------
/// The clock stops when nothing is moving: a settled fabric, no pointer, and
/// the intro finished means we cancel the ticker and leave the last frame in
/// place. Coming back from another route re-arms it.
///
/// FALLBACK
/// --------
/// If the fragment program fails to load (older GPU, unsupported backend) the
/// painter draws a static gradient in the same palette. A sign-in screen that
/// renders flat is a cosmetic loss; one that renders nothing would be a bug.
class SilkBackdrop extends StatefulWidget {
  /// Colour of the silk.
  final Color color;

  /// Tint of the glossy highlights, blended into the silk colour.
  final Color sheenColor;

  /// How fast the folds flow. 0 freezes them.
  final double speed;

  /// Size of the folds. Higher values pack more in.
  final double scale;

  /// Turns the folds, in radians.
  final double rotation;

  /// Strength of the fine grain over the fabric.
  final double noiseIntensity;

  /// Strength of the glossy highlights along the folds.
  final double sheen;

  /// Depth of the folds: 0 flat, 1 deep creases.
  final double depth;

  /// Soft glow around the brightest folds.
  final double glow;

  /// Fades in as the fabric first appears.
  final bool intro;

  /// Pale silk with white highlights, for light backgrounds.
  final bool lightMode;

  /// Draw the fabric at all. When false the fallback gradient is used.
  final bool enabled;

  const SilkBackdrop({
    super.key,
    this.color = const Color(0xFF0D2F6B),
    this.sheenColor = const Color(0xFFC59B27),
    this.speed = 3,
    this.scale = 1.1,
    this.rotation = 0,
    this.noiseIntensity = 1.8,
    this.sheen = 0.55,
    this.depth = 0.6,
    this.glow = 0.3,
    this.intro = true,
    this.lightMode = false,
    this.enabled = true,
  });

  @override
  State<SilkBackdrop> createState() => _SilkBackdropState();
}

class _SilkBackdropState extends State<SilkBackdrop>
    with SingleTickerProviderStateMixin {
  /// Loaded once per app run, shared by every surface that draws silk.
  static ui.FragmentProgram? _program;
  static bool _loadFailed = false;

  ui.FragmentShader? _shader;
  late final Ticker _ticker;

  /// Flow clock in seconds. Advanced by the ticker, never by `setState`.
  double _time = 0;
  double _introProgress = 0;
  Duration _lastTick = Duration.zero;
  bool _tickerRunning = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _loadProgram();
  }

  Future<void> _loadProgram() async {
    if (!widget.enabled || _loadFailed) return;
    if (_program == null) {
      try {
        _program = await ui.FragmentProgram.fromAsset('shaders/silk.frag');
      } catch (_) {
        // Reviewed fallback: a static gradient is drawn instead. Failing here
        // must never surface to the member as a broken sign-in screen.
        _loadFailed = true;
        return;
      }
    }
    if (!mounted) return;
    final program = _program;
    if (program == null) return;
    setState(() => _shader = program.fragmentShader());
    _start();
  }

  void _start() {
    if (_tickerRunning) return;
    _tickerRunning = true;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _stop() {
    if (!_tickerRunning) return;
    _tickerRunning = false;
    _ticker.stop();
  }

  void _onTick(Duration elapsed) {
    final delta = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1000000;
    _lastTick = elapsed;
    // Clamp: a resumed app after minutes in the background would otherwise
    // jump the fabric by minutes of flow in one frame.
    final dt = delta.clamp(0.0, 0.05);

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final flowing = !reduceMotion && widget.speed != 0;

    if (flowing) _time += dt * 0.1 * widget.speed;
    if (widget.intro && !reduceMotion) {
      _introProgress = (_introProgress + dt / 2.2).clamp(0.0, 1.0);
    } else {
      _introProgress = 1;
    }

    if (!flowing && _introProgress >= 1) {
      // Settled and still: stop paying for frames.
      _stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!reduceMotion) _start();

    return RepaintBoundary(
      child: CustomPaint(
        painter: _SilkPainter(
          shader: _shader,
          time: _time,
          intro: reduceMotion ? 1.0 : _introProgress,
          color: widget.color,
          sheenColor: widget.sheenColor,
          scale: widget.scale,
          rotation: widget.rotation,
          noiseIntensity: widget.noiseIntensity,
          sheen: widget.sheen,
          depth: widget.depth,
          glow: widget.glow,
          lightMode: widget.lightMode,
          reduceMotion: reduceMotion,
        ),
        size: Size.infinite,
        isComplex: true,
        willChange: true,
      ),
    );
  }
}

class _SilkPainter extends CustomPainter {
  final ui.FragmentShader? shader;
  final double time;
  final double intro;
  final Color color;
  final Color sheenColor;
  final double scale;
  final double rotation;
  final double noiseIntensity;
  final double sheen;
  final double depth;
  final double glow;
  final bool lightMode;
  final bool reduceMotion;

  _SilkPainter({
    required this.shader,
    required this.time,
    required this.intro,
    required this.color,
    required this.sheenColor,
    required this.scale,
    required this.rotation,
    required this.noiseIntensity,
    required this.sheen,
    required this.depth,
    required this.glow,
    required this.lightMode,
    required this.reduceMotion,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (shader == null || size.isEmpty) {
      _paintFallback(canvas, rect);
      return;
    }

    // Presence and unfold come from the same easing as the web component, so
    // the two surfaces settle at the same rhythm.
    final presence = 1 - (1 - intro) * (1 - intro) * (1 - intro);
    final unfold = intro * intro * intro * (intro * (intro * 6 - 15) + 10);

    var i = 0;
    void setFloat(double v) => shader!.setFloat(i++, v);
    void setVec2(double x, double y) {
      setFloat(x);
      setFloat(y);
    }

    void setVec3(Color c) {
      setFloat(c.r);
      setFloat(c.g);
      setFloat(c.b);
    }

    // Uniform order MUST match shaders/silk.frag, top to bottom. Impeller
    // binds by index, not by name, so a reordered declaration draws the wrong
    // thing silently rather than failing to compile.
    setVec2(size.width, size.height);                  // uSize
    setVec2(scale, rotation);                          // uScaleRot
    setFloat(reduceMotion ? 0 : time);                 // uTime
    setFloat(reduceMotion ? 1 : 0.25 + 0.75 * unfold); // uFold
    setVec2(0, 0);                                     // uShift
    setVec3(color);                                    // uColor
    setVec3(sheenColor);                               // uSheenColor
    setFloat(-0.55);                                   // uLight.x
    setFloat(0.7);                                     // uLight.y
    setFloat(0);                                       // uLight.z
    setFloat(noiseIntensity);                          // uNoise
    setFloat(depth);                                   // uDepth
    setFloat(sheen);                                   // uSheen
    setFloat(glow);                                    // uGlow
    setFloat(presence);                                // uPresence
    setFloat(lightMode ? 1 : 0);                       // uLightMode

    canvas.drawRect(rect, Paint()..shader = shader);
  }

  /// Palette-matched gradient for GPUs that cannot run the program.
  void _paintFallback(Canvas canvas, Rect rect) {
    final base = lightMode
        ? [color.withValues(alpha: 0.18), const Color(0xFFFFFFFF)]
        : [color, const Color(0xFF04070F)];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          base,
          [0.0, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(_SilkPainter old) => _differs(old);

  bool _differs(_SilkPainter o) =>
      o.time != time ||
      o.intro != intro ||
      o.shader != shader ||
      o.color != color ||
      o.depth != depth ||
      o.sheen != sheen ||
      o.glow != glow ||
      o.noiseIntensity != noiseIntensity ||
      o.lightMode != lightMode ||
      o.scale != scale ||
      o.rotation != rotation ||
      o.reduceMotion != reduceMotion;
}
