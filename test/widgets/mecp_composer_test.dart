import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:traxmap/traxmap.dart';

import 'package:meshtrax/connector/meshcore_connector.dart';
import 'package:meshtrax/helpers/structured_message.dart';
import 'package:meshtrax/l10n/app_localizations.dart';
import 'package:meshtrax/services/app_settings_service.dart';
import 'package:meshtrax/services/map_packs_service.dart';
import 'package:meshtrax/storage/app_database.dart';
import 'package:meshtrax/storage/prefs_manager.dart';
import 'package:meshtrax/widgets/structured_message_card.dart';
import 'package:meshtrax/widgets/structured_message_dialogs.dart';

import '../helpers/map_fakes.dart';

// The MECP composer (docs/message-format.md, "MECP"): severity, category,
// codes, position and text give one MECP line for the message box.
class _Radio extends MeshCoreConnector {
  _Radio({this.lat, this.lon});

  final double? lat, lon;

  @override
  bool get canAskSelfPosition => false;
  @override
  double? get selfLatitude => lat;
  @override
  double? get selfLongitude => lon;
}

class _NoDownloads implements PackDownloader {
  @override
  Stream<PackDownload> get updates => const Stream.empty();
  @override
  List<PackDownload> get downloads => const [];
  @override
  Future<void> start(DownloadItem item) async {}
  @override
  Future<void> pause(String packId) async {}
  @override
  Future<void> resume(String packId) async {}
  @override
  Future<void> cancel(String packId) async {}
  @override
  Future<void> finish(String id, {String? error}) async {}
}

void main() {
  late Directory tmp;
  setUp(() async {
    // MECP is off by default; these tests are about it on.
    MecpCards.enabled = true;
    SharedPreferences.setMockInitialValues({});
    PrefsManager.reset();
    await PrefsManager.initialize();
    AppDatabase.useInMemoryForTesting();
    tmp = await Directory.systemTemp.createTemp('mecp');
  });
  tearDown(() => tmp.delete(recursive: true));

  /// Opens the composer; the function returned gives what it closed with.
  Future<String? Function()> open(
    WidgetTester tester,
    _Radio radio, {
    int maxBytes = 150,
    String? replyTo,
  }) async {
    String? result;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MeshCoreConnector>.value(value: radio),
          ChangeNotifierProvider(create: (_) => AppSettingsService()),
          // The preview card maps a position.
          ChangeNotifierProvider(
            create: (_) => MapPacksService(
              manager: PackManager(Directory('${tmp.path}/packs')),
              downloader: _NoDownloads(),
              cacheDir: tmp,
              styles: StyleRegistry(MemoryStyles()),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await StructuredMessageDialogs.mecpMessage(
                      context,
                      radio,
                      maxBytes: maxBytes,
                      replyTo: replyTo == null
                          ? null
                          : MecpCards.decode(replyTo),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => result;
  }

  FilledButton insert(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Insert'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('URGENT medical attaches the radio position by default', (
    tester,
  ) async {
    final result = await open(tester, _Radio(lat: 38.291234, lon: -122.4581));
    expect(insert(tester).onPressed, isNull, reason: 'nothing chosen yet');

    await tap(tester, find.text('URGENT'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    expect(find.text('MECP/1/M01 P05 38.29123,-122.45810'), findsOneWidget);
    expect(find.text('34 of 150 bytes'), findsOneWidget);

    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/1/M01 P05 38.29123,-122.45810');
  });

  testWidgets('ROUTINE leaves the position off and adds the text', (
    tester,
  ) async {
    final result = await open(tester, _Radio(lat: 38.29, lon: -122.45));
    await tap(tester, find.text('ROUTINE'));
    await tap(tester, find.text('Supplies'));
    await tap(tester, find.textContaining(RegExp(r'^S01 ')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Extra text (optional)'),
      '  at the firehouse ',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/3/S01 at the firehouse');
  });

  testWidgets('text with a line break is held back', (tester) async {
    await open(tester, _Radio());
    await tap(tester, find.text('ROUTINE'));
    await tap(tester, find.text('Supplies'));
    await tap(tester, find.textContaining(RegExp(r'^S01 ')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Extra text (optional)'),
      'at the\nfirehouse',
    );
    await tester.pumpAndSettle();
    expect(insert(tester).onPressed, isNull);
  });

  testWidgets('text that would be read as a code is held back', (
    tester,
  ) async {
    final result = await open(tester, _Radio());
    final text = find.widgetWithText(TextField, 'Extra text (optional)');
    final error = find.text("This text can't go in an MECP message.");
    Future<void> enter(String value) async {
      await tester.enterText(text, value);
      await tester.pumpAndSettle();
    }

    await tap(tester, find.text('ROUTINE'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    for (final bad in ['D01', 'D01 at the school', 'I75 blocked', 'M01']) {
      await enter(bad);
      expect(insert(tester).onPressed, isNull, reason: bad);
      expect(error, findsOneWidget, reason: bad);
    }
    for (final good in ['I-75 blocked', 'I75blocked', 'blocked I75']) {
      await enter(good);
      expect(insert(tester).onPressed, isNotNull, reason: good);
      expect(error, findsNothing, reason: good);
    }

    // After a head count it is plain text.
    await enter('I75 blocked');
    await tap(tester, find.byTooltip('+1'));
    expect(error, findsNothing);
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/3/M01 1pax I75 blocked');
  });

  testWidgets('after a position, text like a code is plain text', (
    tester,
  ) async {
    final result = await open(tester, _Radio(lat: 38.29, lon: -122.45));
    await tap(tester, find.text('URGENT'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Extra text (optional)'),
      'I75 blocked',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/1/M01 P05 38.29000,-122.45000 I75 blocked');
  });

  testWidgets('codes keep the order they were picked in, across categories', (
    tester,
  ) async {
    final result = await open(tester, _Radio());
    await tap(tester, find.text('SAFETY'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M02 ')));
    await tap(tester, find.text('Drill / Test'));
    await tap(tester, find.textContaining(RegExp(r'^D01 ')));
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/2/M02 D01');
  });

  testWidgets('MAYDAY with no position waits for one', (tester) async {
    await open(tester, _Radio());
    await tap(tester, find.text('MAYDAY'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    expect(insert(tester).onPressed, isNull);

    await tap(tester, find.widgetWithText(SwitchListTile, 'Attach location'));
    expect(insert(tester).onPressed, isNotNull);
  });

  testWidgets('a line longer than the message box takes is held back', (
    tester,
  ) async {
    await open(tester, _Radio(), maxBytes: 12);
    await tap(tester, find.text('ROUTINE'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    expect(find.text('10 of 12 bytes'), findsOneWidget);
    expect(insert(tester).onPressed, isNotNull);

    await tap(tester, find.textContaining(RegExp(r'^M02 ')));
    expect(find.text('14 of 12 bytes'), findsOneWidget);
    expect(insert(tester).onPressed, isNull);
  });

  testWidgets('a reply starts as an ACK of the line, without my position', (
    tester,
  ) async {
    final result = await open(
      tester,
      _Radio(lat: 38.29, lon: -122.45),
      replyTo: 'MECP/0/M01 M07 B02 39.1234,-104.5678',
    );
    expect(find.text('Acknowledge'), findsOneWidget);
    expect(find.textContaining("doesn't promise help"), findsOneWidget);
    final attach = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Attach location'),
    );
    expect(attach.value, isFalse);
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/0/R01 M01 M07');
  });

  testWidgets('a reply drops the last repeated codes to fit', (tester) async {
    final result = await open(
      tester,
      _Radio(),
      maxBytes: 16,
      replyTo: 'MECP/0/M01 M07',
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/0/R01 M01');
  });

  testWidgets('People adds a head count after the position', (tester) async {
    final result = await open(tester, _Radio(lat: 38.29, lon: -122.45));
    await tap(tester, find.text('URGENT'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    await tap(tester, find.byTooltip('+1'));
    await tap(tester, find.byTooltip('+1'));
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(result(), 'MECP/1/M01 P05 38.29000,-122.45000 2pax');
  });

  testWidgets('a MAYDAY asks before it goes into the message box', (
    tester,
  ) async {
    final result = await open(tester, _Radio(lat: 38.29, lon: -122.45));
    await tap(tester, find.text('MAYDAY'));
    await tap(tester, find.text('Medical'));
    await tap(tester, find.textContaining(RegExp(r'^M01 ')));
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(find.text('Insert a MAYDAY?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await tester.pumpAndSettle();
    expect(result(), isNull);
    expect(find.text('Insert a MAYDAY?'), findsNothing);

    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    await tap(tester, find.text('Insert MAYDAY'));
    expect(result(), 'MECP/0/M01 P05 38.29000,-122.45000');
  });

  testWidgets('acknowledging a MAYDAY does not ask', (tester) async {
    final result = await open(tester, _Radio(), replyTo: 'MECP/0/M01');
    await tap(tester, find.widgetWithText(FilledButton, 'Insert'));
    expect(find.text('Insert a MAYDAY?'), findsNothing);
    expect(result(), 'MECP/0/R01 M01');
  });

  testWidgets('category tiles keep their height, six across when wide', (
    tester,
  ) async {
    await open(tester, _Radio());
    final tiles = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(InkWell),
    );
    int across() {
      final top = tester.getTopLeft(tiles.first).dy;
      return [
        for (var i = 0; i < tiles.evaluate().length; i++)
          if (tester.getTopLeft(tiles.at(i)).dy == top) i,
      ].length;
    }

    expect(across(), 4);
    expect(tester.getSize(tiles.first).height, 72);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(across(), 6);
    expect(tester.getSize(tiles.first).height, 72);

    // Larger text makes them taller; an overflow would fail the test.
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getSize(tiles.first).height, 104);
  });

  testWidgets('codes run down two columns when wide, one when not', (
    tester,
  ) async {
    await open(tester, _Radio());
    await tester.tap(find.text('Medical'));
    await tester.pumpAndSettle();
    Offset at(String code) => tester.getTopLeft(
      find.ancestor(
        of: find.textContaining('$code  '),
        matching: find.byType(CheckboxListTile),
      ),
    );

    expect(at('M11').dx, at('M01').dx);
    expect(at('M11').dy, greaterThan(at('M10').dy));

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(at('M10').dx, at('M01').dx);
    expect(at('M11').dx, greaterThan(at('M01').dx));
    expect(at('M11').dy, at('M01').dy);
  });

  testWidgets('the chosen severity takes its MECP colour, readable', (
    tester,
  ) async {
    await open(tester, _Radio());
    (Color?, Color?) chosen() {
      final style = tester
          .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
          .style;
      return (
        style?.backgroundColor?.resolve({WidgetState.selected}),
        style?.foregroundColor?.resolve({WidgetState.selected}),
      );
    }

    expect(chosen(), (null, null));
    for (final (word, colour) in const [
      ('MAYDAY', Color(0xFFC62828)),
      ('URGENT', Color(0xFFEF6C00)),
      ('SAFETY', Color(0xFFF2A900)),
      ('ROUTINE', Color(0xFF1565C0)),
    ]) {
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
      final (fill, text) = chosen();
      expect(fill, colour);
      expect(StructuredPalette.contrast(fill!, text!), greaterThan(4.5));
    }
  });
}
