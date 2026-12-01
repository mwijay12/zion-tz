import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../theme/app_colors.dart';
import 'grain_overlay.dart';
import 'silk_backdrop.dart';

/// The app's arrival screen: church mark rising out of the silk.
///
/// WHY THIS EXISTS
/// ---------------
/// `main()` launches Flutter within milliseconds and starts Firebase in the
/// background, so the member used to land on a bare canvas that filled in
/// piece by piece as auth, sync and audio answered. That is not a splash, it
/// is a blank page with a logo on it. This gives the launch a deliberate beat:
/// mark, name, then the surface dissolves into whichever screen is next
/// (onboarding or the home shell).
///
/// WHERE IT SHOWS
/// --------------
/// Only before the first meaningful frame. `main()` keeps calling `runApp`
/// immediately; `SayuniApp` renders this until `ChurchAuthService.isOnboarded`
/// is known, so it never delays startup — it fills it.
///
/// The Android launch window already shows the static mark from
/// `drawable/launch_background.xml`, so this continues from that image rather
/// than jumping to something unrelated.
class SayuniSplash extends StatelessWidget {
  /// Length of the scripted entrance. Exposed so the shell can hold the splash
  /// for exactly this long instead of guessing.
  const SayuniSplash({super.key});

  static const Duration entrance = Duration(milliseconds: 1500);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF04070F) : AppColors.canvasLight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SilkBackdrop(
            color: isDark ? const Color(0xFF0D2F6B) : const Color(0xFFDCE7FF),
            sheenColor: AppColors.gold,
            lightMode: !isDark,
            speed: 3,
            scale: 1.15,
            depth: isDark ? 0.62 : 0.42,
            sheen: 0.55,
            glow: 0.28,
            noiseIntensity: 1.6,
            intro: true,
          ),
          GrainOverlay(
            opacity: isDark ? 0.10 : 0.07,
            color: isDark ? Colors.white : Colors.black,
            density: 8,
          ),
          // Vignette: keeps the centre of the eye on the mark.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.1),
                radius: 0.95,
                colors: [
                  Colors.transparent,
                  (isDark ? Colors.black : Colors.white).withValues(alpha: 0.55),
                ],
                stops: const [0.45, 1.0],
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SplashMark(isDark: isDark),
                const SizedBox(height: 22),
                _SplashWord(isDark: isDark),
                const SizedBox(height: 10),
                _SplashRule(),
                const SizedBox(height: 14),
                _SplashSub(isDark: isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The mark: a gold ring that draws itself around the monogram, then settles
/// into a slow breath. Two beats, both under 900ms, so it never feels slow.
class _SplashMark extends StatelessWidget {
  final bool isDark;

  const _SplashMark({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 108,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF071022) : Colors.white,
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.30),
                  blurRadius: 30,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          CustomPaint(
            size: const Size(108, 108),
            painter: _RingPainter(color: AppColors.gold),
          ).animate().fadeIn(duration: 500.ms).scale(
                begin: const Offset(0.82, 0.82),
                end: const Offset(1, 1),
                duration: 900.ms,
                curve: Curves.easeOutQuint,
              ),
          Text(
            'ZJ',
            style: TextStyle(
              fontFamily: 'Cinzel',
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: isDark ? const Color(0xFFF7E7B6) : AppColors.primaryDark,
            ),
          ).animate().fadeIn(duration: 420.ms, delay: 220.ms).scale(
                begin: const Offset(0.7, 0.7),
                end: const Offset(1, 1),
                duration: 620.ms,
                delay: 220.ms,
                curve: Curves.easeOutBack,
              ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Color color;

  _RingPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = color.withValues(alpha: 0.55);
    canvas.drawArc(
      rect.deflate(3),
      -1.2,
      4.6,
      false,
      paint,
    );
    canvas.drawArc(
      rect.deflate(3),
      3.2,
      1.1,
      false,
      paint..color = color.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color;
}

class _SplashWord extends StatelessWidget {
  final bool isDark;

  const _SplashWord({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      'SAYUNI JERUSALEM',
      style: TextStyle(
        fontFamily: 'Cinzel',
        fontSize: 15,
        fontWeight: FontWeight.w800,
        letterSpacing: 5,
        color: isDark ? const Color(0xFFF2E5C2) : AppColors.primaryDark,
      ),
    )
        .animate()
        .fadeIn(duration: 620.ms, delay: 380.ms)
        .slideY(begin: 0.24, end: 0, duration: 620.ms, delay: 380.ms, curve: Curves.easeOutCubic)
        .then()
        .shimmer(duration: 1400.ms, color: AppColors.goldLight.withValues(alpha: 0.5));
  }
}

class _SplashRule extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 1.2,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: LinearGradient(
          colors: [
            AppColors.gold.withValues(alpha: 0),
            AppColors.gold.withValues(alpha: 0.9),
            AppColors.gold.withValues(alpha: 0),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 700.ms, delay: 620.ms);
  }
}

class _SplashSub extends StatelessWidget {
  final bool isDark;

  const _SplashSub({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      'Kanisa la Sayuni Yerusalemu',
      style: TextStyle(
        fontSize: 11.5,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w600,
        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.55),
      ),
    ).animate().fadeIn(duration: 700.ms, delay: 760.ms);
  }
}
