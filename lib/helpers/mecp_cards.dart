import 'dart:ui' show Locale;

import 'package:latlong2/latlong.dart';
import 'package:mecp/mecp.dart' as mecp;
import 'package:traxmecp/traxmecp.dart';

import '../l10n/app_localizations.dart';
import 'message_facts.dart';
import 'structured_message.dart';

/// What an MECP card keeps of the line it came from.
class MecpInfo {
  /// The line as sent, `MECP/...`. Shown on the card and sent on as is.
  final String raw;

  /// Whether the card notifies like an ordinary message.
  final bool notifies;

  /// Whether the card pins.
  final bool pins;

  /// The category letter its icon goes by: the first code's that isn't a
  /// drill code, so a drill shows what it is a drill of.
  final String? category;

  const MecpInfo({
    required this.raw,
    required this.notifies,
    required this.pins,
    this.category,
  });
}

/// Reads MECP (Mesh Emergency Communication Protocol) lines into the cards
/// MeshTrax already has. Nothing here sends MECP.
///
/// - A MAYDAY with a position is an SOS.
/// - A MAYDAY without one, or an URGENT, is an alert.
/// - A SAFETY is a notice.
/// - A ROUTINE, or a reply ([isReply]), is a notice that never pins.
/// - A drill or test (any D code) is never an SOS, whatever its severity: it
///   is a test card. D01 and D02 notify; D03 and D05 don't.
/// - D04 (sent in error) and B03 (I am OK) cancel the sender's earlier MECP
///   card, an SOS or an alert. B03 notifies, D04 doesn't. B03 in a drill is
///   part of the drill and cancels nothing.
///
/// Alerts and notices pin for [life] at most. All of a sender's MECP alerts
/// and notices share [alertId], so the newest replaces the older ones.
abstract final class MecpCards {
  /// Off in the settings: MECP lines stay plain text.
  static bool enabled = false;

  /// The MECP language pack cards and the composer read in: the app's
  /// language, or English when MECP has no pack for it.
  static Codebook book = Codebook.english;

  /// Follows the app's language, [tag] such as `de` or `zh`.
  static void setLanguage(String tag) {
    final next = Codebook.forLanguage(tag);
    final words = _wordsFor(tag);
    if (identical(next, book) && identical(words, _words)) return;
    book = next;
    _words = words;
    MessageFacts.clear();
  }

  /// The app's texts the conventions read in: people, ETA, at, callsign.
  static AppLocalizations _words = _wordsFor('en');

  /// The app's texts in [tag]'s language, English when the app has none.
  static AppLocalizations _wordsFor(String tag) {
    final locale = Locale(tag.split(RegExp('[-_]')).first.toLowerCase());
    return _known[locale.languageCode] ??= lookupAppLocalizations(
      AppLocalizations.delegate.isSupported(locale)
          ? locale
          : const Locale('en'),
    );
  }

  static final _known = <String, AppLocalizations>{};

  /// The `id=` all MECP alerts and notices share.
  static const alertId = 'MECP';

  /// What every MECP line starts with.
  static const prefix = 'MECP/';

  /// How long an MECP alert or notice pins.
  static const life = Duration(hours: 24);

  /// [body] decoded, or null when it is no valid MECP line or MECP cards are
  /// off.
  static mecp.Message? decode(String body) {
    if (!enabled) return null;
    final line = body.trim();
    return line.startsWith(prefix) ? mecp.Message.tryParse(line) : null;
  }

  /// Whether [text] is an MECP line, cards on or off, used to keep it out of
  /// SMAZ compression so other apps can read it.
  static bool isLine(String text) =>
      StructuredMessage.stripMarkup(text).startsWith(prefix);

  /// Whether [text] cancels its sender's MECP cards: D04, or B03 outside a
  /// drill.
  static bool isCancel(String text) {
    final d = decode(StructuredMessage.stripMarkup(text));
    return d != null && _cancels(d.codes);
  }

  static bool _cancels(List<String> codes) =>
      codes.contains('D04') || (codes.contains('B03') && !_isDrill(codes));

  static bool _isDrill(List<String> codes) =>
      codes.any((c) => c.startsWith('D'));

  /// A reply: led by an R code, or with R01 (an ACK, which repeats the
  /// codes it acknowledges), or only R codes and B02.
  static bool isReply(List<String> codes) =>
      codes.first.startsWith('R') ||
      codes.contains('R01') ||
      codes.every((c) => c.startsWith('R') || c == 'B02');

  /// The line an MECP card offers a reply to, or null: never to a reply or
  /// a cancel.
  static mecp.Message? replyTarget(MecpInfo info) {
    final d = decode(info.raw);
    if (d == null || _cancels(d.codes) || isReply(d.codes)) return null;
    return d;
  }

  /// The line's freetext conventions in words, in the app's language, or null when it has none but a position (which the card maps).
  static String? conventions(mecp.Message d) {
    final pax = d.pax;
    final eta = d.duration;
    final words = [
      if (pax != null) _words.mecp_peopleCount(pax),
      if (eta != null) _words.mecp_eta(_duration(eta.inMinutes)),
      if (d.timestamp case final t?) _words.mecp_at(_clock(t)),
      if (d.callsign case final c?) _words.mecp_callsign(c),
      if (d.reference case final r?) '#$r',
      if (d.language case final l?) _words.mecp_language(l),
      if (d.appDesignator case final a?) _words.mecp_app(a),
    ];
    return words.isEmpty ? null : words.join(' · ');
  }

  /// "Alert" or "Notice" in the app's language, as the card reads it.
  static String typeWord({required bool alert}) =>
      alert ? _words.alert_general : _words.structured_notice;

  static String _clock(mecp.HourMinute t) =>
      '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

  /// [minutes] as days, hours or hours and minutes.
  static String _duration(int minutes) {
    if (minutes % 1440 == 0) return '${minutes ~/ 1440} d';
    if (minutes % 60 == 0) return '${minutes ~/ 60} h';
    if (minutes > 60) return '${minutes ~/ 60} h ${minutes % 60} min';
    return '$minutes min';
  }

  /// The meaning of [code] in [book]'s language.
  static String meaning(String code) =>
      book.codeMeanings[code] ?? '${book.unknownCode} $code';

  /// [body] as a card, or null when it is no MECP line.
  static StructuredMessage? parse(String body) {
    final d = decode(body);
    if (d == null) return null;
    final raw = body.trim();
    final severity = d.severity;
    final codes = d.codes;
    final word = book.severityWords[severity] ?? 'MECP';
    final headline = '$word: ${codes.map(meaning).join(', ')}';
    final gps = d.gps;
    final position = gps == null ? null : LatLng(gps.lat, gps.lon);
    final extras = conventions(d);
    final lines = [headline, ?extras, raw];
    final category =
        (codes.where((c) => !c.startsWith('D')).firstOrNull ?? codes.first)[0];

    NoticeMessage notice({
      required bool alert,
      required bool notifies,
      required bool pins,
      String? id = alertId,
      AlertAct act = AlertAct.issue,
    }) =>
        NoticeMessage(
          lines: lines,
          position: position,
          alert: alert,
          alertId: id,
          act: act,
          mecp: MecpInfo(
            raw: raw,
            notifies: notifies,
            pins: pins,
            category: category,
          ),
        );

    if (_cancels(codes)) {
      return notice(
        alert: false,
        notifies: !codes.contains('D04'),
        pins: false,
        act: AlertAct.cancel,
      );
    }
    if (_isDrill(codes)) {
      return notice(
        alert: severity <= 1,
        notifies: codes.contains('D01') || codes.contains('D02'),
        pins: false,
        // Alone, so a drill never replaces or ends a real alert.
        id: null,
        act: AlertAct.test,
      );
    }
    if (isReply(codes)) {
      return notice(alert: false, notifies: true, pins: false, id: null);
    }
    if (severity == 0 && position != null) {
      return SosMessage(
        position: position,
        text: [codes.map(meaning).join(', '), ?extras].join(' · '),
        note: raw,
        mecp: MecpInfo(raw: raw, notifies: true, pins: true, category: category),
      );
    }
    return switch (severity) {
      0 || 1 => notice(alert: true, notifies: true, pins: true),
      2 => notice(alert: false, notifies: true, pins: true),
      _ => notice(alert: false, notifies: true, pins: false, id: null),
    };
  }
}
