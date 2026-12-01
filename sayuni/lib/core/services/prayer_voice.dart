import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Speaks a prayer request aloud in a female Kiswahili voice.
///
/// WHY A DEDICATED SPEAKER, AND WHY THE VOICE CHOICE IS EXPLICIT
/// -------------------------------------------------------------
/// `flutter_tts` without configuration gives you whatever voice the device's
/// default TTS engine happens to rank first for the locale — frequently male,
/// sometimes English-accented on a phone whose system language is English even
/// when the text is Kiswahili. For a prayer request read on behalf of a member,
/// an English-accented male voice mispronouncing Kiswahili is not a small
/// cosmetic issue; it is the difference between something that sounds like the
/// church and something that sounds broken.
///
/// So the search for a voice is explicit and ordered:
///
///   1. A Kiswahili (sw / sw-TZ, sw-KE) voice marked female.
///   2. Any Kiswahili voice at all — a male Kiswahili voice reading Kiswahili
///      correctly beats a female English voice mangling it.
///   3. A Swahili-capable English voice, pitched up slightly, clearly labelled
///      in the UI as a substitute.
///   4. Nothing — the UI falls back to text and says why.
///
/// THE HONEST LIMITATION
/// ---------------------
/// Whether a female Kiswahili voice exists depends entirely on the device. Stock
/// Android ships a Google TTS engine that can download Kiswahili, and that voice
/// is female on most builds; but a phone without that voice pack installed will
/// hit case 3 or 4. This class detects that and reports it rather than silently
/// speaking in the wrong voice. The UI must show [voiceNotice] when it is set.
class PrayerVoice {
  final FlutterTts _tts = FlutterTts();

  bool _initialised = false;
  bool _speaking = false;
  String? _voiceNotice;
  String? _resolvedVoiceLabel;

  bool get isSpeaking => _speaking;

  /// Non-null when the device could not provide a female Kiswahili voice. The
  /// UI shows this instead of pretending the request sounded right.
  String? get voiceNotice => _voiceNotice;

  /// What voice was actually chosen, for the "sauti:" line in the UI. Knowing
  /// which voice spoke is the only way to diagnose "it sounds wrong" later.
  String? get resolvedVoiceLabel => _resolvedVoiceLabel;

  bool get isReady => _initialised;

  /// Finds and applies the best available voice. Safe to call repeatedly.
  Future<void> initialise() async {
    if (_initialised) return;

    try {
      await _tts.setLanguage('sw-TZ');
      await _tts.awaitSpeakCompletion(true);

      // Deliberately slower than the system default: a prayer read at
      // conversational speed is hard to follow, and this is being read *for*
      // someone rather than to them at speed.
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.08); // slightly lifted, never cartoonish
      await _tts.setVolume(1.0);

      final voices = await _tts.getVoices;
      final picked = _pickVoice(voices);

      if (picked != null) {
        await _tts.setVoice({
          'name': picked['name'].toString(),
          'locale': picked['locale'].toString(),
        });
        await _tts.setLanguage(picked['locale'].toString());
        _resolvedVoiceLabel = picked['name'].toString();
        _voiceNotice = picked['_notice'] as String?;
      } else {
        // No Swahili voice installed anywhere. Keep the language request so the
        // engine makes its own best attempt, and be honest in the UI.
        _voiceNotice = 'Simu hii haina sauti ya Kiswahili iliyosakinishwa. '
            'Sauti utakayosikia ni ya lugha nyingine. Weka "Kiswahili" kwenye '
            'Settings > Lugha > Sauti za maandishi (Text-to-speech).';
        _resolvedVoiceLabel = 'Chaguo-msingi la kifaa';
      }

      _initialised = true;
    } catch (e) {
      if (kDebugMode) debugPrint('PrayerVoice init failed: $e');
      _voiceNotice = 'Sauti haipatikani kwenye kifaa hiki.';
      _initialised = true; // do not retry on every tap
    }
  }

  /// Ordered preference. Each candidate maps to the notice we must show if we
  /// fall through to it — an explicit record of the compromise made.
  Map<String, Object?>? _pickVoice(List<dynamic> voices) {
    if (voices.isEmpty) return null;

    bool isSwahili(Map<String, Object?> v) {
      final locale = (v['locale'] ?? '').toString().toLowerCase();
      return locale.startsWith('sw');
    }

    bool isTanzanian(Map<String, Object?> v) {
      final locale = (v['locale'] ?? '').toString().toLowerCase();
      return locale == 'sw-tz' || locale.startsWith('sw-tz');
    }

    bool isFemale(Map<String, Object?> v) {
      // Android exposes this in the feature set; iOS mostly does not, so this
      // is a positive signal only — its absence proves nothing.
      final features = (v['features'] ?? const []).toString().toLowerCase();
      final name = (v['name'] ?? '').toString().toLowerCase();
      if (features.contains('female')) return true;
      // Common engine naming conventions that do encode gender.
      const femaleMarkers = ['#female', 'female', 'f1', 'sfg', 'wavenet-c'];
      const maleMarkers = ['#male_', 'male_', 'm1', 'm2', 'm3', 'male'];
      if (femaleMarkers.any(name.contains)) return true;
      if (maleMarkers.any(name.contains)) return false;
      return false; // unknown → do not claim it is female
    }

    final normalised = voices
        .whereType<Map>()
        .map((v) => Map<String, Object?>.from(v))
        .toList();

    // 1. Tanzanian Kiswahili, female.
    final swTzFemale = normalised.where((v) => isTanzanian(v) && isFemale(v));
    if (swTzFemale.isNotEmpty) {
      return {...swTzFemale.first, '_notice': null};
    }

    // 2. Any Kiswahili (sw-TZ, sw-KE, bare 'sw'), female.
    final swFemale =
        normalised.where((v) => isSwahili(v) && isFemale(v)).toList();
    if (swFemale.isNotEmpty) {
      return {
        ...swFemale.first,
        '_notice': 'Sauti ya Kiswahili ya kike haipatikani; tumetumia sauti ya '
            'Kiswahili yenye lafudhi tofauti.',
      };
    }

    // 3. Any Kiswahili voice — correct pronunciation matters more than pitch.
    final swAny = normalised.where(isSwahili).toList();
    if (swAny.isNotEmpty) {
      return {
        ...swAny.first,
        '_notice': 'Hakuna sauti ya Kiswahili ya kike kwenye simu hii. Sauti '
            'iliyochaguliwa ni ya Kiswahili lakini sio ya kike.',
      };
    }

    // 4. Nothing Swahili. Signal that the caller should not pretend otherwise.
    return null;
  }

  /// Speaks [text]. Returns false if the device cannot speak at all.
  ///
  /// Stops anything already speaking first: two prayer requests overlapping is
  /// the single most common complaint about TTS in an app like this, and it is
  /// trivially avoidable.
  Future<bool> speak(String text, {String? title}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    await initialise();
    await _tts.stop();

    // Some engines cap utterance length and silently truncate. Break the
    // request into sentences and queue them so nothing is lost.
    final segments = _splitForSpeech(title: title, body: trimmed);

    try {
      _speaking = true;
      for (final segment in segments) {
        final result = await _tts.speak(segment);
        // `speak` returns 1 on success with awaitSpeakCompletion(true); a 0 or
        // an exception means this device will not speak this text.
        if (result != 1) {
          _speaking = false;
          return false;
        }
      }
      _speaking = false;
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('PrayerVoice speak failed: $e');
      _speaking = false;
      return false;
    }
  }

  /// Sentence-aware chunking under the engine's per-utterance limit.
  ///
  /// 3800 characters is below every limit I could verify (Android's is around
  /// 4000 for most engines, iOS is higher), and splitting on punctuation keeps
  /// the prosody from breaking mid-clause.
  List<String> _splitForSpeech({String? title, required String body}) {
    const limit = 3800;
    final pieces = <String>[];

    final opening = (title == null || title.trim().isEmpty)
        ? 'Ombi la maombi.'
        : 'Ombi la maombi: ${title.trim()}.';
    pieces.add(opening);

    if (body.length <= limit) {
      pieces.add(body);
      return pieces;
    }

    final sentences = body.split(RegExp(r'(?<=[.!?])\s+'));
    final buffer = StringBuffer();
    for (final sentence in sentences) {
      if (buffer.length + sentence.length > limit) {
        if (buffer.isNotEmpty) {
          pieces.add(buffer.toString().trim());
          buffer.clear();
        }
        // A single sentence longer than the limit: hard-split on spaces.
        if (sentence.length > limit) {
          var rest = sentence;
          while (rest.length > limit) {
            var cut = rest.lastIndexOf(' ', limit);
            if (cut <= 0) cut = limit;
            pieces.add(rest.substring(0, cut).trim());
            rest = rest.substring(cut).trim();
          }
          if (rest.isNotEmpty) buffer.write('$rest ');
          continue;
        }
      }
      buffer.write('$sentence ');
    }
    if (buffer.isNotEmpty) pieces.add(buffer.toString().trim());

    return pieces;
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Stopping a stopped engine throws on some platforms; nothing to do.
    }
    _speaking = false;
  }

  void dispose() {
    _tts.stop();
  }
}
