import 'dart:convert';
import 'dart:io';

import 'package:traxmecp/traxmecp.dart' as mecp;
import 'package:test/test.dart';

// MECP v1.6.1 freetext conformance suite, pinned from
// https://github.com/mecp-org/MECP/tree/v1.6.1/freetext (CC0).
final _cases = jsonDecode(File('test/mecp-v1.6.1/tests.json').readAsStringSync())
    as List<dynamic>;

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
    final manifest = jsonDecode(File('test/mecp-v1.6.1/manifest.json').readAsStringSync());
    expect(manifest['protocolVersion'], mecp.protocolVersion);
  });

  group('decode', () {
    for (final c in _cases) {
      test(c['title'], () {
        final input = c['input'] as String;
        expect(decodedJson(input), equals(expected(c['expect'])));
        final message = c['message'] as Map?;
        final d = mecp.decode(input);
        expect(d.valid, message != null);
        if (message == null) return;
        expect(d.severity, message['severity']);
        expect(d.codes, message['codes']);
      });
    }
  });

  group('canonical', () {
    for (final c in _cases) {
      test(c['title'], () {
        final input = c['input'] as String;
        final want = c['canonical'] as String?;
        expect(mecp.canonical(input), want);
        if (want == null) return;
        // The canonical form rounds a position to 6 decimals (§6.6).
        final from = decodedJson(input)!..remove('gps');
        final to = decodedJson(want)!..remove('gps');
        expect(to, equals(from), reason: 'decodes like the input');
        expect(mecp.canonical(want), want, reason: 'stable on re-encode');
      });
    }
  });

  test('a number too large to parse is capped', () {
    const cap = 0x7FFFFFFF;
    const huge = '99999999999999999999';
    expect(mecp.decode('MECP/1/S01 ${huge}pax').extracted.pax, cap);
    for (final eta in [
      '${huge}min',
      '${huge}h',
      '${huge}h5min',
      '1h${huge}min',
      '${huge}d',
      huge,
    ]) {
      expect(mecp.decode('MECP/2/R03 $eta').extracted.duration, cap, reason: eta);
    }
  });
}
