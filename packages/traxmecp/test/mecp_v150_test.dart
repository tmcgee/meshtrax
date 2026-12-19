import 'dart:convert';
import 'dart:io';

import 'package:traxmecp/traxmecp.dart' as mecp;
import 'package:test/test.dart';

// MECP v1.5.0 freetext conformance suite, pinned from
// https://github.com/mecp-org/MECP/tree/v1.5.0/freetext (CC0).
List<dynamic> _load(String name) =>
    jsonDecode(File('test/mecp-v1.5.0/$name').readAsStringSync()) as List<dynamic>;

/// Every convention value decoded, keyed as in tests.json, or null when the
/// input is not an MECP message.
Map<String, Object?>? decodedJson(String input) {
  final d = mecp.decode(input);
  if (!d.valid) return null;
  final x = d.extracted;
  return {
    if (x.appDesignator != null) 'appDesignator': x.appDesignator,
    if (x.gps != null) 'gps': {'lat': x.gps!.lat, 'lon': x.gps!.lon},
    if (x.timestamp != null) 'timestamp': x.timestamp,
    if (x.language != null) 'language': x.language,
    if (x.callsign != null) 'callsign': x.callsign,
    if (x.reference != null) 'reference': x.reference,
    if (x.pax != null) 'pax': x.pax,
    if (x.duration != null) 'duration': x.duration,
  };
}

/// expect with null values dropped: `"x": null` means x is not decoded.
Map<String, Object?>? expected(Object? e) {
  if (e == null) return null;
  final m = Map<String, Object?>.from(e as Map);
  m.removeWhere((_, v) => v == null);
  if (m['gps'] is Map) {
    final g = m['gps'] as Map;
    m['gps'] = {'lat': (g['lat'] as num).toDouble(), 'lon': (g['lon'] as num).toDouble()};
  }
  return m;
}

void main() {
  test('pinned suite is v${mecp.protocolVersion}', () {
    final manifest = jsonDecode(File('test/mecp-v1.5.0/manifest.json').readAsStringSync());
    expect(manifest['protocolVersion'], mecp.protocolVersion);
  });

  group('decode (tests.json)', () {
    for (final c in _load('tests.json')) {
      test(c['title'], () {
        expect(decodedJson(c['input'] as String), equals(expected(c['expect'])));
      });
    }
  });

  group('canonical (canonical.json)', () {
    for (final c in _load('canonical.json')) {
      test(c['title'], () {
        final input = c['input'] as String;
        final want = c['canonical'] as String?;
        expect(mecp.canonical(input), want);
        if (want == null) return;
        expect(decodedJson(want), equals(decodedJson(input)), reason: 'decodes like the input');
        expect(mecp.canonical(want), want, reason: 'stable on re-encode');
      });
    }
  });
}
