import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:traxmecp/traxmecp.dart' as mecp;

import '../connector/meshcore_connector.dart';
import '../l10n/l10n.dart';
import 'composer_attach_tray.dart';
import 'structured_message_card.dart';
import 'structured_message_dialogs.dart';

/// The MECP parts both chat screens share (docs/message-format.md, "MECP").

/// The MECP tile in a chat's + menu. [insert] puts the line in the message
/// box, which has [maxBytes] left.
AttachTile mecpTile(
  BuildContext context, {
  required int maxBytes,
  required ValueChanged<String> insert,
}) =>
    AttachTile(
      icon: Icons.emergency_outlined,
      label: context.l10n.tray_mecp,
      onTap: () => _compose(context, maxBytes: maxBytes, insert: insert),
    );

/// Opens the MECP composer for Acknowledge on a card anywhere in [child].
class MecpReplyListener extends StatelessWidget {
  final int Function() maxBytes;
  final ValueChanged<String> insert;
  final Widget child;

  const MecpReplyListener({
    super.key,
    required this.maxBytes,
    required this.insert,
    required this.child,
  });

  @override
  Widget build(BuildContext context) =>
      NotificationListener<MecpReplyNotification>(
        onNotification: (reply) {
          _compose(
            context,
            maxBytes: maxBytes(),
            insert: insert,
            replyTo: reply.line,
          );
          return true;
        },
        child: child,
      );
}

Future<void> _compose(
  BuildContext context, {
  required int maxBytes,
  required ValueChanged<String> insert,
  mecp.Decoded? replyTo,
}) async {
  final line = await StructuredMessageDialogs.mecpMessage(
    context,
    context.read<MeshCoreConnector>(),
    maxBytes: maxBytes,
    replyTo: replyTo,
  );
  if (!context.mounted || line == null) return;
  insert(line);
}
