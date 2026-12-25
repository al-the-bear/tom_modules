import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:pluto_grid/pluto_grid.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import 'cell_view.dart';
import 'clipboard.dart';
import 'commands.dart';
import 'dart_panel.dart';
import 'editor.dart';
import 'formula_bar.dart';
import 'grid_style.dart';
import 'row_header.dart';

/// A host that draws a cell's context menu: given the cell, the position in
/// global coordinates and the cell's commands; answers whether it drew one.
typedef TomSheetContextMenu = Future<bool> Function(
  CellAddress cell,
  Offset position,
  List<TomSheetCommand> commands,
);

/// What a host does with a grid that is not a callback of its own: the
/// active cell, the selection and the cell's commands.
class TomSheetGridController {
  TomSheetGridState? _state;

  /// The cell the formula bar shows and the commands act on.
  ValueListenable<CellAddress?> get active => _state!.active;

  /// The rectangle selected — the current cell stretched to the cell a
  /// shift-selection reached — or the active cell alone.
  CellRect? get selection => _state?.selection;

  /// The commands of [address], in menu order ([TomSheetGridState.commandsAt]).
  List<TomSheetCommand> commandsAt(CellAddress address) =>
      _state?.commandsAt(address) ?? const [];
}

/// A PlutoGrid over a [Sheet].
///
/// The grid's cell *values* hold the raw form (literal text or `=formula`);
/// display goes through [TomSheetCellView], which shows computed results for
/// formulas and draws embedded cells through the host's
/// [embeddedCellBuilder]. A typed edit goes through [SheetEngine.setRaw],
/// which recalculates dependents, and is stored through [editor].
///
/// Where it is an editor — an [editor] given, the grid's element granted
/// (`grid.sheetEditor`) and a bounded height — a formula bar sits above it.
/// An embedded cell holds no raw value in the grid and takes no typing; its
/// stored text shows read-only in the bar with an *Open* affordance when the
/// host gives one. Copy, paste and fill move cell sources, with references
/// shifted. A row-number column leads the grid; dragging the divider under a
/// row number sets the row's height, and resizing a column its width.
///
/// Every row is drawn at its height — [Sheet.heightOf]: its override, else 4×
/// [baseRowHeight] for a row holding an embedded cell, else the base —
/// through the grid's per-row `PlutoRow.height` (the `tom_pluto_grid` fork,
/// `pluto_grid_fork.yaml`).
class TomSheetGrid extends TomStatefulWidget {
  TomSheetGrid({
    super.key,
    required this.sheet,
    this.engine,
    this.revision = 0,
    this.editor,
    this.rowCount,
    this.embeddedCellBuilder,
    this.embeddedText,
    this.referencesOf,
    this.hostCommands,
    this.onOpenEmbedded,
    this.onPickReference,
    this.onActiveCell,
    this.onContextMenu,
    this.copyClip,
    this.clipboard = const TomSheetSystemClipboard(),
    this.controller,
  });

  /// The sheet shown — the one [engine] computes over.
  final Sheet sheet;

  /// The engine over [sheet]'s cells; without one the grid builds its own,
  /// again after every edit and whenever [sheet] is another.
  final SheetEngine? engine;

  /// Bumped by a host whose cells changed without a new [sheet] or
  /// [engine] — another sheet's edit recalculated this one: the grid
  /// redraws.
  final int revision;

  /// Where edits go; null makes the grid a view: it scrolls, selects and
  /// copies, and changes nothing.
  final TomSheetEditor? editor;

  /// Number of grid rows; null to size the grid from the sheet
  /// ([shownRows]).
  final int? rowCount;

  /// Draws an embedded cell's object.
  final TomSheetEmbeddedCellBuilder? embeddedCellBuilder;

  /// An embedded cell's text in the formula bar; default the object's
  /// `toString()`.
  final String Function(Object embedded)? embeddedText;

  /// The sheets a formula reads, one line each, shown as a tooltip on the
  /// cell and beside the formula bar.
  final List<String> Function(String formula)? referencesOf;

  /// A host's commands of a cell, placed after the clipboard group: given the
  /// cell and the range a command there acts on.
  final List<TomSheetCommand> Function(CellAddress cell, CellRect range)?
  hostCommands;

  /// Opens what the embedded cell at an address holds; null: nothing can.
  final void Function(CellAddress address)? onOpenEmbedded;

  /// Picks a sheet for the formula bar to reference, answering its sheet
  /// string; null: the bar offers no picker.
  final Future<String?> Function()? onPickReference;

  /// The current cell, or null when there is none — what a host anchors a
  /// selection on.
  final ValueChanged<CellAddress?>? onActiveCell;

  /// A host that draws the cell's context menu; when it draws nothing, or
  /// there is none, the grid draws its own.
  final TomSheetContextMenu? onContextMenu;

  /// The clip a copy of a range makes; default [SheetClip.copy] with each
  /// cell's computed value.
  final SheetClip Function(CellRect range)? copyClip;

  /// The plain-text clipboard a copy goes to.
  final TomSheetTextClipboard clipboard;

  final TomSheetGridController? controller;

  /// The height a grid of [rows] rows takes where nothing bounds it: header
  /// plus rows plus the grid's own chrome, capped so a large sheet embedded
  /// in a host is a scrolling band rather than the whole page. The rows are
  /// counted at their heights when [sheet] is given, at the base height
  /// otherwise.
  static double embeddedHeight(int rows, {Sheet? sheet}) {
    const chrome =
        2 * (PlutoGridSettings.gridPadding + PlutoGridSettings.gridBorderWidth);
    var body = 0.0;
    for (var r = 1; r <= rows; r++) {
      body +=
          (sheet?.heightOf(r, base: baseRowHeight) ?? baseRowHeight) +
          PlutoGridSettings.rowBorderWidth;
    }
    final natural = PlutoGridSettings.rowTotalHeight + body + chrome;
    return natural < maxEmbeddedHeight ? natural : maxEmbeddedHeight;
  }

  /// The cap on [embeddedHeight].
  static const double maxEmbeddedHeight = 400;

  /// The base row height — the height every row has unless it holds an
  /// embedded cell or carries an override.
  static const double baseRowHeight = PlutoGridSettings.rowHeight;

  /// The columns an editable grid shows at least — A to J.
  static const int minimumColumns = 10;

  /// The rows an editable grid shows at least.
  static const int minimumRows = 30;

  /// The columns the grid draws for [sheet]: every declared column and every
  /// column a cell sits in; an editable grid also at least [minimumColumns]
  /// and always one empty column past the content, so there is somewhere to
  /// type. None of the extra columns is stored until a cell lands in it.
  static int shownColumns(Sheet sheet, {required bool editable}) {
    var used = sheet.columns.length;
    for (final address in sheet.cells.keys) {
      if (address.column + 1 > used) used = address.column + 1;
    }
    if (!editable) return used;
    return used + 1 > minimumColumns ? used + 1 : minimumColumns;
  }

  /// The rows the grid draws for [sheet]: through the last row a cell uses;
  /// an editable grid also at least [minimumRows] and always one empty row
  /// below the content.
  static int shownRows(Sheet sheet, {required bool editable}) {
    final used = sheet.maxRow;
    if (!editable) return used;
    return used + 1 > minimumRows ? used + 1 : minimumRows;
  }

  @override
  State<TomSheetGrid> createState() => TomSheetGridState();
}

class TomSheetGridState extends TomState<TomSheetGrid> {
  /// The field of the leading row-number column. Not a column of the sheet:
  /// no address is ever derived from it.
  static const _rowHeaderField = '#';

  /// The texts outside widgets: the command labels.
  late final TomTexts _texts = TomTexts(_scope);

  TomScope get _scope => widget.constructionScope;

  late SheetEngine _ownEngine = SheetEngine(widget.sheet.cells);
  PlutoGridStateManager? _stateManager;
  int _generation = 0;

  /// The engine the grid computes with.
  SheetEngine get engine => widget.engine ?? _ownEngine;

  /// The cell the formula bar shows and the commands act on. Kept here, not
  /// only in PlutoGrid, because the grid is rebuilt on every edit and the
  /// cursor has to survive that.
  final ValueNotifier<CellAddress?> active = ValueNotifier(null);

  /// The row whose divider is being dragged, and the height it has reached.
  final ValueNotifier<(int, double)?> _rowDrag = ValueNotifier(null);

  /// Whether the grid takes edits: an editor, and the grid's element granted.
  bool get editable =>
      widget.editor != null && _allows(tomId: 'grid.sheetEditor');

  bool _allows({required String tomId}) {
    final path = TomCtr.resolvePath(tomId, _scope);
    return path == null || TomAuthorization.resolveAuth(path).isInteractive;
  }

  bool _shows(String tomId) {
    final path = TomCtr.resolvePath(tomId, _scope);
    return path == null || TomAuthorization.resolveAuth(path).isVisible;
  }

  Sheet get _sheet => widget.sheet;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(TomSheetGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._state = null;
      widget.controller?._state = this;
    }
    if (!identical(widget.sheet, oldWidget.sheet) ||
        !identical(widget.engine, oldWidget.engine) ||
        widget.revision != oldWidget.revision) {
      if (widget.engine == null) _ownEngine = SheetEngine(widget.sheet.cells);
      _generation++;
    }
  }

  /// Redraws after an edit that changed something.
  void _afterEdit(bool changed) {
    if (!changed || !mounted) return;
    setState(() {
      if (widget.engine == null) _ownEngine = SheetEngine(widget.sheet.cells);
      _generation++;
    });
  }

  // -------------------------------------------------------------------------
  // Selection

  /// The rectangle the user has selected — the current cell, stretched to the
  /// cell a shift-selection reached — or the [active] cell alone.
  CellRect? get selection {
    final manager = _stateManager;
    final current = manager == null
        ? null
        : _addressOf(manager.currentColumn?.field, manager.currentRowIdx);
    final anchor = current ?? active.value;
    if (anchor == null) return null;
    final reached = manager?.currentSelectingPosition;
    final end = reached == null || current == null
        ? null
        : _addressAt(manager!, reached);
    return CellRect(anchor, end ?? anchor);
  }

  /// The range a command opened at [address] acts on: the selection when the
  /// address lies in it, the cell alone otherwise.
  CellRect _rangeAt(CellAddress address) {
    final selected = selection;
    return selected != null && selected.contains(address)
        ? selected
        : CellRect(address, address);
  }

  CellAddress? _addressOf(String? field, int? rowIdx) {
    if (field == null || rowIdx == null || field == _rowHeaderField) {
      return null;
    }
    return CellAddress(CellAddress.columnIndexFromLetters(field), rowIdx + 1);
  }

  CellAddress? _addressAt(
    PlutoGridStateManager manager,
    PlutoGridCellPosition position,
  ) {
    final column = position.columnIdx;
    final row = position.rowIdx;
    if (column == null || row == null) return null;
    final columns = manager.refColumns;
    if (column < 0 || column >= columns.length) return null;
    return _addressOf(columns[column].field, row) ??
        // The row-number column: the row's first cell.
        CellAddress(0, row + 1);
  }

  // -------------------------------------------------------------------------
  // Commands

  TomSheetCommand _command(
    String id,
    Future<void> Function() run, {
    required String tomId,
    bool enabled = true,
    Map<String, Object?> params = const {},
  }) => TomSheetCommand(
    id: id,
    tomId: tomId,
    label: _texts.text('$tomId.label', params: params),
    enabled: enabled && _allows(tomId: tomId),
    run: run,
  );

  /// Every command for the cell at [address], in menu order: the clipboard
  /// group, the host's commands, *Clear cell*, the six row and column
  /// commands, and *Show as Dart*. The cell's context menu draws this list,
  /// and a host that offers the commands elsewhere draws the same one, so
  /// the two cannot offer different things. A command whose element is not
  /// shown is left out; one that is shown and not granted is disabled.
  ///
  /// A grid that is no editor offers what changes nothing: *Copy*, the
  /// host's commands and *Show as Dart* (diagnostic only).
  List<TomSheetCommand> commandsAt(CellAddress address) =>
      _scope.runInScope(() => _commandsAt(address));

  List<TomSheetCommand> _commandsAt(CellAddress address) {
    final editable = this.editable;
    final cell = _sheet.cells[address];
    final range = _rangeAt(address);
    final occupied = _sheet.cells.keys.any(range.contains);
    final formula = cell?.formula;
    final letters = CellAddress.lettersFromColumnIndex(address.column);
    final commands = [
      _command(
        'clipboard.copy',
        tomId: 'commands.copyMenuItem',
        () => copy(range),
      ),
      if (editable) ...[
        _command(
          'clipboard.paste',
          tomId: 'commands.pasteMenuItem',
          () async => paste(range.topLeft),
        ),
        _command(
          'clipboard.fill-down',
          tomId: 'commands.fillDownMenuItem',
          () async => fill(range, SheetFill.down),
          enabled: range.height > 1,
        ),
        _command(
          'clipboard.fill-right',
          tomId: 'commands.fillRightMenuItem',
          () async => fill(range, SheetFill.right),
          enabled: range.width > 1,
        ),
      ],
      ...?widget.hostCommands?.call(address, range),
      if (editable)
        range.width * range.height > 1
            ? _command(
                'cell.clear',
                tomId: 'commands.clearRangeMenuItem',
                () async => clear(range),
                enabled: occupied,
              )
            : _command(
                'cell.clear',
                tomId: 'commands.clearMenuItem',
                () async => clear(range),
                enabled: occupied,
              ),
      if (editable) ...[
        _command(
          tomSheetInsertRowAbove,
          tomId: 'commands.insertRowAboveMenuItem',
          () => restructure(tomSheetShiftFor(tomSheetInsertRowAbove, address)!),
        ),
        _command(
          tomSheetInsertRowBelow,
          tomId: 'commands.insertRowBelowMenuItem',
          () => restructure(tomSheetShiftFor(tomSheetInsertRowBelow, address)!),
        ),
        _command(
          tomSheetDeleteRow,
          tomId: 'commands.deleteRowMenuItem',
          () => restructure(tomSheetShiftFor(tomSheetDeleteRow, address)!),
          params: {'row': address.row},
        ),
        _command(
          tomSheetInsertColumnLeft,
          tomId: 'commands.insertColumnLeftMenuItem',
          () =>
              restructure(tomSheetShiftFor(tomSheetInsertColumnLeft, address)!),
        ),
        _command(
          tomSheetInsertColumnRight,
          tomId: 'commands.insertColumnRightMenuItem',
          () => restructure(
            tomSheetShiftFor(tomSheetInsertColumnRight, address)!,
          ),
        ),
        _command(
          tomSheetDeleteColumn,
          tomId: 'commands.deleteColumnMenuItem',
          () => restructure(tomSheetShiftFor(tomSheetDeleteColumn, address)!),
          params: {'column': letters},
        ),
      ],
      if (formula != null)
        _command(
          'formula.show-as-dart',
          tomId: 'commands.showAsDartMenuItem',
          () => showTomSheetFormulaAsDart(
            context,
            address: address,
            source: formula,
            scope: _scope,
            clipboard: widget.clipboard,
          ),
        ),
    ];
    return [
      for (final command in commands)
        if (command.tomId == null || _shows(command.tomId!)) command,
    ];
  }

  /// Opens the cell's context menu at [position] in global coordinates — what
  /// a right-click on a cell does: [commandsAt], grouped. When a host draws
  /// context menus it is asked first; the grid draws them itself when it has
  /// no host or the host drew nothing.
  Future<void> _showCommands(CellAddress address, Offset position) async {
    final commands = commandsAt(address);
    final host = widget.onContextMenu;
    if (host != null) {
      // The right-clicked cell becomes the current one, as a tap would make
      // it: the menu's entries act where the pointer is.
      if (active.value != address) {
        active.value = address;
        final manager = _stateManager;
        if (manager != null) _restoreActive(manager);
      }
      final drawn = await host(address, position, commands);
      if (drawn || !mounted) return;
    }
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final chosen = await _scope.runInScope(() {
      final items = <PopupMenuEntry<TomSheetCommand>>[];
      String? group;
      for (final command in commands) {
        if (group != null && command.group != group) {
          items.add(const PopupMenuDivider());
        }
        group = command.group;
        final key = Key('tom-sheet-command-${command.id}');
        // A right-click is a pointer's gesture, so the menu is a desktop
        // one: dense enough that every group fits on a laptop screen.
        final tomId = command.tomId;
        items.add(
          tomId == null
              ? PopupMenuItem(
                  key: key,
                  value: command,
                  enabled: command.enabled,
                  height: 36,
                  child: Text(command.label),
                )
              : TomPopupMenuItem(
                  key: key,
                  tomId: tomId,
                  value: command,
                  enabled: command.enabled,
                  height: 36,
                  child: Text(command.label),
                ),
        );
      }
      return showMenu<TomSheetCommand>(
        context: context,
        position: RelativeRect.fromRect(
          position & const Size(1, 1),
          Offset.zero & overlay.size,
        ),
        items: items,
      );
    });
    if (chosen == null || !mounted) return;
    await chosen.run();
  }

  // -------------------------------------------------------------------------
  // Edits

  /// Copies [range]: the sources to the grids' clipboard, the computed values
  /// as plain text to [TomSheetGrid.clipboard].
  Future<void> copy(CellRect range) => TomSheetClipboard.put(
    widget.copyClip?.call(range) ??
        SheetClip.copy(
          _sheet,
          range,
          textOf: (address) => engine.valueOf(address).display,
        ),
    widget.clipboard,
  );

  /// Pastes the clipboard with its top-left at [at]. Returns whether the
  /// sheet changed.
  Future<bool> paste(CellAddress at) async {
    final editor = widget.editor;
    if (editor == null || !editable) return false;
    final clip = await TomSheetClipboard.take(at, widget.clipboard);
    if (clip == null || !mounted) return false;
    final changed = await editor.paste(clip, at);
    _afterEdit(changed);
    return changed;
  }

  /// Fills [range] down or right from its first row or column. Returns
  /// whether anything changed.
  bool fill(CellRect range, SheetFill direction) {
    final editor = widget.editor;
    if (editor == null || !editable) return false;
    final changed = editor.fill(range, direction);
    _afterEdit(changed);
    return changed;
  }

  /// Empties [range].
  bool clear(CellRect range) {
    final editor = widget.editor;
    if (editor == null || !editable) return false;
    final changed = editor.clear(range);
    _afterEdit(changed);
    return changed;
  }

  /// Inserts or deletes rows or columns.
  Future<void> restructure(SheetShift shift) async {
    final editor = widget.editor;
    if (editor == null || !editable) return;
    await editor.restructure(shift);
    _afterEdit(true);
  }

  /// Applies a raw edit (as a user typing into the cell or the formula bar
  /// would) and stores it. Returns whether it was applied.
  ///
  /// An embedded cell is never edited as text: an edit aimed at one is
  /// refused here whatever sent it. An empty entry over a cell clears it.
  bool applyRawEdit(CellAddress address, String raw) {
    final editor = widget.editor;
    if (editor == null || !editable) return false;
    final cell = _sheet.cells[address];
    if (cell?.kind == FormulaCellKind.embedded) return false;
    if (raw.isEmpty) {
      return cell != null && clear(CellRect(address, address));
    }
    engine.setRaw(address, raw);
    editor.storeCellEdit(address);
    setState(() => _generation++);
    return true;
  }

  /// The raw form of [address] — what the formula bar and the in-cell editor
  /// show. An embedded cell's is its stored text.
  String _rawOf(CellAddress address) {
    final cell = _sheet.cells[address];
    if (cell == null) return '';
    return switch (cell.kind) {
      FormulaCellKind.formula => cell.formula!,
      FormulaCellKind.embedded =>
        widget.embeddedText?.call(cell.embedded!) ?? '${cell.embedded}',
      FormulaCellKind.value => formulaValueOfLiteral(cell.value).display,
    };
  }

  /// What the grid's own cell holds as its editable value: the raw form, and
  /// **nothing** for an embedded cell, which has no text to edit.
  String _plutoValueOf(CellAddress address) =>
      _sheet.cells[address]?.kind == FormulaCellKind.embedded
      ? ''
      : _rawOf(address);

  bool _isEmbeddedCell(PlutoRow row, PlutoCell cell) {
    // The row's number is its header cell's value — PlutoGrid's own indexes
    // move with sorting and paging, the number does not.
    final number = int.tryParse('${row.cells[_rowHeaderField]?.value}');
    if (number == null) return false;
    final address = _addressOf(cell.column.field, number - 1);
    return address != null &&
        _sheet.cells[address]?.kind == FormulaCellKind.embedded;
  }

  // -------------------------------------------------------------------------
  // Heights and widths

  /// The height row [row] (1-based) is drawn at: [Sheet.heightOf].
  double heightOf(int row) =>
      _sheet.heightOf(row, base: TomSheetGrid.baseRowHeight);

  /// What the grid's row carries as its own height.
  ///
  /// A grid that is no editor leaves a base-height row at null, so a sheet
  /// without overrides or embedded rows keeps PlutoGrid's fixed-extent list.
  /// An editor gives every row its height: the fork lays out a list with no
  /// row height at a fixed extent and one with any at the rows' extents, and
  /// a divider drag that gave the first row a height would switch the list
  /// and rebuild the row header under the pointer, ending the drag after its
  /// first move.
  double? _rowHeightOverride(int row) {
    final height = heightOf(row);
    return !editable && height == TomSheetGrid.baseRowHeight ? null : height;
  }

  /// Draws row [row] at [height] while a divider drag lasts — the grid's own
  /// row, not the sheet: the end of the drag writes, and the grid is rebuilt
  /// from the sheet then. Null puts the row back at its stored height (a
  /// cancelled drag).
  void _previewRowHeight(int row, double? height) {
    final manager = _stateManager;
    if (manager == null) return;
    for (final plutoRow in manager.refRows) {
      // The row's number is its header cell's value (see `_isEmbeddedCell`).
      if ('${plutoRow.cells[_rowHeaderField]?.value}' != '$row') continue;
      manager.setRowHeight(plutoRow, height ?? _rowHeightOverride(row));
      return;
    }
  }

  /// Stores [height] as row [row]'s height — the end of a divider drag.
  bool _setRowHeight(int row, double height) {
    final editor = widget.editor;
    if (editor == null || !editable) return false;
    final changed = editor.setRowHeight(row, height);
    _afterEdit(changed);
    return changed;
  }

  /// Stores every column PlutoGrid has been resized to since the sheet was
  /// drawn — called when the pointer that resized it lifts, so one drag is
  /// one edit.
  bool _commitColumnWidths() {
    final manager = _stateManager;
    final editor = widget.editor;
    if (manager == null || editor == null || !editable) return false;
    final resized = <(int, double)>[];
    for (final column in manager.refColumns) {
      if (column.field == _rowHeaderField) continue;
      final index = CellAddress.columnIndexFromLetters(column.field);
      final stored = _widthOf(column.field);
      if ((column.width - stored).abs() >= 0.5) {
        resized.add((index, column.width.roundToDouble()));
      }
    }

    if (resized.isEmpty) return false;
    final changed = editor.setColumnWidths(resized);
    _afterEdit(changed);
    return changed;
  }

  /// The width column [key] is drawn at: its declared width, or the grid's
  /// default for a column without one or not declared yet.
  double _widthOf(String key) {
    final index = CellAddress.columnIndexFromLetters(key);
    final declared = index < _sheet.columns.length
        ? _sheet.columns[index].width
        : null;
    return declared ?? PlutoGridSettings.columnWidth;
  }

  // -------------------------------------------------------------------------
  // Build

  @override
  Widget buildContent(BuildContext context) {
    final editable = this.editable;
    final rows =
        widget.rowCount ?? TomSheetGrid.shownRows(_sheet, editable: editable);
    final keys = [
      for (
        var c = 0;
        c < TomSheetGrid.shownColumns(_sheet, editable: editable);
        c++
      )
        CellAddress.lettersFromColumnIndex(c),
    ];
    final columns = <PlutoColumn>[
      // The row numbers, and the row dividers. First and frozen, so
      // PlutoGrid's column positions are the list's.
      PlutoColumn(
        title: '',
        field: _rowHeaderField,
        width: 48,
        minWidth: 32,
        type: PlutoColumnType.text(),
        readOnly: true,
        enableEditingMode: false,
        enableSorting: false,
        enableColumnDrag: false,
        enableContextMenu: false,
        enableDropToResize: false,
        frozen: PlutoColumnFrozen.start,
        cellPadding: EdgeInsets.zero,
        renderer: (rendererContext) => TomSheetRowHeader(
          row: rendererContext.rowIdx + 1,
          height: () => heightOf(rendererContext.rowIdx + 1),
          drag: _rowDrag,
          onPreview: _previewRowHeight,
          onResized: editable ? _setRowHeight : null,
          scope: _scope,
        ),
      ),
      for (final key in keys)
        PlutoColumn(
          title: key,
          field: key,
          width: _widthOf(key),
          type: PlutoColumnType.text(),
          enableEditingMode: editable,
          // An embedded cell takes no typing — PlutoGrid will not enter its
          // editor, so a keystroke on it does nothing.
          checkReadOnly: _isEmbeddedCell,
          renderer: (rendererContext) {
            final address = CellAddress(
              CellAddress.columnIndexFromLetters(key),
              rendererContext.rowIdx + 1,
            );
            return _scope.runInScope(
              () => TomSheetCellView(
                address: address,
                cell: _sheet.cells[address],
                engine: engine,
                embeddedBuilder: widget.embeddedCellBuilder,
                referencesOf: widget.referencesOf,
              ),
            );
          },
        ),
    ];
    // Each row at its height; the grid lays the list out by them.
    final plutoRows = <PlutoRow>[
      for (var r = 1; r <= rows; r++)
        PlutoRow(
          height: _rowHeightOverride(r),
          cells: {
            _rowHeaderField: PlutoCell(value: '$r'),
            for (final key in keys)
              key: PlutoCell(
                value: _plutoValueOf(
                  CellAddress(CellAddress.columnIndexFromLetters(key), r),
                ),
              ),
          },
        ),
    ];
    // Rebuild the grid from scratch on every edit: cell renderers read the
    // engine, so a fresh build shows recalculated values.
    final grid = TomLegacyMaterialHost(
      child: PlutoGrid(
        key: ValueKey(_generation),
        columns: columns,
        rows: plutoRows,
        configuration: PlutoGridConfiguration(
          style: tomSheetGridStyle(Theme.of(context)),
          shortcut: PlutoGridShortcut(actions: _shortcuts()),
          // A grid that is no editor — embedded in a host, or a version shown
          // for comparison — is narrower than its columns more often than not,
          // and nobody hovers a view to find out it scrolls: its scrollbars are
          // always drawn, so a clipped column is discoverable.
          scrollbar: PlutoGridScrollbarConfig(isAlwaysShown: !editable),
        ),
        onLoaded: (event) {
          _detachSelection();
          final manager = event.stateManager;
          _stateManager = manager;
          _restoreActive(manager);
          manager.addListener(_onManagerChanged);
        },
        onRowSecondaryTap: (event) {
          final address = _addressOf(event.cell.column.field, event.rowIdx);
          if (address == null) return;
          unawaited(_showCommands(address, event.offset));
        },
        onChanged: (event) {
          final address = _addressOf(event.column.field, event.rowIdx);
          if (address == null) return;
          applyRawEdit(address, event.value?.toString() ?? '');
        },
      ),
    );
    // A column resize is a drag on the header; it is stored when the pointer
    // lifts, so the whole drag is one edit.
    final resizable = editable
        ? Listener(onPointerUp: (_) => _commitColumnWidths(), child: grid)
        : grid;
    // A PlutoGrid lays itself out to fill its constraints, so it needs a
    // bounded height. Where nothing bounds it — a `Column` hands a non-flex
    // child an unbounded height — it takes exactly the rows' own height, up
    // to a cap above which it scrolls on its own. The formula bar is the
    // editor's, so it is drawn where the grid is one, in a place with a
    // bottom.
    // A cell *editor* is a text field, and a host offers text actions for it;
    // focus on the grid itself stays structural, which
    // `tomFocusedEditingSurface` decides.
    return TomEditingSurface(
      kind: TomEditingSurfaceKind.sheetCell,
      perform: editable ? tomPerformFocusedTextCommand : null,
      child: LayoutBuilder(
        builder: (context, constraints) => _scope.runInScope(() {
          if (!constraints.hasBoundedHeight) {
            return SizedBox(
              height: TomSheetGrid.embeddedHeight(rows, sheet: _sheet),
              child: resizable,
            );
          }
          if (!editable) return resizable;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder(
                valueListenable: active,
                builder: (context, address, _) =>
                    _scope.runInScope(() => _formulaBar(address)),
              ),
              Expanded(child: resizable),
            ],
          );
        }),
      ),
    );
  }

  Widget _formulaBar(CellAddress? address) {
    final cell = address == null ? null : _sheet.cells[address];
    final isEmbedded = cell?.kind == FormulaCellKind.embedded;
    final open = widget.onOpenEmbedded;
    return TomSheetFormulaBar(
      address: address,
      raw: address == null ? '' : _rawOf(address),
      isEmbedded: isEmbedded,
      editable: editable,
      onCommit: (text) {
        if (address != null) applyRawEdit(address, text);
      },
      referencesOf: widget.referencesOf,
      onOpenEmbedded: isEmbedded && open != null ? () => open(address!) : null,
      onPickReference: widget.onPickReference,
    );
  }

  /// Copy, paste, fill down and fill right, on Control and on Command — in
  /// place of PlutoGrid's own copy and paste, which move the grid's display
  /// strings rather than cell sources and write one edit per pasted cell.
  Map<ShortcutActivator, PlutoGridShortcutAction> _shortcuts() {
    final mine = <LogicalKeyboardKey, void Function()>{
      LogicalKeyboardKey.keyC: () {
        final range = selection;
        if (range != null) unawaited(copy(range));
      },
      if (editable) ...{
        LogicalKeyboardKey.keyV: () {
          final range = selection;
          if (range != null) unawaited(paste(range.topLeft));
        },
        LogicalKeyboardKey.keyD: () {
          final range = selection;
          if (range != null) fill(range, SheetFill.down);
        },
        LogicalKeyboardKey.keyR: () {
          final range = selection;
          if (range != null) fill(range, SheetFill.right);
        },
      },
    };
    return {
      ...PlutoGridShortcut.defaultActions,
      for (final MapEntry(:key, :value) in mine.entries) ...{
        LogicalKeySet(LogicalKeyboardKey.control, key): _GridAction(value),
        LogicalKeySet(LogicalKeyboardKey.meta, key): _GridAction(value),
      },
    };
  }

  /// The state manager once loaded (test hook).
  PlutoGridStateManager? get stateManager => _stateManager;

  /// Puts PlutoGrid's cursor back on [active] after a rebuild.
  void _restoreActive(PlutoGridStateManager manager) {
    final address = active.value;
    if (address == null) return;
    final rowIdx = address.row - 1;
    final field = CellAddress.lettersFromColumnIndex(address.column);
    if (rowIdx >= manager.refRows.length) return;
    final cell = manager.refRows[rowIdx].cells[field];
    if (cell == null) return;
    manager.setCurrentCell(cell, rowIdx, notify: false);
  }

  /// The address last reported, so the state manager's ordinary chatter — it
  /// notifies for scrolling, focus and every recalculated cell — does not
  /// re-report a cell that has not moved.
  CellAddress? _reported;

  void _onManagerChanged() {
    final manager = _stateManager;
    final address = _addressOf(
      manager?.currentColumn?.field,
      manager?.currentRowIdx,
    );
    // A keystroke, Enter or F2 on an embedded cell would open PlutoGrid's
    // text editor over it — read-only, by `checkReadOnly`, but an empty box
    // where the object was. The editor is never opened there.
    if (manager != null &&
        manager.isEditing &&
        address != null &&
        _sheet.cells[address]?.kind == FormulaCellKind.embedded) {
      manager.setEditing(false);
      return;
    }
    if (address != null && address != active.value) _setActive(address);
    if (address != _reported) {
      _reported = address;
      widget.onActiveCell?.call(address);
    }
  }

  /// Moves [active], after the frame when PlutoGrid notified mid-build.
  void _setActive(CellAddress address) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) active.value = address;
      });
      return;
    }
    active.value = address;
  }

  void _detachSelection() {
    _stateManager?.removeListener(_onManagerChanged);
    _stateManager = null;
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _detachSelection();
    active.dispose();
    _rowDrag.dispose();
    super.dispose();
  }
}

/// One of the grid's own key actions.
class _GridAction extends PlutoGridShortcutAction {
  final void Function() run;

  const _GridAction(this.run);

  @override
  void execute({
    required PlutoKeyManagerEvent keyEvent,
    required PlutoGridStateManager stateManager,
  }) {
    // While a cell is being edited the keys are the text field's.
    if (stateManager.isEditing) return;
    run();
  }
}
