import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';

/// The formula bar: the active cell's address and its **raw form** — a
/// literal, the `=` source, or an embedded cell's stored text, which is
/// read-only and comes with an *Open* affordance instead.
///
/// Typing here is the same edit as typing in the cell: [onCommit] receives
/// the text, and the grid applies it through `SheetEngine.setRaw`. It commits
/// on Enter, so each commit is one edit.
class TomSheetFormulaBar extends TomStatefulWidget {
  /// The active cell, or null before one is chosen.
  final CellAddress? address;

  /// The active cell's raw form.
  final String raw;

  /// Whether the active cell holds an embedded object.
  final bool isEmbedded;

  /// Whether the grid takes edits at all.
  final bool editable;

  final ValueChanged<String> onCommit;

  /// Opens what the active embedded cell holds, or null where nothing can.
  final VoidCallback? onOpenEmbedded;

  /// Picks a sheet to reference, answering its sheet string — inserted as
  /// `'<sheet>'!A1` — or null where nothing can be picked.
  final Future<String?> Function()? onPickReference;

  /// The sheets a formula reads, one line each, shown beside the field; null
  /// shows none.
  final List<String> Function(String formula)? referencesOf;

  TomSheetFormulaBar({
    super.key,
    required this.address,
    required this.raw,
    required this.isEmbedded,
    required this.editable,
    required this.onCommit,
    this.referencesOf,
    this.onOpenEmbedded,
    this.onPickReference,
  });

  @override
  State<TomSheetFormulaBar> createState() => _TomSheetFormulaBarState();
}

class _TomSheetFormulaBarState extends TomState<TomSheetFormulaBar> {
  late final TextEditingController _text = TextEditingController(
    text: widget.raw,
  );
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(TomSheetFormulaBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.address != oldWidget.address || widget.raw != oldWidget.raw) {
      _text.text = widget.raw;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    if (widget.address == null || widget.isEmbedded) return;
    if (_text.text == widget.raw) return;
    widget.onCommit(_text.text);
  }

  /// Inserts the picked sheet at the cursor as `'<sheet>'!A1`, and selects
  /// the `A1` so the address is the next thing typed.
  Future<void> _pickReference() async {
    final pick = widget.onPickReference;
    if (pick == null) return;
    final sheet = await pick();
    if (sheet == null || !mounted) return;
    var text = _text.text;
    var selection = _text.selection;
    if (!text.startsWith('=')) {
      text = '=$text';
      selection = TextSelection.collapsed(offset: text.length);
    }
    // Never before the `=`, never past the end.
    int place(int offset) =>
        offset < 1 ? 1 : (offset > text.length ? text.length : offset);
    final from = selection.isValid ? place(selection.start) : text.length;
    final to = selection.isValid ? place(selection.end) : text.length;
    final quoted = "'$sheet'!";
    final a1 = from + quoted.length;
    _text.value = TextEditingValue(
      text: text.replaceRange(from, to, '${quoted}A1'),
      selection: TextSelection(baseOffset: a1, extentOffset: a1 + 2),
    );
    _focus.requestFocus();
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final address = widget.address;
    final editing = widget.editable && address != null && !widget.isEmbedded;
    final scope = widget.constructionScope;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          Container(
            width: 64,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: theme.dividerColor),
            ),
            child: Text(
              address?.encode() ?? '',
              key: const Key('tom-sheet-address'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: TomTextField(
              key: const Key('tom-sheet-formula-bar'),
              tomId: 'formula.formulaField',
              controller: _text,
              focusNode: _focus,
              readOnly: !editing,
              enabled: address != null,
              style: widget.isEmbedded
                  ? theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)
                  : null,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) => scope.runInScope(() {
              final references = widget.isEmbedded
                  ? const <String>[]
                  : widget.referencesOf?.call(value.text) ?? const <String>[];
              if (references.isEmpty) return const SizedBox.shrink();
              return TomTooltip(
                key: const Key('tom-sheet-formula-ref-tooltip'),
                tomId: 'formula.referencesTooltip',
                params: {'references': references.join('\n')},
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.link, size: 18),
                ),
              );
            }),
          ),
          if (editing && widget.onPickReference != null)
            TomIconButton(
              key: const Key('tom-sheet-formula-insert-reference'),
              tomId: 'formula.insertReferenceIconButton',
              icon: const Icon(Icons.add_link, size: 18),
              onPressed: _pickReference,
            ),
          if (widget.isEmbedded && widget.onOpenEmbedded != null)
            TomIconButton(
              key: const Key('tom-sheet-formula-open'),
              tomId: 'formula.openIconButton',
              icon: const Icon(Icons.open_in_new, size: 18),
              onPressed: widget.onOpenEmbedded,
            ),
        ],
      ),
    );
  }
}
