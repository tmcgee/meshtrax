import 'package:flutter_test/flutter_test.dart';
import 'package:meshtrax/helpers/structured_message.dart';
import 'package:meshtrax/helpers/weather_alerts.dart';
import 'package:meshtrax/widgets/structured_message_card.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // MECP is off by default; these tests are about it on.
  setUp(() => MecpCards.enabled = true);
  tearDown(() {
    MecpCards.enabled = true;
    MecpCards.setLanguage('en');
  });

  NoticeMessage notice(String text) =>
      StructuredMessage.parse(text)! as NoticeMessage;

  group('MECP lines read as cards', () {
    test('a MAYDAY with a position is an SOS', () {
      const line = 'MECP/0/M01 M07 39.1234,-104.5678 2pax';
      final sos = StructuredMessage.parse(line)! as SosMessage;
      expect(sos.text, 'Injury, Fracture / immobile · 2 people');
      expect(sos.position.latitude, 39.1234);
      expect(sos.position.longitude, -104.5678);
      expect(sos.note, line);
      expect(sos.notifies, isTrue);
      expect(sos.toWire(), line);
    });

    test('a MAYDAY without a position is an alert that pins 24 hours', () {
      final n = notice('MECP/0/M01');
      expect(n.isAlert, isTrue);
      expect(n.level, WxLevel.warning);
      expect(n.alertId, MecpCards.alertId);
      expect(n.headline, 'MAYDAY: Injury');
      expect(n.lines.last, 'MECP/0/M01');
      final sent = DateTime(2026, 12, 18, 9);
      expect(n.expiresFor(sent), DateTime(2026, 12, 19, 9));
      expect(n.notifies, isTrue);
    });

    test('URGENT is an alert, SAFETY a notice, ROUTINE never pins', () {
      expect(notice('MECP/1/T01').isAlert, isTrue);
      final safety = notice('MECP/2/W01');
      expect(safety.isAlert, isFalse);
      expect(safety.mecp!.pins, isTrue);
      final routine = notice('MECP/3/C01');
      expect(routine.mecp!.pins, isFalse);
      expect(routine.alertId, isNull);
      expect(routine.expiresFor(DateTime(2026, 12, 18)), isNull);
    });

    test('a reply is never an SOS or an alert, whatever the severity', () {
      for (final line in ['MECP/0/R01', 'MECP/0/R02 39.1,-104.5', 'MECP/0/B02']) {
        final n = notice(line);
        expect(n.isAlert, isFalse, reason: line);
        expect(n.mecp!.pins, isFalse, reason: line);
        expect(n.act, AlertAct.issue, reason: line);
      }
    });

    test('an ACK repeats the codes it answers and stays a reply', () {
      // mesh-client's ACK: MECP/<sev>/R01 <their codes> ~CALLSIGN
      for (final line in ['MECP/0/R01 M01 M07', 'MECP/0/R01 M01 ~KD6ABC']) {
        final n = notice(line);
        expect(n.isAlert, isFalse, reason: line);
        expect(n.mecp!.pins, isFalse, reason: line);
      }
      // Led by another code, an R code is part of the line, not a reply.
      expect(notice('MECP/1/C01 R03 45min').mecp!.pins, isTrue);
    });

    test('extra spaces between the parts still make an alert', () {
      final n = notice('MECP/0/B01  help');
      expect(n.isAlert, isTrue);
      expect(n.mecp!.pins, isTrue);
      expect(n.lines.last, 'MECP/0/B01  help');
    });

    test('police, fire and ambulance: a request alerts, a reply never does', () {
      expect(notice('MECP/1/C09').headline, 'URGENT: Send police');
      expect(notice('MECP/1/C11').isAlert, isTrue);
      for (final line in ['MECP/0/R08', 'MECP/0/R09', 'MECP/0/R10']) {
        expect(notice(line).isAlert, isFalse, reason: line);
        expect(notice(line).mecp!.pins, isFalse, reason: line);
      }
    });

    test('a reply is offered to a line, never to a reply or a cancel', () {
      MecpInfo info(String line) => notice(line).mecp!;
      expect(MecpCards.replyTarget(info('MECP/0/M01'))!.codes, ['M01']);
      expect(MecpCards.replyTarget(info('MECP/2/W01 C01')), isNotNull);
      for (final line in ['MECP/0/R01 M01', 'MECP/1/R03 45min', 'MECP/0/B03']) {
        expect(MecpCards.replyTarget(info(line)), isNull, reason: line);
      }
    });

    test('the freetext conventions read in words', () {
      final n = notice('MECP/2/C01 R03 1h30min ~kd6abc #Base_Camp @es @1430 3pax');
      expect(
        n.lines[1],
        '3 people · ETA 1 h 30 min · at 14:30 · callsign KD6ABC · '
        '#base-camp · language es',
      );
      expect(n.lines.last, startsWith('MECP/2/'));
      expect(notice('MECP/2/W01 creek rising').lines, hasLength(2));
      expect(notice('MECP/1/M01 1pax').lines[1], '1 person');
      expect(notice('MECP/2/U04 rem').lines[1], 'app rem');
    });

    test('a drill is never an SOS, and only D01 and D02 notify', () {
      for (final code in ['D01', 'D02', 'D03', 'D05']) {
        final card = StructuredMessage.parse('MECP/0/M01 $code 39.1,-104.5');
        expect(card, isA<NoticeMessage>(), reason: code);
        final n = card! as NoticeMessage;
        expect(n.act, AlertAct.test, reason: code);
        expect(n.alertId, isNull, reason: code);
        expect(n.notifies, code == 'D01' || code == 'D02', reason: code);
        expect(n.mecp!.pins, isFalse, reason: code);
      }
    });

    test('a drill with B03 is a drill and cancels nothing', () {
      for (final code in ['D01', 'D02', 'D03', 'D05']) {
        final n = notice('MECP/0/$code B03');
        expect(n.act, AlertAct.test, reason: code);
        expect(n.alertId, isNull, reason: code);
        expect(n.notifies, code == 'D01' || code == 'D02', reason: code);
        expect(SosMessage.isCancel('MECP/0/$code B03'), isFalse, reason: code);
      }
    });

    test('D04 and B03 cancel; B03 notifies, D04 does not', () {
      final d04 = notice('MECP/3/D04');
      expect(d04.act, AlertAct.cancel);
      expect(d04.notifies, isFalse);
      final b03 = notice('MECP/3/B03');
      expect(b03.act, AlertAct.cancel);
      expect(b03.notifies, isTrue);
      expect(SosMessage.isCancel('MECP/3/D04'), isTrue);
      expect(SosMessage.isCancel('MECP/3/B03'), isTrue);
      expect(SosMessage.isCancel('MECP/0/M01'), isFalse);
      expect(SosMessage.isCancel('SOS cancelled'), isTrue);
    });

    test('an unknown code still reads', () {
      expect(notice('MECP/1/T99').headline, 'URGENT: Unknown code T99');
    });

    test('invalid MECP stays plain text', () {
      expect(StructuredMessage.parse('MECP/4/M01'), isNull);
      expect(StructuredMessage.parse('MECP/0/m01'), isNull);
      expect(StructuredMessage.parse('see MECP/0/M01'), isNull);
    });

    test('off in the settings, MECP stays plain text', () {
      MecpCards.enabled = false;
      expect(StructuredMessage.parse('MECP/0/M01 39.1,-104.5'), isNull);
      expect(SosMessage.isCancel('MECP/3/B03'), isFalse);
    });
  });

  group('MECP alerts in a channel', () {
    final t0 = DateTime(2026, 12, 18, 9);

    AlertCopy copy(String id, String text, Duration after, {String from = 'Ann'}) =>
        AlertCopy(
          messageId: id,
          text: text,
          timestamp: t0.add(after),
          senderName: from,
        );

    test('an alert pins for 24 hours', () {
      final out = WeatherAlerts.resolve(AlertChat.channel, [
        copy('a', 'MECP/1/T01', Duration.zero),
      ]);
      expect(out['a']!.pins, isTrue);
      expect(out['a']!.until, t0.add(const Duration(hours: 24)));
    });

    test("a newer one from the same sender replaces the older", () {
      final out = WeatherAlerts.resolve(AlertChat.channel, [
        copy('a', 'MECP/1/T01', Duration.zero),
        copy('b', 'MECP/0/M01', const Duration(minutes: 5)),
      ]);
      expect(out['a']!.pins, isFalse);
      expect(out['b']!.pins, isTrue);
    });

    test("a drill never replaces a real alert", () {
      final out = WeatherAlerts.resolve(AlertChat.channel, [
        copy('a', 'MECP/1/T01', Duration.zero),
        copy('b', 'MECP/1/T01 D01', const Duration(minutes: 5)),
      ]);
      expect(out['a']!.pins, isTrue);
      expect(out['b']!.test, isTrue);
      expect(out['b']!.pins, isFalse);
    });

    test("another sender's alert stands alone", () {
      final out = WeatherAlerts.resolve(AlertChat.channel, [
        copy('a', 'MECP/1/T01', Duration.zero),
        copy('b', 'MECP/1/T02', const Duration(minutes: 5), from: 'Bob'),
      ]);
      expect(out['a']!.pins, isTrue);
      expect(out['b']!.pins, isTrue);
    });
  });

  group('MECP card icons', () {
    IconData icon(String line) =>
        StructuredMessageCard.iconFor(StructuredMessage.parse(line)!);

    test('alerts and notices show their category', () {
      expect(icon('MECP/1/T01'), Icons.landslide);
      expect(icon('MECP/2/W01'), Icons.thunderstorm);
      expect(icon('MECP/3/L02'), Icons.local_cafe);
      expect(icon('MECP/0/M01'), Icons.medical_services);
      expect(icon('MECP/0/R01'), Icons.check_circle);
      expect(icon('MECP/3/B03'), Icons.sensors);
    });

    test('the first code picks it, and a drill shows what it drills', () {
      expect(icon('MECP/1/P01 M01'), Icons.location_on);
      expect(icon('MECP/1/D01 M01'), Icons.medical_services);
      expect(icon('MECP/3/D04'), Icons.construction);
    });

    test('an SOS keeps its triangle', () {
      expect(icon('MECP/0/M01 38.29,-122.46'), Icons.warning_rounded);
    });

    test('every MECP category has an icon', () {
      for (final c in 'MTWSPCRDLXHB'.split('')) {
        expect(StructuredMessageCard.mecpIcon(c), isNotNull, reason: c);
      }
    });
  });

  group('MECP cards follow the app language', () {
    test('German reads the codes and severity in German', () {
      MecpCards.setLanguage('de');
      final card = notice('MECP/3/C08 L02 @1000');
      final de = MecpCards.book;
      expect(de.language, 'de');
      expect(card.lines.first,
          '${de.severityWords[3]}: ${de.codeMeanings['C08']}, ${de.codeMeanings['L02']}');
      expect(card.lines.last, 'MECP/3/C08 L02 @1000');
    });

    test('Spanish reads the people, ETA, time, callsign, language and app in Spanish', () {
      MecpCards.setLanguage('es-419');
      final n = notice('MECP/2/C01 R03 1h30min ~kd6abc @1430 3pax');
      expect(
        n.lines[1],
        '3 personas · llegada en 1 h 30 min · a las 14:30 · '
        'indicativo KD6ABC',
      );
      expect(notice('MECP/1/M01 1pax').lines[1], '1 persona');
      expect(notice('MECP/2/U04 rem @es').lines[1], 'idioma es · aplicación rem');
    });

    test('Spanish names the type in Spanish in the bar and notifications', () {
      MecpCards.setLanguage('es');
      expect(notice('MECP/2/T20 T01').summary,
          'Aviso: SEGURIDAD: Línea eléctrica / torre caída, Carretera bloqueada');
      expect(notice('MECP/1/M01').summary, 'Alerta: URGENTE: Lesión');
      // Not MECP: as MeshTrax reads it.
      expect(StructuredMessage.parse('Notice: Road closed')!.summary,
          'Notice: Road closed');
    });

    test('a language without a pack reads in English', () {
      MecpCards.setLanguage('ko');
      expect(notice('MECP/3/C08 L02').lines.first,
          'ROUTINE: Rendezvous at, Coffee');
    });

    test('an unknown code reads as unknown in the language', () {
      MecpCards.setLanguage('de');
      expect(MecpCards.meaning('Q99'), 'Unbekannter Code Q99');
    });
  });
}
