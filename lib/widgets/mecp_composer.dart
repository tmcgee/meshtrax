part of 'structured_message_dialogs.dart';

/// The MECP composer (docs/message-format.md, "MECP"): severity, a category
/// grid, its codes, an optional position (with P05), a head count and text,
/// and a preview of the card. A MAYDAY asks first. Returns the MECP line to
/// insert into the message box.
class _MecpComposer extends StatefulWidget {
  final MeshCoreConnector connector;

  /// What the message box takes; never more than MECP's 200 bytes.
  final int maxBytes;

  /// The line replied to: the sheet starts at its severity with R01 and its
  /// codes, as an ACK repeats them.
  final mecp.Message? replyTo;

  const _MecpComposer({
    required this.connector,
    required this.maxBytes,
    this.replyTo,
  });

  @override
  State<_MecpComposer> createState() => _MecpComposerState();
}

class _MecpComposerState extends State<_MecpComposer> {
  static final _categories = MecpCards.book.categoryNames.keys.toList();

  /// (dark theme, light theme) colour of each severity, from the MECP spec.
  static const _severityColors = {
    0: (Color(0xFFFF8A80), Color(0xFFC62828)),
    1: (Color(0xFFFFB74D), Color(0xFFEF6C00)),
    2: (Color(0xFFFFC24D), Color(0xFFF2A900)),
    3: (Color(0xFF90CAF9), Color(0xFF1565C0)),
  };

  final _text = TextEditingController();
  int? _severity;
  String? _category;
  final _codes = <String>[];

  /// People, sent as `Npax`; 0 for none.
  int _pax = 0;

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
    while (_codes.length > 1 && _bytes(_line()) > _limit) {
      _codes.removeLast();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _attach => _attachSet ?? (_severity != null && _severity! <= 1);

  int get _limit => math.min(mecp.Message.maxBytes, widget.maxBytes);

  static List<String> _codesIn(String category) =>
      MecpCards.book.codeMeanings.keys.where((c) => c.startsWith(category)).toList();

  static String _coordinate(double v) => v.toStringAsFixed(5);

  /// The line as it stands; null until a severity and a code are chosen.
  /// A position goes with P05 (At GPS coordinates), as in the spec's example.
  String? _line({bool withText = true}) {
    final severity = _severity;
    if (severity == null || _codes.isEmpty) return null;
    final position = _position;
    final located = _attach && position != null;
    return [
      '${MecpCards.prefix}$severity/${_codes.join(' ')}',
      if (located && !_codes.contains('P05')) 'P05',
      if (located)
        '${_coordinate(position.latitude)},${_coordinate(position.longitude)}',
      if (_pax > 0) '${_pax}pax',
      if (withText) _text.text.trim(),
    ].where((s) => s.isNotEmpty).join(' ');
  }

  static int _bytes(String? line) =>
      line == null ? 0 : utf8.encode(line).length;

  /// Inserts [line]; a MAYDAY, unless a reply, once confirmed.
  Future<void> _insert(String line) async {
    if (_severity == 0 && !MecpCards.isReply(_codes)) {
      final l10n = context.l10n;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.mecp_maydayTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.mecp_maydayBody),
              const SizedBox(height: 12),
              SelectableText(
                line,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.common_cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.mecp_maydayInsert),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    Navigator.pop(context, line);
  }

  void _toggle(String code) => setState(() {
    if (!_codes.remove(code)) _codes.add(code);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final severityColors = _severityColors[_severity];
    final chosen = severityColors == null
        ? null
        : StructuredPalette.forAccents(
            severityColors,
            Theme.of(context).brightness,
          );
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final line = _line();
    final bytes = _bytes(line);
    final over = bytes > _limit;
    // Text starting like a code (D01, I75) would be read as one.
    final badText =
        line != null &&
        mecp.Message.tryParse(line)?.codes.length !=
            mecp.Message.tryParse(_line(withText: false)!)?.codes.length;
    final needsPosition = _attach && _position == null;
    final ready = line != null && !over && !badText && !needsPosition;
    final preview = line == null ? null : StructuredMessage.parse(line);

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
                        for (final s in MecpCards.book.severityWords.entries)
                          ButtonSegment(
                            value: s.key,
                            label: FittedBox(child: Text(s.value)),
                          ),
                      ],
                      selected: {?_severity},
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: chosen?.accent,
                        selectedForegroundColor: chosen?.onAccent,
                      ),
                      onSelectionChanged: (s) =>
                          setState(() => _severity = s.firstOrNull),
                    ),
                    const SizedBox(height: 16),
                    GridView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: wide ? 6 : 4,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                        // The icon and two lines of label, at any text size.
                        mainAxisExtent:
                            40 + 32 * MediaQuery.textScalerOf(context).scale(11) / 11,
                      ),
                      children: [
                        for (final c in _categories) _categoryTile(context, c),
                      ],
                    ),
                    if (_category case final category?) ...[
                      const SizedBox(height: 8),
                      _codeList(_codesIn(category), columns: wide ? 2 : 1),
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
                              tooltip: MecpCards.book.codeMeanings[code],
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.mecp_people,
                            style: textTheme.bodyLarge,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove),
                          tooltip: '−1',
                          onPressed: _pax > 0
                              ? () => setState(() => _pax--)
                              : null,
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            _pax > 0 ? '$_pax' : '–',
                            textAlign: TextAlign.center,
                            style: textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add),
                          tooltip: '+1',
                          onPressed: _pax < 999
                              ? () => setState(() => _pax++)
                              : null,
                        ),
                      ],
                    ),
                    _gap,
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
                    if (line != null) ...[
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
                    onPressed: ready ? () => _insert(line) : null,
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

  /// [codes] in order down each column.
  Widget _codeList(List<String> codes, {required int columns}) {
    final rows = (codes.length / columns).ceil();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        for (var i = 0; i < columns; i++)
          Expanded(
            child: Column(
              children: [
                for (final code in codes.skip(i * rows).take(rows))
                  CheckboxListTile(
                    dense: true,
                    visualDensity: _rowDensity,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _codes.contains(code),
                    onChanged: (_) => _toggle(code),
                    title: Text('$code  ${MecpCards.book.codeMeanings[code]}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _categoryTile(BuildContext context, String category) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _category == category;
    final chosen = _codes.where((c) => c.startsWith(category)).length;
    final name = MecpCards.book.categoryNames[category]!;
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
