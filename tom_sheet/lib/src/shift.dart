/// A row or column insertion or deletion as a value — what it is, and what
/// it does to one sheet ([SheetShift.applyTo]) and to a formula of any sheet
/// that reads it ([SheetShift.rewriteFormula]).
library;

import 'package:tom_formula/tom_formula.dart';

import 'sheet.dart';

/// Which way a [SheetShift] runs.
enum SheetAxis { row, column }

/// One operation: insert or delete [count] rows or columns starting at
/// the **0-based** index [at].
///
/// 0-based because that is how an index counts; an A1 address is the other
/// coordinate system, and a row index is never one of those. Row index 0 is
/// row `1`.
class SheetShift {
  final SheetAxis axis;
  final int at;
  final int count;
  final bool insert;

  SheetShift._(this.axis, this.at, this.count, this.insert) {
    if (at < 0) throw RangeError.value(at, 'at', 'must not be negative');
    if (count < 1) throw RangeError.value(count, 'count', 'must be positive');
  }

  SheetShift.insertRows(int at, {int count = 1})
    : this._(SheetAxis.row, at, count, true);
  SheetShift.deleteRows(int at, {int count = 1})
    : this._(SheetAxis.row, at, count, false);
  SheetShift.insertColumns(int at, {int count = 1})
    : this._(SheetAxis.column, at, count, true);
  SheetShift.deleteColumns(int at, {int count = 1})
    : this._(SheetAxis.column, at, count, false);

  /// Where the 0-based coordinate [c] on this axis goes, or null when it was
  /// deleted.
  int? _moveIndex(int c) {
    if (c < at) return c;
    if (insert) return c + count;
    if (c < at + count) return null;
    return c - count;
  }

  int _coordinate(CellAddress a) =>
      axis == SheetAxis.row ? a.row - 1 : a.column;

  CellAddress _withCoordinate(CellAddress a, int c) => axis == SheetAxis.row
      ? CellAddress(a.column, c + 1)
      : CellAddress(c, a.row);

  /// Where the cell at [address] goes, or null when it was deleted.
  CellAddress? _moveAddress(CellAddress address) {
    final moved = _moveIndex(_coordinate(address));
    return moved == null ? null : _withCoordinate(address, moved);
  }

  /// [anchor] moved with its cell, null when its cell was deleted, and
  /// unchanged when it is not an A1 address at all — an anchor this
  /// operation cannot read is not one it may touch.
  String? moveAnchor(String anchor) {
    final CellAddress address;
    try {
      address = CellAddress.parse(anchor);
    } on FormatException {
      return anchor;
    }
    return _moveAddress(address)?.encode();
  }

  /// [reference] pointing at the same cells after the shift.
  ///
  /// **Every** reference moves, `$`-absolute ones included: `$` governs copy
  /// and fill, and a structural edit keeps a reference on its cell whatever its
  /// markers say. The markers themselves are kept, so the next fill behaves as
  /// the author set it up to. A reference whose cell was deleted becomes the
  /// `#REF!` literal. A range keeps whatever of it survives — an insert inside
  /// it widens it, a delete inside it narrows it — and is `#REF!` only when
  /// none of it does.
  FormulaNode _moveReference(FormulaNode reference) {
    switch (reference) {
      case CellReference():
        final moved = _moveAddress(reference.address);
        if (moved == null) return const ErrorLiteral(FormulaError.ref);
        return CellReference(
          moved,
          absoluteColumn: reference.absoluteColumn,
          absoluteRow: reference.absoluteRow,
          sheet: reference.sheet,
        );
      case RangeReference():
        final low = _coordinate(reference.start);
        final high = _coordinate(reference.end);
        int? first;
        int? last;
        for (var c = low; c <= high; c++) {
          final moved = _moveIndex(c);
          if (moved == null) continue;
          first ??= moved;
          last = moved;
        }
        if (first == null) return const ErrorLiteral(FormulaError.ref);
        return RangeReference(
          _withCoordinate(reference.start, first),
          _withCoordinate(reference.end, last!),
          startAbsoluteColumn: reference.startAbsoluteColumn,
          startAbsoluteRow: reference.startAbsoluteRow,
          endAbsoluteColumn: reference.endAbsoluteColumn,
          endAbsoluteRow: reference.endAbsoluteRow,
          sheet: reference.sheet,
        );
      default:
        return reference;
    }
  }

  /// [sheet] with this shift applied: cells re-keyed (deleted ones dropped),
  /// its own formulas rewritten, column definitions re-lettered with their
  /// widths, row overrides renumbered with their heights.
  ///
  /// A formula's references into *other* sheets are left alone — nothing
  /// about those sheets moved. A reference that names *this* sheet by its
  /// sheet string is a local reference in all but spelling: [isSelf] says
  /// which sheet strings do, and those move too.
  Sheet applyTo(Sheet sheet, {bool Function(String sheet)? isSelf}) {
    final cells = <CellAddress, FormulaCell>{};
    for (final entry in sheet.cells.entries) {
      final moved = _moveAddress(entry.key);
      if (moved == null) continue;
      final formula = entry.value.formula;
      cells[moved] = formula == null
          ? entry.value
          : FormulaCell.formula(
              rewriteFormula(
                formula,
                readsThisSheet: (s) => s == null || (isSelf?.call(s) ?? false),
              ),
            );
    }
    return Sheet(
      columns: axis == SheetAxis.column
          ? _columns(sheet.columns)
          : sheet.columns,
      cells: cells,
      rows: axis == SheetAxis.row ? _rows(sheet.rows) : sheet.rows,
    );
  }

  /// [formula] with each reference [readsThisSheet] accepts moved, given the
  /// reference's sheet string (null for the formula's own sheet).
  String rewriteFormula(
    String formula, {
    required bool Function(String? sheet) readsThisSheet,
  }) => rewriteFormulaReferences(
    formula,
    (reference) =>
        readsThisSheet(switch (reference) {
          CellReference(:final sheet) => sheet,
          RangeReference(:final sheet) => sheet,
          _ => null,
        })
        ? _moveReference(reference)
        : reference,
  );

  List<SheetColumn> _columns(List<SheetColumn> columns) {
    // A column's key is its position's letters, so the list is rebuilt
    // positionally and re-lettered; a width travels with its column.
    final widths = <double?>[for (final c in columns) c.width];
    // Past the declared columns there is nothing to shift: an insert there
    // declares nothing (the codec declares a column when a cell lands in it).
    if (insert) {
      if (at < widths.length) {
        widths.insertAll(at, List<double?>.filled(count, null));
      }
    } else if (at < widths.length) {
      final end = at + count > widths.length ? widths.length : at + count;
      widths.removeRange(at, end);
    }
    return [
      for (var i = 0; i < widths.length; i++)
        SheetColumn(
          key: CellAddress.lettersFromColumnIndex(i),
          width: widths[i],
        ),
    ];
  }

  List<SheetRow> _rows(List<SheetRow> rows) => [
    for (final row in rows)
      if (_moveIndex(row.row - 1) case final moved?)
        SheetRow(row: moved + 1, height: row.height),
  ];

  /// The shift as a plain map, and back ([fromMap]).
  Map<String, Object?> toMap() => {
    'axis': axis.name,
    'at': at,
    'count': count,
    'insert': insert,
  };

  static SheetShift fromMap(Map<String, Object?> map) => SheetShift._(
    SheetAxis.values.byName(map['axis']! as String),
    map['at']! as int,
    map['count']! as int,
    map['insert']! as bool,
  );

  @override
  bool operator ==(Object other) =>
      other is SheetShift &&
      other.axis == axis &&
      other.at == at &&
      other.count == count &&
      other.insert == insert;

  @override
  int get hashCode => Object.hash(axis, at, count, insert);

  @override
  String toString() =>
      '${insert ? 'insert' : 'delete'} ${axis.name}s at $at (x$count)';
}
