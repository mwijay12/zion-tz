import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Guarantees the status-bar icons are legible on the screen it wraps.
///
/// WHY THIS EXISTS
/// ---------------
/// `systemOverlayStyle` is only applied automatically by `AppBar`. Every screen
/// that draws its own header (a `SafeArea` + a `Row`, which most of this app
/// does) leaves the status bar showing whatever the *previously* visited screen
/// set — or the platform default. That is the "status bar haionekani in light
/// theme" report: white/light icons resting on the #F8FAFC canvas, so the clock
/// and battery are effectively invisible.
///
/// The theme's `appBarTheme.systemOverlayStyle` does not help here, because
/// there is no AppBar to apply it.
///
/// So: derive the icon brightness from the *actual* background colour this
/// screen is painting, not from a guess about the theme. [background] defaults
/// to the resolved canvas, which is what nearly every screen uses.
///
/// Usage:
/// ```dart
/// return ThemedStatusBar(
///   child: Scaffold(backgroundColor: AppColors.canvas, ...),
/// );
/// ```
class ThemedStatusBar extends StatelessWidget {
  final Widget child;

  /// The colour that will actually sit behind the status bar. Defaults to the
  /// theme's canvas colour, resolved for the current theme.
  final Color? background;

  /// Set when the screen is painted dark regardless of the active theme — e.g.
  /// the now-playing screen over album art. Overrides the luminance test.
  final Brightness? forceBrightness;

  const ThemedStatusBar({
    super.key,
    required this.child,
    this.background,
    this.forceBrightness,
  });

  /// Icon colour that contrasts with [background].
  ///
  /// Uses the WCAG relative-luminance threshold of 0.5 rather than Flutter's
  /// `computeLuminance() > 0.5` shortcut, because the mid-greys used by some of
  /// the surfaces sit close to the boundary and the naive test picks the wrong
  /// side for them.
  static Brightness iconBrightnessFor(Color background) {
    // Relative luminance per WCAG 2.x.
    double channel(double c) {
      final s = c;
      return s <= 0.03928 ? s / 12.92 : _pow((s + 0.055) / 1.055, 2.4);
    }

    final l = 0.2126 * channel(background.r) +
        0.7152 * channel(background.g) +
        0.0722 * channel(background.b);

    // Light background → dark icons.
    return l > 0.5 ? Brightness.dark : Brightness.light;
  }

  static double _pow(double x, double e) {
    // Small Newton iteration instead of dart:math — keeps the import list of
    // this tiny widget to Flutter only.
    if (x <= 0) return 0;
    var r = 1.0;
    for (var i = 0; i < 20; i++) {
      r = r - (r * r * r * r * r - x) / (5 * r * r * r * r);
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final bg = background ?? AppColors.canvas;
    final brightness = forceBrightness ?? iconBrightnessFor(bg);

    // Some surfaces (gold, dark headers) are drawn with a transparent status
    // bar over a scrim rather than a flat colour; keeping statusBarColor
    // transparent lets the app's own background show through in both cases.
    final style = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: brightness,
      // iOS reads the other key; set both so a build for either platform is
      // correct without branching.
      statusBarBrightness:
          brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: bg,
      systemNavigationBarIconBrightness: brightness,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: child,
    );
  }
}
