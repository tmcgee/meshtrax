/// MECP (Mesh Emergency Communication Protocol) encoder/decoder.
///
/// Implements the MECP v1.5.0 wire format: SPEC.md §6.1 (message, freetext
/// conventions, boundaries, claim order, Additional Validation) and §6.6
/// (canonical form), as checked by the v1.5.0 freetext conformance suite
/// (https://github.com/mecp-org/MECP/tree/v1.5.0/freetext).
library;

/// The protocol version whose conformance vectors this decoder passes.
const String protocolVersion = '1.5.0';

const int maxMessageBytes = 200;
const String prefix = 'MECP/';

/// Warning and error identifiers.
abstract final class Warnings {
  static const missingPrefix = 'missing_prefix';
  static const malformed = 'malformed';
  static const invalidSeverity = 'invalid_severity';
  static const invalidCode = 'invalid_code';
  static const invalidFreetext = 'invalid_freetext';
  static const overLimit = 'over_limit';
}

class Gps {
  final double lat;
  final double lon;
  const Gps(this.lat, this.lon);

  @override
  bool operator ==(Object other) =>
      other is Gps && other.lat == lat && other.lon == lon;
  @override
  int get hashCode => Object.hash(lat, lon);
  @override
  String toString() => 'Gps($lat, $lon)';
}

/// The freetext convention values of §6.1, null when not decoded.
class Extracted {
  /// App designator (scoped to any `U` code), as written.
  String? appDesignator;
  Gps? gps;

  /// Sender's local time, `HH:MM`.
  String? timestamp;

  /// Language hint, lowercase with `-` between subtags.
  String? language;

  /// Callsign, uppercase.
  String? callsign;

  /// Reference tag, lowercase, each run of `_`/`-` as one `-`.
  String? reference;

  /// Person count.
  int? pax;

  /// Duration in minutes (scoped to `R03`).
  int? duration;
}

class Decoded {
  final String raw;

  /// True when [raw] matches the §6.1 message pattern.
  bool valid = false;
  int? severity;
  final List<String> codes = [];
  bool isDrill = false;

  /// The freetext after the codes, or null when there is none.
  String? freetext;
  final Extracted extracted = Extracted();
  Decoded(this.raw);
}

class Encoded {
  final String message;
  final int byteLength;
  final bool overLimit;
  final List<String> warnings;
  const Encoded(this.message, this.byteLength, this.overLimit, this.warnings);
}

class Validation {
  final bool valid;
  final List<String> errors;
  final List<String> warnings;
  const Validation(this.valid, this.errors, this.warnings);
}

// ---------------------------------------------------------------------------
// Patterns (SPEC.md §6.1). Dart regexps work on UTF-16 code units; every
// boundary and forbidden character is in the BMP, so one code point is one
// code unit wherever these patterns look.

const _messagePattern =
    r'^MECP/([0-3])/([A-Z][0-9]{2}(?: [A-Z][0-9]{2})*)(?: ([^ \t\n\f\r\u0085\u2028\u2029](?:[^\n\f\r\u0085\u2028\u2029]*[^ \t\n\f\r\u0085\u2028\u2029])?))?$';
final _messageRe = RegExp(_messagePattern);

/// Boundary class B (§6.1 rule 4).
const _b = r'[\t\n\f\r ,.;:!?'
    "'"
    r'"()\[\]{}'
    r'\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000'
    r'\u060C\u061B\u061F\u06D4'
    r'\u00AB\u00BB\u2013\u2014\u2018-\u201D\u2026'
    r'\u3001\u3002\u300C-\u300F\u3010\u3011'
    r'\uFF01\uFF08\uFF09\uFF0C\uFF0E\uFF1A\uFF1B\uFF1F]';
final _bOne = RegExp('^$_b\$');

bool _isB(String ch) => _bOne.hasMatch(ch);
bool _isDigitAt(String s, int i) =>
    i >= 0 && i < s.length && s.codeUnitAt(i) >= 0x30 && s.codeUnitAt(i) <= 0x39;
String _at(String s, int i) => i >= 0 && i < s.length ? s[i] : '';

/// Decode order (§6.1 rule 5).
const decodeOrder = [
  'appDesignator',
  'gps',
  'timestamp',
  'language',
  'callsign',
  'reference',
  'pax',
  'duration',
];

/// A match of a wrapped convention pattern, with absolute offsets.
///
/// Each pattern below puts any prefix before the value's group 1 in a
/// capture group of its own, so the start of group 1 is known without
/// regexp match indices: [g1Start].
class _M {
  final RegExpMatch m;
  final int abs; // absolute start of the full match (boundary included)
  final int lo; // token start
  final int hi; // token end
  final int g1Start; // absolute start of the value's group 1
  final List<String?> g; // value groups: g[1], g[2]
  _M(this.m, this.abs, this.lo, this.hi, this.g1Start, this.g);
}

/// A convention pattern: [body] is inserted between `(?:^|B)` and `(?:B|$)`.
/// Group numbering inside [body]: 1 = leading boundary wrapper is not a
/// group; [pre] is the group number of the prefix before value group 1, or
/// null when value group 1 starts the token; [v1] and [v2] are the value
/// group numbers.
class _P {
  final RegExp re;
  final int? pre;
  final int v1;
  final int? v2;
  _P(String body, {this.pre, required this.v1, this.v2})
      : re = RegExp('(?:^|$_b)(?:$body)(?:$_b|\$)');
}

final _gps = _P(r'([+-]?[0-9]+\.[0-9]+), ?([+-]?[0-9]+\.[0-9]+)', v1: 1, v2: 2);
final _gpsBody = RegExp(r'^([+-]?[0-9]+\.[0-9]+), ?([+-]?[0-9]+\.[0-9]+)');
final _timestamp = _P(r'(@)([01]?[0-9]|2[0-3]):?([0-5][0-9])', pre: 1, v1: 2, v2: 3);
final _language = _P(r'(@)([A-Za-z]{2,3}(?:[-_][A-Za-z0-9]{2,8})*)', pre: 1, v1: 2);
final _callsign = _P(r'(~)([A-Za-z0-9]+(?:/[A-Za-z0-9]+)*)', pre: 1, v1: 2);
final _reference = _P(r'(#)([A-Za-z0-9_-]+)', pre: 1, v1: 2);
final _pax = _P(r'(0*)([1-9][0-9]*) ?[Pp][Aa][Xx]', pre: 1, v1: 2);
final _appDesignator = _P(r'^([a-z][a-z0-9-]{0,31})', v1: 1);

const _durationKinds = ['hm', 'h', 'min', 'd', 'bare'];
final _durations = [
  _P(r'((?:[Ee][Tt][Aa] ?)?)([0-9]+) ?[Hh] ?([0-9]+) ?[Mm][Ii][Nn]', pre: 1, v1: 2, v2: 3),
  _P(r'((?:[Ee][Tt][Aa] ?)?)([0-9]+) ?[Hh]', pre: 1, v1: 2),
  _P(r'((?:[Ee][Tt][Aa] ?)?)([0-9]+) ?[Mm][Ii][Nn]', pre: 1, v1: 2),
  _P(r'((?:[Ee][Tt][Aa] ?)?)([0-9]+) ?[Dd]', pre: 1, v1: 2),
  _P(r'^((?:[Ee][Tt][Aa] ?)?)([0-9]+)([.,][0-9]+)?', pre: 1, v1: 2, v2: 3),
];

/// First match of [p] that does not overlap [claimed] and passes [check]
/// (§6.1 rules 5–7). The search runs on the freetext from `pos`, so `^`
/// anchors there, and resumes after a failed token.
_M? _first(_P p, String t, Set<int> claimed, [bool Function(_M)? check]) {
  var pos = 0;
  while (pos <= t.length) {
    final slice = t.substring(pos);
    final m = p.re.firstMatch(slice);
    if (m == null) return null;
    final abs = pos + m.start;
    final full = m[0]!;
    final usedRightB = full.isNotEmpty && _isB(full[full.length - 1]);
    var lo = abs;
    var hi = abs + full.length;
    if (full.isNotEmpty && _isB(full[0])) lo += 1;
    if (hi > lo && usedRightB) hi -= 1;
    final resume = [abs + full.length - (usedRightB ? 1 : 0), abs + 1]
        .reduce((a, b) => a > b ? a : b);
    final g1Start = p.pre == null ? lo : lo + m[p.pre!]!.length;
    final r = _M(m, abs, lo, hi, g1Start, [null, m[p.v1], p.v2 == null ? null : m[p.v2!]]);
    var overlaps = false;
    for (var i = lo; i < hi; i++) {
      if (claimed.contains(i)) {
        overlaps = true;
        break;
      }
    }
    if (overlaps || (check != null && !check(r))) {
      pos = resume;
      continue;
    }
    return r;
  }
  return null;
}

/// Group 1 is the fractional part of a decimal (a digit and `.` or `,`
/// before it).
bool _isDecimalFraction(String t, int g1Start) {
  final before = _at(t, g1Start - 1);
  return (before == '.' || before == ',') && _isDigitAt(t, g1Start - 2);
}

final _clockHourBefore = RegExp(r'(?:^|[^0-9])([01]?[0-9]|2[0-3])$');
final _minuteValue = RegExp(r'^[0-5][0-9]$');

/// Group 1 is the minute field of an `H:MM` clock, with or without `@`.
bool _isColonClockMinutes(String t, int g1Start, String digits) {
  if (_at(t, g1Start - 1) != ':') return false;
  if (!_minuteValue.hasMatch(digits)) return false;
  return _clockHourBefore.hasMatch(t.substring(0, g1Start - 1));
}

String _normaliseReference(String tag) =>
    _asciiLower(tag).replaceAll(RegExp(r'[_-]+'), '-');
final _referenceEncode = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// ASCII-only, locale-independent case folding (§6.1 rule 5).
String _asciiLower(String s) => String.fromCharCodes(
    s.codeUnits.map((c) => c >= 0x41 && c <= 0x5A ? c + 0x20 : c));
String _asciiUpper(String s) => String.fromCharCodes(
    s.codeUnits.map((c) => c >= 0x61 && c <= 0x7A ? c - 0x20 : c));

int _toMinutes(String kind, _M m) {
  final a = int.parse(m.g[1]!);
  final b = m.g[2] != null && kind == 'hm' ? int.parse(m.g[2]!) : 0;
  switch (kind) {
    case 'hm':
      return a * 60 + b;
    case 'h':
      return a * 60;
    case 'd':
      return a * 1440;
    default:
      return a;
  }
}

class _Claim {
  final String name;
  final _M m;
  final Object value;
  _Claim(this.name, this.m, this.value);
}

_Claim? _decodeConvention(String name, String t, List<String> codes, Set<int> claimed) {
  switch (name) {
    case 'appDesignator':
      if (!codes.any((c) => c.startsWith('U'))) return null;
      final m = _first(_appDesignator, t, claimed);
      if (m == null || m.abs != 0) return null;
      return _Claim(name, m, m.g[1]!);
    case 'gps':
      final m = _first(_gps, t, claimed, (m) {
        final lat = double.parse(m.g[1]!);
        final lon = double.parse(m.g[2]!);
        return lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;
      });
      if (m == null) return null;
      return _Claim(name, m, Gps(double.parse(m.g[1]!), double.parse(m.g[2]!)));
    case 'timestamp':
      final m = _first(_timestamp, t, claimed);
      if (m == null) return null;
      return _Claim(name, m, '${m.g[1]!.padLeft(2, '0')}:${m.g[2]}');
    case 'language':
      final m = _first(_language, t, claimed);
      if (m == null) return null;
      return _Claim(name, m, _asciiLower(m.g[1]!).replaceAll('_', '-'));
    case 'callsign':
      final m = _first(_callsign, t, claimed, (m) => m.g[1]!.length <= 12);
      if (m == null) return null;
      return _Claim(name, m, _asciiUpper(m.g[1]!));
    case 'reference':
      final m = _first(_reference, t, claimed,
          (m) => _referenceEncode.hasMatch(_normaliseReference(m.g[1]!)));
      if (m == null) return null;
      return _Claim(name, m, _normaliseReference(m.g[1]!));
    case 'pax':
      final m = _first(_pax, t, claimed, (m) {
        // The guards apply to the whole number, leading zeros included.
        final numberStart = m.lo;
        final number = t.substring(numberStart, m.g1Start + m.g[1]!.length);
        if (_isDecimalFraction(t, numberStart)) return false;
        if (_isColonClockMinutes(t, numberStart, number)) return false;
        return true;
      });
      if (m == null) return null;
      return _Claim(name, m, int.parse(m.g[1]!));
    case 'duration':
      if (!codes.contains('R03')) return null;
      _M? best;
      String? bestKind;
      for (var i = 0; i < _durations.length; i++) {
        final kind = _durationKinds[i];
        // The bare number is a fallback, used only when no unit-bearing value matches.
        if (best != null && kind == 'bare') continue;
        final m = _first(_durations[i], t, claimed, (m) {
          if (_toMinutes(kind, m) < 1) return false;
          if (_isColonClockMinutes(t, m.g1Start, m.g[1]!)) return false;
          if (kind == 'bare') {
            if (m.g[2] != null) return false;
            final end = m.g1Start + m.g[1]!.length;
            final sep = _at(t, end);
            if ((sep == '.' || sep == ',') && _isDigitAt(t, end + 1)) return false;
            if (sep == ':' && RegExp(r'^[0-5][0-9]').hasMatch(t.substring(end + 1))) {
              return false;
            }
            return true;
          }
          return !_isDecimalFraction(t, m.g1Start);
        });
        // First by position; on a tie the earlier pattern wins.
        if (m != null && (best == null || m.abs < best.abs)) {
          best = m;
          bestKind = kind;
        }
      }
      if (best == null) return null;
      return _Claim(name, best, _toMinutes(bestKind!, best));
  }
  return null;
}

/// §6.1 decoder preprocessing: remove at most one trailing line ending.
String _stripLineEnding(String s) {
  if (s.endsWith('\r\n')) return s.substring(0, s.length - 2);
  if (s.endsWith('\n') || s.endsWith('\r')) return s.substring(0, s.length - 1);
  return s;
}

class _Decoding {
  final String severity;
  final List<String> codes;
  final String freetext;
  final List<_Claim> claims;
  final Set<int> claimed;
  _Decoding(this.severity, this.codes, this.freetext, this.claims, this.claimed);
}

_Decoding? _decodeClaims(String input) {
  final env = _messageRe.firstMatch(_stripLineEnding(input));
  if (env == null) return null;
  final codes = env[2]!.split(' ');
  final t = env[3] ?? '';
  final claims = <_Claim>[];
  final claimed = <int>{};
  for (final name in decodeOrder) {
    final c = _decodeConvention(name, t, codes, claimed);
    if (c == null) continue;
    claims.add(c);
    for (var i = c.m.lo; i < c.m.hi; i++) {
      claimed.add(i);
    }
  }
  return _Decoding(env[1]!, codes, t, claims, claimed);
}

bool isMecp(String s) => _messageRe.hasMatch(_stripLineEnding(s));

bool isCode(String t) => RegExp(r'^[A-Z][0-9]{2}$').hasMatch(t);

bool isBeacon(List<String> codes) => codes.contains('B01');
bool isBeaconAck(List<String> codes) => codes.contains('B02');
bool isBeaconCancel(List<String> codes) => codes.contains('B03');

/// Decodes [s] (§6.1). A string that is not an MECP message comes back with
/// `valid` false and nothing else set.
Decoded decode(String s) {
  final d = Decoded(s);
  final r = _decodeClaims(s);
  if (r == null) return d;
  d.valid = true;
  d.severity = int.parse(r.severity);
  d.codes.addAll(r.codes);
  d.isDrill = r.codes.contains('D01') || r.codes.contains('D02');
  d.freetext = r.freetext.isEmpty ? null : r.freetext;
  final x = d.extracted;
  for (final c in r.claims) {
    switch (c.name) {
      case 'appDesignator':
        x.appDesignator = c.value as String;
      case 'gps':
        x.gps = c.value as Gps;
      case 'timestamp':
        x.timestamp = c.value as String;
      case 'language':
        x.language = c.value as String;
      case 'callsign':
        x.callsign = c.value as String;
      case 'reference':
        x.reference = c.value as String;
      case 'pax':
        x.pax = c.value as int;
      case 'duration':
        x.duration = c.value as int;
    }
  }
  return d;
}

// ---------------------------------------------------------------------------
// Canonical form (§6.6)

/// One coordinate from its decimal string: rounded to 6 fractional digits,
/// half away from zero; no `+`, no leading zeros; trailing fractional zeros
/// removed, keeping one; no `-` on a value that rounds to zero.
String _canonicalCoordinate(String s) {
  var neg = false;
  if (s.startsWith('+') || s.startsWith('-')) {
    neg = s.startsWith('-');
    s = s.substring(1);
  }
  final dot = s.indexOf('.');
  var intPart = s.substring(0, dot);
  var frac = s.substring(dot + 1);
  var digits = BigInt.parse(intPart + frac.padRight(6, '0').substring(0, 6));
  if (frac.length > 6 && frac.codeUnitAt(6) >= 0x35) digits += BigInt.one;
  var str = digits.toString().padLeft(7, '0');
  intPart = str.substring(0, str.length - 6);
  frac = str.substring(str.length - 6).replaceFirst(RegExp(r'0+$'), '');
  if (frac.isEmpty) frac = '0';
  intPart = intPart.replaceFirst(RegExp(r'^0+(?=.)'), '');
  if (digits == BigInt.zero) neg = false;
  return '${neg ? '-' : ''}$intPart.$frac';
}

String _canonicalDuration(int minutes) {
  if (minutes % 1440 == 0) return '${minutes ~/ 1440}d';
  if (minutes % 60 == 0) return '${minutes ~/ 60}h';
  if (minutes > 60) return '${minutes ~/ 60}h${minutes % 60}min';
  return '${minutes}min';
}

String _canonicalConvention(_Claim c, String t) {
  switch (c.name) {
    case 'gps':
      final m = _gpsBody.firstMatch(t.substring(c.m.lo, c.m.hi))!;
      return '${_canonicalCoordinate(m[1]!)},${_canonicalCoordinate(m[2]!)}';
    case 'timestamp':
      return '@${(c.value as String).replaceFirst(':', '')}';
    case 'language':
      return '@${c.value}';
    case 'callsign':
      return '~${c.value}';
    case 'reference':
      return '#${c.value}';
    case 'pax':
      return '${c.value}pax';
    case 'duration':
      return _canonicalDuration(c.value as int);
    default:
      return c.value as String; // appDesignator
  }
}

final _spaceRun =
    RegExp('[\\t \\u00A0\\u1680\\u2000-\\u200A\\u202F\\u205F\\u3000]+');

/// The §6.6 canonical form of [s], or null if it is not an MECP message.
String? canonical(String s) {
  final r = _decodeClaims(s);
  if (r == null) return null;
  final buf = StringBuffer();
  for (var i = 0; i < r.freetext.length; i++) {
    if (!r.claimed.contains(i)) buf.write(r.freetext[i]);
  }
  var remaining = buf.toString().replaceAll(_spaceRun, ' ');
  if (remaining.startsWith(' ')) remaining = remaining.substring(1);
  if (remaining.endsWith(' ')) remaining = remaining.substring(0, remaining.length - 1);
  final sorted = [...r.codes]..sort();
  return [
    'MECP/${r.severity}/${sorted.join(' ')}',
    for (final c in r.claims) _canonicalConvention(c, r.freetext),
    if (remaining.isNotEmpty) remaining,
  ].join(' ');
}

// ---------------------------------------------------------------------------
// Encode and validate

int _utf8Length(String s) {
  var n = 0;
  for (final r in s.runes) {
    n += r < 0x80 ? 1 : r < 0x800 ? 2 : r < 0x10000 ? 3 : 4;
  }
  return n;
}

/// Builds `MECP/<severity>/<codes> [freetext]`. The result is transmittable
/// only when [Encoded.warnings] is empty: a message over 200 UTF-8 bytes, or
/// one that does not match the §6.1 message pattern, MUST NOT be sent.
Encoded encode(int severity, List<String> codes, [String? freetext]) {
  final warnings = <String>[];
  if (severity < 0 || severity > 3) warnings.add(Warnings.invalidSeverity);
  if (codes.isEmpty || codes.any((c) => !isCode(c))) warnings.add(Warnings.invalidCode);
  var message = '$prefix$severity/${codes.join(' ')}';
  if (freetext != null && freetext.isNotEmpty) message += ' $freetext';
  if (warnings.isEmpty && !_messageRe.hasMatch(message)) {
    warnings.add(Warnings.invalidFreetext);
  }
  final byteLength = _utf8Length(message);
  final over = byteLength > maxMessageBytes;
  if (over) warnings.add(Warnings.overLimit);
  return Encoded(message, byteLength, over, warnings);
}

/// Whether [s] is a conforming MECP message (§6.1 "Wire"). A well-formed
/// message over 200 bytes still decodes, so it is valid with a warning.
Validation validate(String s) {
  if (!s.startsWith(prefix)) {
    return const Validation(false, [Warnings.missingPrefix], []);
  }
  if (!_messageRe.hasMatch(s)) {
    return const Validation(false, [Warnings.malformed], []);
  }
  final warnings = <String>[];
  if (_utf8Length(s) > maxMessageBytes) warnings.add(Warnings.overLimit);
  return Validation(true, const [], warnings);
}
