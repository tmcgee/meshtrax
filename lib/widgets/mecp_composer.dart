part of 'structured_message_dialogs.dart';

/// The MECP composer (docs/message-format.md, "MECP"): severity, a category
/// grid, its codes, an optional position and text, and a preview of the
/// card. Returns the MECP line to insert into the message box.
class _MecpComposer extends StatefulWidget {
  final MeshCoreConnector connector;

  /// What the message box takes; never more than MECP's 200 bytes.
  final int maxBytes;

  /// The line replied to: the sheet starts at its severity with R01 and its
  /// codes, as an ACK repeats them.
  final mecp.Decoded? replyTo;

  const _MecpComposer({
    required this.connector,
    required this.maxBytes,
    this.replyTo,
  });

  @override
  State<_MecpComposer> createState() => _MecpComposerState();
}

class _MecpComposerState extends State<_MecpComposer> {
  static final _categories = mecp_book.categoryNames.keys.toList();

  final _text = TextEditingController();
  int? _severity;
  String? _category;
  final _codes = <String>[];

  /// The position switch, until moved by hand: on for MAYDAY and URGENT.
  bool? _attachSet;
  late LatLng? _position = StructuredMessageDialogs._radioPosition(
    widget.connector,
  );

  @override
  void initState() {
    super.initState();
    final reply = widget.replyTo;
    if (reply == null) return;
    _severity = reply.severity;
    _category = 'R';
    // My position is no part of an ACK unless asked for.
    _attachSet = false;
    _codes.add('R01');
    for (final c in reply.codes) {
      if (!_codes.contains(c) && c != 'B02' && c != 'B03') _codes.add(c);
    }
    // Over the limit, the last repeated codes go first.
    while (_codes.length > 1 && (_encoded()?.byteLength ?? 0) > _limit) {
      _codes.removeLast();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _attach => _attachSet ?? (_severity != null && _severity! <= 1);

  int get _limit => math.min(mecp.maxMessageBytes, widget.maxBytes);

  static List<String> _codesIn(String category) =>
      mecp_book.codeMeanings.keys.where((c) => c.startsWith(category)).toList();

  static String _coordinate(double v) => v.toStringAsFixed(5);

  /// The line as it stands; null until a severity and a code are chosen.
  mecp.Encoded? _encoded() {
    final severity = _severity;
    if (severity == null || _codes.isEmpty) return null;
    final position = _position;
    final text = [
      if (_attach && position != null)
        '${_coordinate(position.latitude)},${_coordinate(position.longitude)}',
      _text.text.trim(),
    ].where((s) => s.isNotEmpty).join(' ');
    return mecp.encode(severity, _codes, text.isEmpty ? null : text);
  }

  void _toggle(String code) => setState(() {
    if (!_codes.remove(code)) _codes.add(code);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final encoded = _encoded();
    final bytes = encoded?.byteLength ?? 0;
    final over = bytes > _limit;
    final badText =
        encoded != null &&
        encoded.warnings.contains(mecp.Warnings.invalidFreetext);
    final needsPosition = _attach && _position == null;
    final ready = encoded != null && !over && !badText && !needsPosition;
    final preview = encoded == null
        ? null
        : StructuredMessage.parse(encoded.message);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              child: Row(
                children: [
                  const Icon(Icons.emergency_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.replyTo == null
                          ? l10n.mecp_title
                          : l10n.mecp_reply,
                      style: textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l10n.common_cancel,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.replyTo != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          l10n.mecp_ackNote,
                          style: textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    SegmentedButton<int>(
                      segments: [
                        for (final s in mecp_book.severityWords.entries)
                          ButtonSegment(
                            value: s.key,
                            label: FittedBox(child: Text(s.value)),
                          ),
                      ],
                      selected: {?_severity},
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _severity = s.firstOrNull),
                    ),
                    const SizedBox(height: 16),
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      childAspectRatio: 0.95,
                      children: [
                        for (final c in _categories) _categoryTile(context, c),
                      ],
                    ),
                    if (_category case final category?) ...[
                      const SizedBox(height: 8),
                      for (final code in _codesIn(category))
                        CheckboxListTile(
                          dense: true,
                          visualDensity: _rowDensity,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _codes.contains(code),
                          onChanged: (_) => _toggle(code),
                          title: Text('$code  ${mecp_book.codeMeanings[code]}'),
                        ),
                    ],
                    const SizedBox(height: 12),
                    if (_codes.isEmpty)
                      Text(
                        l10n.mecp_pickCodes,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final code in _codes)
                            InputChip(
                              avatar: Icon(
                                StructuredMessageCard.mecpIcon(code[0]),
                                size: 18,
                              ),
                              label: Text(code),
                              tooltip: mecp_book.codeMeanings[code],
                              onDeleted: () => _toggle(code),
                            ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.mecp_attachPosition),
                      value: _attach,
                      onChanged: (v) => setState(() => _attachSet = v),
                    ),
                    if (_attach) ...[
                      _PositionField(
                        initial: _position,
                        emptyHelper: l10n.tray_noRadioPosition,
                        onChanged: (position, _) =>
                            setState(() => _position = position),
                      ),
                      _gap,
                    ],
                    TextField(
                      controller: _text,
                      maxLines: 2,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: _field(
                        l10n.mecp_text,
                        error: badText ? l10n.mecp_textInvalid : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (encoded != null) ...[
                      const SizedBox(height: 16),
                      Text(l10n.mecp_preview, style: textTheme.titleSmall),
                      const SizedBox(height: 6),
                      if (preview != null)
                        StructuredMessageCard(
                          message: preview,
                          textScale: 1,
                          isOutgoing: true,
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.mecp_bytes(bytes, _limit),
                      style: textTheme.bodySmall?.copyWith(
                        color: over ? scheme.error : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.common_cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: ready
                        ? () => Navigator.pop(context, encoded.message)
                        : null,
                    child: Text(l10n.dialog_insert),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryTile(BuildContext context, String category) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _category == category;
    final chosen = _codes.where((c) => c.startsWith(category)).length;
    final name = mecp_book.categoryNames[category]!;
    return Material(
      color: selected
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _category = selected ? null : category),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                isLabelVisible: chosen > 0,
                label: Text('$chosen'),
                child: Icon(
                  StructuredMessageCard.mecpIcon(category),
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
