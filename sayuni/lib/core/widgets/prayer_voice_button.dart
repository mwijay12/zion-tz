import 'package:flutter/material.dart';

import '../services/prayer_voice.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/haptics.dart';

/// "Sikiliza ombi" — reads a prayer request aloud in a female Kiswahili voice.
///
/// The button is honest about three states the device can actually be in:
///
///   idle        → prompts to listen
///   speaking    → offers stop, and shows a live progress wave
///   unavailable → explains *why* (no Swahili voice, TTS engine missing) and
///                 offers to open the device's TTS settings
///
/// When the resolved voice is not the ideal one, [PrayerVoice.voiceNotice] is
/// surfaced as a one-line caveat under the button rather than being hidden.
/// A church app that says "this is read in a male voice because your phone has
/// no female Kiswahili voice" is more trustworthy than one that stays silent and
/// lets the member wonder whether the app is broken.
class PrayerVoiceButton extends StatefulWidget {
  /// The text to read. Usually the prayer request body.
  final String text;

  /// Optional title, spoken first so the listener knows whose request this is.
  final String? title;

  /// Visual variant: a full-width card action, or a compact icon button for
  /// dense list rows.
  final bool compact;

  const PrayerVoiceButton({
    super.key,
    required this.text,
    this.title,
    this.compact = false,
  });

  @override
  State<PrayerVoiceButton> createState() => _PrayerVoiceButtonState();
}

class _PrayerVoiceButtonState extends State<PrayerVoiceButton>
    with SingleTickerProviderStateMixin {
  final PrayerVoice _voice = PrayerVoice();
  late final AnimationController _pulse;
  bool _speaking = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    // Warm the voice up so the first tap is not a two-second silence while the
    // engine enumerates voices.
    _voice.initialise().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _voice.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    AppHaptics.selectionClick();

    if (_speaking) {
      await _voice.stop();
      _pulse.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }

    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    final ok = await _voice.speak(widget.text, title: widget.title);

    if (!mounted) return;
    setState(() {
      _busy = false;
      _speaking = ok;
      if (!ok) {
        _error = 'Sauti haikuanza. Angalia kama simu yako ina injini ya '
            'kusoma maandishi (Text-to-speech).';
      }
    });

    if (ok) {
      _pulse.repeat(reverse: true);
      // The speaker stops itself when the last segment finishes; poll the flag
      // rather than awaiting indefinitely.
      _watchForCompletion();
    }
  }

  void _watchForCompletion() {
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      if (!_voice.isSpeaking) {
        _pulse.stop();
        setState(() => _speaking = false);
      } else {
        _watchForCompletion();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final notice = _voice.voiceNotice;

    if (widget.compact) {
      return IconButton(
        onPressed: _toggle,
        tooltip: _speaking ? 'Simamisha' : 'Sikiliza ombi',
        icon: Icon(
          _speaking ? Icons.stop_circle_outlined : Icons.headphones_rounded,
          color: _speaking ? AppColors.gold : AppColors.textSecondary,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final glow = _speaking ? 0.35 + (_pulse.value * 0.25) : 0.0;
            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  if (_speaking)
                    BoxShadow(
                      color: AppColors.gold.withValues(alpha: glow),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                ],
              ),
              child: child,
            );
          },
          child: Material(
            color: _speaking
                ? AppColors.gold.withValues(alpha: 0.14)
                : AppColors.surfaceLow,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _busy ? null : _toggle,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_busy)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.gold,
                        ),
                      )
                    else
                      Icon(
                        _speaking
                            ? Icons.stop_circle_rounded
                            : Icons.headphones_rounded,
                        size: 20,
                        color: AppColors.gold,
                      ),
                    const SizedBox(width: 10),
                    Text(
                      _busy
                          ? 'Inaandaa sauti...'
                          : _speaking
                              ? 'Simamisha usomaji'
                              : 'Sikiliza ombi',
                      style: AppTypography.labelMedium(color: AppColors.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    notice,
                    style: AppTypography.bodySmall(
                        color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 2),
            child: Text(
              _error!,
              style: AppTypography.bodySmall(color: AppColors.error),
            ),
          ),
      ],
    );
  }
}
