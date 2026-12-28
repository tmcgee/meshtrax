import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtrax/connector/meshcore_connector.dart';
import 'package:meshtrax/connector/meshcore_protocol.dart';
import 'package:meshtrax/helpers/mecp_cards.dart';
import 'package:meshtrax/storage/app_database.dart';
import 'package:meshtrax/storage/prefs_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

// SMAZ on for a chat squeezes ordinary text, never an MECP line: an app
// without SMAZ must still be able to read it.
const _words = 'there is a man with a broken leg near the bridge on the trail';

Uint8List _contactFrame() {
  final name = Uint8List(maxNameSize)..setAll(0, 'Bob'.codeUnits);
  return Uint8List.fromList([
    respCodeContact,
    ...List.generate(32, (i) => 0x10 + i),
    advTypeChat,
    0,
    0xFF,
    ...Uint8List(maxPathSize),
    ...name,
    1, 0, 0, 0,
    ...Uint8List(8),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MeshCoreConnector c;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    PrefsManager.reset();
    await PrefsManager.initialize();
    AppDatabase.useInMemoryForTesting();
    c = MeshCoreConnector();
    c.handleFrameForTest(_contactFrame());
    c.handleFrameForTest(Uint8List.fromList([
      respCodeChannelInfo,
      ...buildSetChannelFrame(1, '#test', Uint8List(16)..[0] = 1).sublist(1),
    ]));
    await c.setContactSmazEnabled(c.contacts.single.publicKeyHex, true);
    await c.setChannelSmazEnabled(1, true);
  });

  tearDown(() => MecpCards.enabled = false);

  String dm(String text) =>
      c.prepareContactOutboundText(c.contacts.single, text);
  String channel(String text) => c.prepareChannelOutboundText(1, text);

  test('SMAZ still squeezes ordinary text', () {
    for (final text in [_words, 'about MECP/1/M01: $_words']) {
      expect(dm(text), startsWith('s:'));
      expect(channel(text), startsWith('s:'));
    }
  });

  for (final on in [true, false]) {
    test('an MECP line goes out as typed, MECP cards ${on ? 'on' : 'off'}', () {
      MecpCards.enabled = on;
      for (final line in [
        'MECP/1/M01 $_words',
        '  MECP/1/M01 $_words',
        '@[Ann] MECP/1/M01 $_words',
      ]) {
        expect(dm(line), line);
        expect(channel(line), line);
      }
    });
  }
}