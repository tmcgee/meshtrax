import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meshtrax/helpers/structured_message.dart';
import 'package:meshtrax/l10n/app_localizations.dart';
import 'package:meshtrax/l10n/l10n.dart';
import 'package:meshtrax/services/app_settings_service.dart';
import 'package:meshtrax/storage/prefs_manager.dart';
import 'package:meshtrax/widgets/structured_message_card.dart';

// Reply on an MECP card (docs/message-format.md, "MECP").
void main() {
  setUp(() async {
    // MECP is off by default; these tests are about it on.
    MecpCards.enabled = true;
    SharedPreferences.setMockInitialValues({});
    PrefsManager.reset();
    await PrefsManager.initialize();
  });

  /// Shows [text] as a card; the list fills with the lines Reply asks for.
  Future<List<String>> show(
    WidgetTester tester,
    String text, {
    bool isOutgoing = false,
  }) async {
    final replies = <String>[];
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppSettingsService(),
        child: MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: NotificationListener<MecpReplyNotification>(
              onNotification: (n) {
                replies.add(n.line.encode());
                return true;
              },
              child: SingleChildScrollView(
                child: StructuredMessageCard(
                  message: StructuredMessage.parse(text)!,
                  textScale: 1,
                  isOutgoing: isOutgoing,
                  now: DateTime(2026, 12, 18, 9),
                  sentAt: DateTime(2026, 12, 18, 9),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return replies;
  }

  final reply = find.text('Acknowledge');

  testWidgets('Reply on an alert asks for a reply to its line', (
    tester,
  ) async {
    final replies = await show(tester, 'MECP/0/M01');
    await tester.ensureVisible(reply);
    await tester.tap(reply);
    expect(replies, ['MECP/0/M01']);
  });

  testWidgets('a notice has Reply too', (tester) async {
    await show(tester, 'MECP/2/W01 creek rising');
    expect(reply, findsOneWidget);
  });

  testWidgets('no Reply on my own line, a reply or a cancel', (tester) async {
    for (final (line, mine) in [
      ('MECP/0/M01', true),
      ('MECP/0/R01 M01', false),
      ('MECP/1/R03 45min', false),
      ('MECP/0/B03', false),
    ]) {
      await show(tester, line, isOutgoing: mine);
      expect(reply, findsNothing, reason: line);
    }
  });
}
