import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Runs a real reachability check before a station is offered to the user.
///
/// WHY THIS EXISTS
/// ---------------
/// The radio screen looked like it was "loading forever" because the list it
/// was showing had never been tested. Three separate defects produced that:
///
///  1. The curated station list contains `http://` stream URLs
///     (stream.zeno.fm, streams.radio.co, ...). The release manifest sets
///     `usesCleartextTraffic="false"`, so on a signed device those players fail
///     *instantly* with a network-security exception. The row still renders,
///     the station is simply dead — which reads exactly like "it only loads".
///
///  2. `just_audio` reports a dead HTTP stream asynchronously, often with an
///     error the UI never surfaced. There was nothing to distinguish "buffering
///     a slow stream" from "this URL will never play".
///
///  3. Stations in the radio-browser directory are crowd-sourced. A large
///     fraction are offline; `hidebroken=true` on the query is a hint, not a
///     guarantee, because the directory's own check runs on its own schedule.
///
/// So this class does the only thing that actually answers "does this station
/// work" — it asks the stream. A shallow HTTP request with a Range header reads
/// the response headers only; we do not download audio. A station that answers
/// 200/206 with an audio content-type is playable. One that times out, 404s, or
/// answers with HTML (a dead landing page) is not.
class StreamProbe {
  final bool isReachable;
  final Duration? latency;

  /// The reason a station is unusable, for the UI to show honestly. Null when
  /// [isReachable] is true.
  final String? reason;

  const StreamProbe._(this.isReachable, {this.latency, this.reason});

  static const _playableAudioTypes = <String>[
    'audio/',
    'application/ogg',
    'application/octet-stream', // many ICY servers are sloppy about this
    'video/mp2t', // HLS
    'application/vnd.apple.mpegurl',
    'application/x-mpegurl',
    'text/plain', // some Shoutcast servers serve the playlist this way
  ];

  /// Requests the first bytes of [url] and decides whether it is a real stream.
  ///
  /// [timeout] is deliberately short. A gospel radio stream that cannot produce
  /// response headers in three seconds is not going to be pleasant to listen to
  /// even if it eventually starts.
  static Future<StreamProbe> check(
    String url, {
    Duration timeout = const Duration(seconds: 3),
    http.Client? client,
  }) async {
    final started = DateTime.now();
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      return const StreamProbe._(false, reason: 'Anwani si sahihi');
    }

    // The whole point: a cleartext stream cannot work on a release build.
    // Say so plainly instead of letting the player fail cryptically.
    if (uri.scheme == 'http') {
      return const StreamProbe._(
        false,
        reason: 'Stesheni inatumia HTTP isiyo salama — haifanyi kazi kwenye '
            'toleo la release',
      );
    }

    final ownClient = client == null;
    final c = client ?? http.Client();
    try {
      // GET with a byte range rather than HEAD: several ICY/Shoutcast servers
      // implement HEAD badly or not at all and answer 405, which would look
      // like a dead station.
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'SayuniApp/1.0 (church radio probe)'
        ..headers['Icy-MetaData'] = '0'
        ..headers['Range'] = 'bytes=0-1';

      final streamed = await c.send(request).timeout(timeout);
      final status = streamed.statusCode;

      final latency = DateTime.now().difference(started);

      // 200 or 206 = the stream answered. 3xx is followed by the client.
      if (status != 200 && status != 206) {
        await streamed.stream.listen(null).cancel();
        return StreamProbe._(
          false,
          latency: latency,
          reason: 'Stesheni haijibu (HTTP $status)',
        );
      }

      final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
      final looksPlayable = _playableAudioTypes.any(contentType.contains);

      // An HTML response means we hit a web page, not a stream — a very common
      // failure mode for expired radio-browser entries.
      if (contentType.contains('text/html')) {
        await streamed.stream.listen(null).cancel();
        return StreamProbe._(
          false,
          latency: latency,
          reason: 'Kiungo kinaelekea ukurasa wa wavuti, sio kituo',
        );
      }

      // Drain exactly one byte and hang up. We must not consume the audio.
      final subscription = streamed.stream.listen(null);
      await subscription.cancel();

      if (!looksPlayable && contentType.isNotEmpty) {
        return StreamProbe._(
          false,
          latency: latency,
          reason: 'Aina ya maudhui haitambuliki ($contentType)',
        );
      }

      return StreamProbe._(true, latency: latency);
    } on TimeoutException {
      return StreamProbe._(
        false,
        latency: DateTime.now().difference(started),
        reason: 'Stesheni imechelewa kupita sekunde ${timeout.inSeconds}',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('StreamProbe failed for $url: $e');
      return StreamProbe._(
        false,
        latency: DateTime.now().difference(started),
        reason: 'Imeshindwa kuunganisha',
      );
    } finally {
      if (ownClient) c.close();
    }
  }

  /// Resolves the country/city of a stream host, used only for display.
  ///
  /// Deliberately not an IP-geolocation call: that would be a network request
  /// per station for a cosmetic label, and it would leak the user's interest in
  /// a station to a third party. The radio-browser payload already carries
  /// country metadata; use that.
  static String describeLatency(Duration? latency) {
    if (latency == null) return '';
    if (latency.inMilliseconds < 400) return 'Haraka';
    if (latency.inMilliseconds < 1200) return 'Wastani';
    return 'Polepole';
  }
}

/// A station that has been verified to answer.
class VerifiedStation {
  final String id;
  final String name;
  final String streamUrl;
  final String? favicon;
  final String? country;
  final String? tags;
  final Duration? latency;
  final bool isCurated;

  const VerifiedStation({
    required this.id,
    required this.name,
    required this.streamUrl,
    this.favicon,
    this.country,
    this.tags,
    this.latency,
    this.isCurated = false,
  });

  String get healthLabel => StreamProbe.describeLatency(latency);
}

/// Probes a list of candidate URLs and returns only the ones that answer.
///
/// Runs with a bounded concurrency (default 6) so a tab with 40 stations does
/// not open 40 sockets at once on a mobile connection — that alone can make
/// every probe time out and produce a false "all stations are broken".
class StationVerifier {
  final int concurrency;
  final Duration timeout;
  final http.Client? client;

  StationVerifier({
    this.concurrency = 6,
    this.timeout = const Duration(seconds: 3),
    this.client,
  });

  /// Probes every entry and partitions the result.
  ///
  /// [onResult] is called as each station resolves, so the UI can fill in
  /// progressively instead of waiting for the slowest station in the list.
  Future<VerifyResult> verify(
    List<VerifiedStation> candidates, {
    void Function(VerifiedStation station, StreamProbe probe)? onResult,
  }) async {
    final reachable = <VerifiedStation>[];
    final unreachable = <MapEntry<VerifiedStation, StreamProbe>>[];

    // Copy so the caller's list is not mutated while iterating.
    final queue = List<VerifiedStation>.from(candidates);

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final station = queue.removeAt(0);
        final probe = await StreamProbe.check(
          station.streamUrl,
          timeout: timeout,
          client: client,
        );
        if (probe.isReachable) {
          reachable.add(VerifiedStation(
            id: station.id,
            name: station.name,
            streamUrl: station.streamUrl,
            favicon: station.favicon,
            country: station.country,
            tags: station.tags,
            latency: probe.latency,
            isCurated: station.isCurated,
          ));
        } else {
          unreachable.add(MapEntry(station, probe));
        }
        onResult?.call(station, probe);
      }
    }

    await Future.wait(
      List.generate(concurrency.clamp(1, 12), (_) => worker()),
    );

    // Fastest first — the ones that answer quickest are the pleasant listens.
    reachable.sort((a, b) =>
        (a.latency?.inMilliseconds ?? 9999)
            .compareTo(b.latency?.inMilliseconds ?? 9999));

    return VerifyResult(reachable: reachable, unreachable: unreachable);
  }
}

class VerifyResult {
  final List<VerifiedStation> reachable;
  final List<MapEntry<VerifiedStation, StreamProbe>> unreachable;

  const VerifyResult({required this.reachable, required this.unreachable});

  bool get isEmpty => reachable.isEmpty;

  /// Human-readable summary for an empty state that is not a lie.
  String get summary {
    if (reachable.isNotEmpty) return '';
    if (unreachable.isEmpty) return 'Hakuna vituo vilivyopatikana.';
    return 'Vituo ${unreachable.length} vilijaribiwa, hakuna kilichojibu. '
        'Angalia muunganisho wako wa intaneti.';
  }
}

/// Encodes/decodes the small cache of verified stations.
///
/// Verification costs a network round trip per station. Re-probing all of them
/// on every visit would make the screen feel slow even when everything works,
/// so a verified list is kept for [ttl]. After that it is re-checked, because a
/// stream that worked yesterday may be gone today.
class VerifyCache {
  final Duration ttl;
  final Map<String, _CacheEntry> _entries = {};

  VerifyCache({this.ttl = const Duration(hours: 6)});

  List<VerifiedStation>? read(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.storedAt) > ttl) {
      _entries.remove(key);
      return null;
    }
    return entry.stations;
  }

  void write(String key, List<VerifiedStation> stations) {
    _entries[key] = _CacheEntry(stations, DateTime.now());
  }

  void clear() => _entries.clear();

  /// Serialised form for `SharedPreferences`, so the cache survives a restart.
  static String encode(List<VerifiedStation> stations) {
    return jsonEncode(stations
        .map((s) => {
              'id': s.id,
              'name': s.name,
              'url': s.streamUrl,
              'icon': s.favicon,
              'country': s.country,
              'tags': s.tags,
              'ms': s.latency?.inMilliseconds,
              'curated': s.isCurated,
            })
        .toList());
  }

  static List<VerifiedStation>? decode(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return null;
      return list
          .whereType<Map<String, dynamic>>()
          .map((m) => VerifiedStation(
                id: m['id']?.toString() ?? '',
                name: m['name']?.toString() ?? 'Bila Jina',
                streamUrl: m['url']?.toString() ?? '',
                favicon: m['icon']?.toString(),
                country: m['country']?.toString(),
                tags: m['tags']?.toString(),
                latency: m['ms'] == null
                    ? null
                    : Duration(milliseconds: (m['ms'] as num).toInt()),
                isCurated: m['curated'] == true,
              ))
          .where((s) => s.streamUrl.isNotEmpty)
          .toList();
    } catch (_) {
      return null;
    }
  }
}

class _CacheEntry {
  final List<VerifiedStation> stations;
  final DateTime storedAt;
  _CacheEntry(this.stations, this.storedAt);
}
