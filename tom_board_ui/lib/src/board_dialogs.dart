/// The dialogs behind a board's column menu and card menu: the condition
/// editor, the pin picker, the column name, the delete and convert
/// confirmations, and the non-drag move.
///
/// Each returns a value and writes nothing: the board applies the result
/// through its host, so every edit is one write like every other column edit,
/// and no dialog knows how a board is stored. Each is a Tom component, so it
/// reads its texts by id under the scope the board was constructed in.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_query/tom_query.dart';

/// One row of the condition editor: a facet of the board's grammar.
///
/// A value facet's row offers [choices] as chips (in their order) and, with
/// [freeText], a field for any other value; a date facet's row offers the
/// date keywords. [label] is the row's heading and [display] a chip's
/// caption — the host's own words for its facets, already resolved.
class TomBoardFacetRow {
  const TomBoardFacetRow({
    required this.facet,
    required this.label,
    this.choices = const [],
    this.freeText = false,
    this.display,
  });

  /// The facet's name in the board's grammar.
  final String facet;

  /// The row's heading.
  final String label;

  /// The values offered as chips, in this order.
  final List<String> choices;

  /// Whether a value can also be typed.
  final bool freeText;

  /// A value's caption; null shows the value as written.
  final String Function(String value)? display;
}

/// Asks for a new condition for the condition column [column], starting from
/// [initial]. Null when cancelled.
///
/// The grammar as chips: one row per facet of [rows], and within a row the
/// chips are the values — a conjunction over the rows, a disjunction within
/// one, which is exactly the grammar and nothing more. [known] adds values
/// per facet to a free-text row's chips. A facet the rows do not name keeps
/// its value from [initial], and so does a date window: the chips do not
/// author windows, and an editor that silently dropped one would change what
/// the column shows.
Future<MatchCondition?> showTomBoardConditionEditor(
  BuildContext context, {
  required String column,
  required MatchCondition initial,
  required List<TomBoardFacetRow> rows,
  Map<String, Set<String>> known = const {},
}) => TomDialogs.showDialog<MatchCondition>(
  context: context,
  builder: (_) => TomBoardConditionEditor(
    column: column,
    initial: initial,
    rows: rows,
    known: known,
  ),
);

/// The condition editor's dialog; see [showTomBoardConditionEditor].
class TomBoardConditionEditor extends TomStatefulWidget {
  TomBoardConditionEditor({
    super.key,
    required this.column,
    required this.initial,
    required this.rows,
    this.known = const {},
  });

  final String column;
  final MatchCondition initial;
  final List<TomBoardFacetRow> rows;
  final Map<String, Set<String>> known;

  @override
  State<TomBoardConditionEditor> createState() =>
      _TomBoardConditionEditorState();
}

/// A date row's choice: a keyword, the authored window, or nothing.
sealed class _DateChoice {
  const _DateChoice();
}

final class _AnyDate extends _DateChoice {
  const _AnyDate();
}

final class _KeywordDate extends _DateChoice {
  final MatchDateKeyword keyword;
  const _KeywordDate(this.keyword);
}

final class _WindowDate extends _DateChoice {
  const _WindowDate();
}

class _TomBoardConditionEditorState extends TomState<TomBoardConditionEditor> {
  late final MatchGrammar _grammar = widget.initial.grammar;

  /// The values chosen per value facet, every facet of the grammar.
  late final Map<String, List<String>> _values = {
    for (final facet in _grammar.facets)
      if (facet is MatchValueFacet)
        facet.name: List.of(widget.initial.values(facet.name)),
  };

  /// The choice per date facet.
  late final Map<String, _DateChoice> _dates = {
    for (final facet in _grammar.facets)
      if (facet is MatchDateFacet)
        facet.name: switch (widget.initial.date(facet.name)) {
          null => const _AnyDate(),
          MatchDateValue(keyword: final keyword?) => _KeywordDate(keyword),
          _ => const _WindowDate(),
        },
  };

  late final Map<String, TextEditingController> _fields = {
    for (final row in widget.rows)
      if (row.freeText) row.facet: TextEditingController(),
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  MatchCondition get _condition => _grammar.condition(
    values: _values,
    dates: {
      for (final MapEntry(:key, :value) in _dates.entries)
        if (value is _KeywordDate)
          key: MatchDateValue.keyword(value.keyword)
        else if (value is _WindowDate && widget.initial.date(key) != null)
          key: widget.initial.date(key)!,
    },
  );

  /// [row]'s values toggled by [value], kept in the order of [order] so a
  /// toggle does not reorder what is stored.
  void _toggle(TomBoardFacetRow row, String value, List<String> order) {
    final values = _values[row.facet]!;
    setState(() {
      if (values.contains(value)) {
        values.remove(value);
      } else {
        values.add(value);
      }
      final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
      values.sort(
        (a, b) => (rank[a] ?? order.length).compareTo(rank[b] ?? order.length),
      );
    });
  }

  void _addTyped(TomBoardFacetRow row) {
    final field = _fields[row.facet]!;
    final value = field.text.trim();
    field.clear();
    final values = _values[row.facet]!;
    if (value.isEmpty || values.contains(value)) return;
    setState(() => values.add(value));
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return TomAlertDialog(
      key: const Key('tom-board-condition-editor'),
      tomId: 'condition.conditionDialog',
      params: {'column': widget.column},
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TomText(
              tomId: 'condition.introText',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final row in widget.rows)
              if (_grammar.facet(row.facet) case final facet?)
                _row(theme, row, facet),
            if (_condition.isEmpty)
              TomText(
                key: const Key('tom-board-condition-empty'),
                tomId: 'condition.emptyText',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
        TomFilledButton(
          key: const Key('tom-board-condition-save'),
          tomId: 'condition.saveButton',
          onPressed: () => Navigator.pop(context, _condition),
        ),
      ],
    );
  }

  Widget _row(ThemeData theme, TomBoardFacetRow row, MatchFacet facet) {
    final chips = facet is MatchDateFacet ? _dateChips(row) : _valueChips(row);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: chips),
          if (row.freeText && facet is MatchValueFacet)
            SizedBox(
              width: 260,
              child: TomTextField(
                key: Key('tom-board-condition-${row.facet}-field'),
                tomId: 'condition.valueField',
                controller: _fields[row.facet],
                decoration: const InputDecoration(isDense: true),
                onSubmitted: (_) => _addTyped(row),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _valueChips(TomBoardFacetRow row) {
    final chosen = _values[row.facet]!;
    final offered = row.freeText
        ? ({...row.choices, ...?widget.known[row.facet], ...chosen}.toList()
            ..sort())
        : row.choices;
    return [
      for (final value in offered)
        TomFilterChip(
          key: Key('tom-board-condition-${row.facet}-$value'),
          tomId: 'condition.valueChip',
          labelText: row.display?.call(value) ?? value,
          selected: chosen.contains(value),
          onSelected: (_) => _toggle(row, value, offered),
        ),
    ];
  }

  List<Widget> _dateChips(TomBoardFacetRow row) {
    final choice = _dates[row.facet]!;
    final window = widget.initial.date(row.facet);
    return [
      TomChoiceChip(
        key: Key('tom-board-condition-${row.facet}-any'),
        tomId: 'condition.anyDateChip',
        selected: choice is _AnyDate,
        onSelected: (_) => setState(() => _dates[row.facet] = const _AnyDate()),
      ),
      for (final keyword in MatchDateKeyword.values)
        TomChoiceChip(
          key: Key('tom-board-condition-${row.facet}-${keyword.wire}'),
          tomId: 'condition.dateChip',
          labelText: keyword.wire,
          selected: choice is _KeywordDate && choice.keyword == keyword,
          onSelected: (_) =>
              setState(() => _dates[row.facet] = _KeywordDate(keyword)),
        ),
      if (window != null && window.keyword == null)
        TomChoiceChip(
          key: Key('tom-board-condition-${row.facet}-window'),
          tomId: 'condition.windowChip',
          params: {'from': window.from, 'to': window.to},
          selected: choice is _WindowDate,
          onSelected: (_) =>
              setState(() => _dates[row.facet] = const _WindowDate()),
        ),
    ];
  }
}

/// Asks for a record of the board's scope to pin into the manual column
/// [column] — the non-drag equivalent of dragging a record onto it. Returns
/// the record's id, or null when cancelled.
///
/// [records] is the board's scope, in order; [describe] a record's second
/// line (its kind, say). [pinnedIn] names the manual column a record is
/// already pinned in, so a pick that will move it says so before it is made.
Future<String?> showTomBoardPinPicker(
  BuildContext context, {
  required String column,
  required List<BoardRecord> records,
  required String? Function(String recordId) pinnedIn,
  String Function(BoardRecord record)? describe,
}) => TomDialogs.showDialog<String>(
  context: context,
  builder: (_) => TomBoardPinPicker(
    column: column,
    records: records,
    pinnedIn: pinnedIn,
    describe: describe,
  ),
);

/// The pin picker's dialog; see [showTomBoardPinPicker].
class TomBoardPinPicker extends TomStatefulWidget {
  TomBoardPinPicker({
    super.key,
    required this.column,
    required this.records,
    required this.pinnedIn,
    this.describe,
  });

  final String column;
  final List<BoardRecord> records;
  final String? Function(String recordId) pinnedIn;
  final String Function(BoardRecord record)? describe;

  @override
  State<TomBoardPinPicker> createState() => _TomBoardPinPickerState();
}

class _TomBoardPinPickerState extends TomState<TomBoardPinPicker> {
  final TextEditingController _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final needle = _filter.text.trim().toLowerCase();
    final matching = [
      for (final record in widget.records)
        if (needle.isEmpty || record.title.toLowerCase().contains(needle))
          record,
    ];
    return TomAlertDialog(
      key: const Key('tom-board-pin-picker'),
      tomId: 'pin.pinDialog',
      params: {'column': widget.column},
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TomTextField(
              key: const Key('tom-board-pin-filter'),
              tomId: 'pin.filterSearchField',
              controller: _filter,
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matching.isEmpty
                  ? Center(child: TomText(tomId: 'pin.noMatchText'))
                  : ListView(
                      children: [
                        for (final record in matching) _tile(context, record),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, BoardRecord record) {
    final description = widget.describe?.call(record) ?? '';
    final where = widget.pinnedIn(record.id);
    return TomListTile(
      key: Key('tom-board-pin-${record.id}'),
      tomId: 'pin.recordTile',
      dense: true,
      title: Text(record.title.isEmpty ? record.id : record.title),
      subtitle: switch (where) {
        null => Text(description),
        final column when column == widget.column => TomText(
          tomId: 'pin.alreadyHereText',
          params: {'description': description},
        ),
        final column => TomText(
          tomId: 'pin.pinnedElsewhereText',
          params: {'description': description, 'column': column},
        ),
      },
      onTap: () => Navigator.pop(context, record.id),
    );
  }
}

/// Asks for a column's name: a new one ([initial] empty), or a new name for
/// an existing one. Null when cancelled or left empty.
Future<String?> showTomBoardColumnNameDialog(
  BuildContext context, {
  String initial = '',
}) => TomDialogs.showDialog<String>(
  context: context,
  builder: (_) => _ColumnNameDialog(initial: initial),
).then((value) => (value == null || value.isEmpty) ? null : value);

class _ColumnNameDialog extends TomStatefulWidget {
  _ColumnNameDialog({required this.initial});

  final String initial;

  @override
  State<_ColumnNameDialog> createState() => _ColumnNameDialogState();
}

class _ColumnNameDialogState extends TomState<_ColumnNameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final field = TomTextField(
      key: const Key('tom-board-column-name'),
      tomId: 'columnName.nameField',
      controller: _name,
      autofocus: true,
      onSubmitted: (value) => Navigator.pop(context, value.trim()),
    );
    final actions = [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomFilledButton(
        key: const Key('tom-board-column-name-ok'),
        tomId: 'columnName.okButton',
        onPressed: () => Navigator.pop(context, _name.text.trim()),
      ),
    ];
    return widget.initial.isEmpty
        ? TomAlertDialog(
            tomId: 'columnName.newColumnDialog',
            content: field,
            actions: actions,
          )
        : TomAlertDialog(
            tomId: 'columnName.renameColumnDialog',
            content: field,
            actions: actions,
          );
  }
}

/// Asks whether to delete [column]. True when confirmed.
Future<bool> showTomBoardDeleteColumnDialog(
  BuildContext context, {
  required BoardColumn column,
}) => TomDialogs.showDialog<bool>(
  context: context,
  builder: (_) => _DeleteColumnDialog(column: column),
).then((value) => value == true);

class _DeleteColumnDialog extends TomStatelessWidget {
  _DeleteColumnDialog({required this.column});

  final BoardColumn column;

  @override
  Widget buildContent(BuildContext context) => TomAlertDialog(
    tomId: 'deleteColumn.deleteDialog',
    params: {'column': column.name},
    content: column.manual
        ? TomText(tomId: 'deleteColumn.manualText')
        : TomText(tomId: 'deleteColumn.conditionText'),
    actions: [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context, false),
      ),
      TomFilledButton(
        key: const Key('tom-board-delete-column'),
        tomId: 'deleteColumn.deleteButton',
        onPressed: () => Navigator.pop(context, true),
      ),
    ],
  );
}

/// Asks whether to convert [column] between manual and condition-driven,
/// warning first: the two carry different state and neither can express the
/// other's. True when confirmed.
Future<bool> showTomBoardConvertColumnDialog(
  BuildContext context, {
  required BoardColumn column,
}) => TomDialogs.showDialog<bool>(
  context: context,
  builder: (_) => _ConvertColumnDialog(toManual: !column.manual),
).then((value) => value == true);

class _ConvertColumnDialog extends TomStatelessWidget {
  _ConvertColumnDialog({required this.toManual});

  final bool toManual;

  @override
  Widget buildContent(BuildContext context) {
    final actions = [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context, false),
      ),
      TomFilledButton(
        key: const Key('tom-board-convert-column'),
        tomId: 'convertColumn.convertButton',
        onPressed: () => Navigator.pop(context, true),
      ),
    ];
    return toManual
        ? TomAlertDialog(
            tomId: 'convertColumn.toManualDialog',
            content: TomText(tomId: 'convertColumn.toManualText'),
            actions: actions,
          )
        : TomAlertDialog(
            tomId: 'convertColumn.toConditionDialog',
            content: TomText(tomId: 'convertColumn.toConditionText'),
            actions: actions,
          );
  }
}

/// Asks which column of [board] to move [card] to, from column [from].
/// Null when cancelled.
Future<int?> showTomBoardMoveDialog(
  BuildContext context, {
  required Board board,
  required BoardCard card,
  required int from,
}) => TomDialogs.showDialog<int>(
  context: context,
  builder: (_) => _MoveDialog(board: board, card: card, from: from),
);

class _MoveDialog extends TomStatelessWidget {
  _MoveDialog({required this.board, required this.card, required this.from});

  final Board board;
  final BoardCard card;
  final int from;

  @override
  Widget buildContent(BuildContext context) => TomSimpleDialog(
    key: const Key('tom-board-move-dialog'),
    tomId: 'moveCard.moveDialog',
    params: {'card': card.title},
    children: [
      for (final (index, column) in board.columns.indexed)
        index == from
            ? TomSimpleDialogOption(
                key: Key('tom-board-move-to-$index'),
                tomId: 'moveCard.hereOption',
                // The option's caption is its child (i18n.md § 3): a
                // TomText with the option's own id reads its label.
                child: TomText(
                  tomId: 'moveCard.hereOption',
                  params: {'column': column.name},
                ),
              )
            : TomSimpleDialogOption(
                key: Key('tom-board-move-to-$index'),
                tomId: 'moveCard.columnOption',
                onPressed: () => Navigator.pop(context, index),
                child: TomText(
                  tomId: 'moveCard.columnOption',
                  params: {'column': column.name},
                ),
              ),
    ],
  );
}
