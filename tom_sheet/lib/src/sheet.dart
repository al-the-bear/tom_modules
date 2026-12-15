import 'package:tom_formula/tom_formula.dart';

/// A column definition: its key — its position's letters (`A`, `B`, …,
/// `AA`) — and its width, when it has one of its own.
class SheetColumn {
  final String key;
  final double? width;

  const SheetColumn({required this.key, this.width});
}

/// A row override: the row's height, set by dragging its divider. A row with
/// no entry is drawn at the default height ([Sheet.heightOf]).
class SheetRow {
  /// 1-based row number, as in an A1 address.
  final int row;
  final double? height;

  const SheetRow({required this.row, this.height});
}

/// A spreadsheet: its cells by address, its column definitions and its row
/// overrides.
///
/// A cell is a `tom_formula` [FormulaCell]: a literal, a formula, or an
/// embedded object — whatever a host places in a cell (a part of its own
/// document, a picture). The sheet does not look inside an embedded object;
/// the codec reads and writes it through the host's [SheetEmbeddedCodec].
class Sheet {
  final List<SheetColumn> columns;
  final Map<CellAddress, FormulaCell> cells;

  /// The row overrides, so that a write keeps them and a row operation can
  /// move them with their rows.
  final List<SheetRow> rows;

  /// [columns] and [rows] are copied, so a sheet built from a constant
  /// list can still be edited; [cells] is kept as given, because an engine
  /// computes over that map and an edit made through it is the sheet's.
  Sheet({
    required List<SheetColumn> columns,
    Map<CellAddress, FormulaCell>? cells,
    List<SheetRow>? rows,
  }) : columns = [...columns],
       cells = cells ?? {},
       rows = [...?rows];

  /// Highest row number present, or 0 for an empty sheet.
  int get maxRow => cells.isEmpty
      ? 0
      : cells.keys.map((a) => a.row).reduce((a, b) => a > b ? a : b);

  /// The multiple of the base height a row holding an embedded cell
  /// defaults to: room for what it shows.
  static const int embeddedRowFactor = 4;

  /// The height of [row] (1-based): its override when it has one, else
  /// [embeddedRowFactor] × [base] when the row holds an embedded cell, else
  /// [base].
  double heightOf(int row, {required double base}) {
    for (final override in rows) {
      if (override.row == row && override.height != null) {
        return override.height!;
      }
    }
    final holdsEmbedded = cells.entries.any(
      (entry) =>
          entry.key.row == row && entry.value.kind == FormulaCellKind.embedded,
    );
    return holdsEmbedded ? base * embeddedRowFactor : base;
  }

  /// Writes [writes] into the cells: a cell, or null to empty the address.
  void write(Map<CellAddress, FormulaCell?> writes) {
    for (final MapEntry(key: address, value: cell) in writes.entries) {
      if (cell == null) {
        cells.remove(address);
      } else {
        cells[address] = cell;
      }
    }
  }

  /// Sets row [row]'s height (1-based); null removes the override, so the
  /// row goes back to its default.
  void setRowHeight(int row, double? height) {
    rows.removeWhere((override) => override.row == row);
    if (height != null) rows.add(SheetRow(row: row, height: height));
  }

  /// Sets column [column]'s (0-based) width. A column past the declared ones
  /// is declared, with those before it: an editor shows and resizes columns
  /// no cell has reached yet.
  void setColumnWidth(int column, double width) {
    if (column < 0) throw RangeError.value(column, 'column');
    for (var c = columns.length; c <= column; c++) {
      columns.add(SheetColumn(key: CellAddress.lettersFromColumnIndex(c)));
    }
    columns[column] = SheetColumn(key: columns[column].key, width: width);
  }

  /// A copy that shares no list or map with this one.
  Sheet copy() =>
      Sheet(columns: [...columns], cells: {...cells}, rows: [...rows]);
}
