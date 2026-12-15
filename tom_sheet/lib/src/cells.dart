/// Copy, paste, fill and clear of cells as **writes**: what each operation
/// puts at which address (a cell, or null for empty), for a host to store as
/// one edit.
///
/// What moves is a cell's **source**: a literal verbatim, a formula with its
/// relative references shifted by the offset and its `$`-absolute parts kept,
/// and an embedded cell as it is — or through the host's [SheetCellMover],
/// which a host whose embedded objects name things relative to where they sit
/// supplies.
library;

import 'package:tom_formula/tom_formula.dart';

import 'sheet.dart';

/// [formula] as it reads after being copied [columns] to the right and [rows]
/// down (either may be negative): every relative row or column moves, every
/// `$`-absolute one stays.
///
/// A reference whose relative part would move off the sheet — left of `A` or
/// above row 1 — becomes `#REF!`: there is no cell it could name. A range
/// becomes `#REF!` as a whole when either corner does.
///
/// [sheet], when given, rewrites the sheet string of a reference into
/// another sheet (null leaves it as written) — what a paste needs when sheet
/// strings are written relative to where the formula sits. A reference to
/// another sheet is shifted like a local one.
///
/// A formula that does not parse is returned unchanged: a rewrite that cannot
/// read it has nothing to move. So is a formula a zero offset and no [sheet]
/// rewrite leave alone, so that a copy does not reformat the source it copies.
String sheetShiftFormula(
  String formula, {
  required int columns,
  required int rows,
  String? Function(String sheet)? sheet,
}) {
  if (columns == 0 && rows == 0 && sheet == null) return formula;
  return rewriteFormulaReferences(
    formula,
    (reference) => _shift(reference, columns, rows, sheet),
  );
}

FormulaNode _shift(
  FormulaNode reference,
  int columns,
  int rows,
  String? Function(String sheet)? rebase,
) {
  String? sheetOf(String? written) => written == null || rebase == null
      ? written
      : (rebase(written) ?? written);
  int? column(int at, bool absolute) {
    final moved = absolute ? at : at + columns;
    return moved < 0 ? null : moved;
  }

  int? row(int at, bool absolute) {
    final moved = absolute ? at : at + rows;
    return moved < 1 ? null : moved;
  }

  switch (reference) {
    case CellReference():
      final c = column(reference.address.column, reference.absoluteColumn);
      final r = row(reference.address.row, reference.absoluteRow);
      if (c == null || r == null) return const ErrorLiteral(FormulaError.ref);
      return CellReference(
        CellAddress(c, r),
        absoluteColumn: reference.absoluteColumn,
        absoluteRow: reference.absoluteRow,
        sheet: sheetOf(reference.sheet),
      );
    case RangeReference():
      final c1 = column(reference.start.column, reference.startAbsoluteColumn);
      final r1 = row(reference.start.row, reference.startAbsoluteRow);
      final c2 = column(reference.end.column, reference.endAbsoluteColumn);
      final r2 = row(reference.end.row, reference.endAbsoluteRow);
      if (c1 == null || r1 == null || c2 == null || r2 == null) {
        return const ErrorLiteral(FormulaError.ref);
      }
      // A range with one absolute corner can turn inside out when the other
      // corner moves past it; the rectangle is the same, so each axis is put
      // back in order with its `$` marker travelling with its coordinate.
      final (left, leftAbs, right, rightAbs) = c1 <= c2
          ? (c1, reference.startAbsoluteColumn, c2, reference.endAbsoluteColumn)
          : (
              c2,
              reference.endAbsoluteColumn,
              c1,
              reference.startAbsoluteColumn,
            );
      final (top, topAbs, bottom, bottomAbs) = r1 <= r2
          ? (r1, reference.startAbsoluteRow, r2, reference.endAbsoluteRow)
          : (r2, reference.endAbsoluteRow, r1, reference.startAbsoluteRow);
      return RangeReference(
        CellAddress(left, top),
        CellAddress(right, bottom),
        startAbsoluteColumn: leftAbs,
        startAbsoluteRow: topAbs,
        endAbsoluteColumn: rightAbs,
        endAbsoluteRow: bottomAbs,
        sheet: sheetOf(reference.sheet),
      );
    default:
      return reference;
  }
}

/// How a cell reads moved [columns] to the right and [rows] down.
typedef SheetCellMover =
    FormulaCell Function(
      FormulaCell cell, {
      required int columns,
      required int rows,
    });

/// The default [SheetCellMover]: a literal and an embedded cell as they are,
/// a formula shifted ([sheetShiftFormula]).
FormulaCell sheetMoveCell(
  FormulaCell cell, {
  required int columns,
  required int rows,
}) => switch (cell.kind) {
  FormulaCellKind.formula => FormulaCell.formula(
    sheetShiftFormula(cell.formula!, columns: columns, rows: rows),
  ),
  _ => cell,
};

/// A rectangle of copied cells: their sources, where they came from, and the
/// plain-text flavor a target that is not a spreadsheet receives.
class SheetClip {
  /// Where the cells were copied from.
  final CellRect source;

  /// The populated cells of [source], by their address there. An address of
  /// [source] with no entry was empty, and pastes as empty.
  final Map<CellAddress, FormulaCell> cells;

  /// The plain-text flavor: the computed values, never the formulas.
  final String text;

  const SheetClip({
    required this.source,
    required this.cells,
    required this.text,
  });

  /// Copies [rect] of [sheet]. [text] is the plain-text flavor; without one,
  /// each cell's text is [textOf] (the computed value, typically), a single
  /// cell bare and a range as tab-separated rows.
  factory SheetClip.copy(
    Sheet sheet,
    CellRect rect, {
    required String Function(CellAddress address) textOf,
    String? text,
  }) {
    final cells = <CellAddress, FormulaCell>{
      for (final entry in sheet.cells.entries)
        if (rect.contains(entry.key)) entry.key: entry.value,
    };
    return SheetClip(
      source: rect,
      cells: cells,
      text:
          text ??
          [
            for (var r = rect.topLeft.row; r <= rect.bottomRight.row; r++)
              [
                for (
                  var c = rect.topLeft.column;
                  c <= rect.bottomRight.column;
                  c++
                )
                  cells[CellAddress(c, r)] == null
                      ? ''
                      : textOf(CellAddress(c, r)),
              ].join('\t'),
          ].join('\n'),
    );
  }

  /// A clip of [text] that came from outside, to be pasted at [at].
  ///
  /// Rows are lines; cells are split on tabs — what every spreadsheet puts
  /// on the clipboard — or, for a line written as a Markdown table row
  /// (`| a | b |`), on its pipes, with the `| --- |` rule line dropped. Each
  /// cell is read as a typed entry: a leading `=` is a formula, numeric text
  /// a number, anything else a string, and an empty cell is empty. Formulas
  /// are taken as written and not shifted: text carries no position to shift
  /// from.
  factory SheetClip.fromText(String text, {required CellAddress at}) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    final table =
        lines.isNotEmpty &&
        lines.every((line) {
          final t = line.trim();
          return t.length >= 2 && t.startsWith('|') && t.endsWith('|');
        });
    final rows = <List<String>>[];
    for (final line in lines) {
      if (!table) {
        rows.add(line.split('\t'));
        continue;
      }
      final t = line.trim();
      final cells = t
          .substring(1, t.length - 1)
          .split(RegExp(r'(?<!\\)\|'))
          .map((cell) => cell.trim().replaceAll(r'\|', '|'))
          .toList();
      if (cells.every((cell) => RegExp(r'^:?-{3,}:?$').hasMatch(cell))) {
        continue;
      }
      rows.add(cells);
    }
    final width = rows.isEmpty
        ? 1
        : rows.map((row) => row.length).reduce((a, b) => a > b ? a : b);
    final cells = <CellAddress, FormulaCell>{};
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final raw = rows[r][c];
        if (raw.isEmpty) continue;
        cells[CellAddress(at.column + c, at.row + r)] = raw.startsWith('=')
            ? FormulaCell.formula(raw)
            : FormulaCell.value(num.tryParse(raw) ?? raw);
      }
    }
    return SheetClip(
      source: CellRect(
        at,
        CellAddress(
          at.column + width - 1,
          at.row + (rows.isEmpty ? 1 : rows.length) - 1,
        ),
      ),
      cells: cells,
      text: text,
    );
  }

  /// What pasting this clip with its top-left at [at] writes: every cell of
  /// the clip's rectangle, the empty ones as empty, so a paste replaces what
  /// was under it, each moved by the offset through [move].
  Map<CellAddress, FormulaCell?> pasteWrites(
    CellAddress at, {
    SheetCellMover move = sheetMoveCell,
  }) {
    final columns = at.column - source.topLeft.column;
    final rows = at.row - source.topLeft.row;
    return {
      for (var r = source.topLeft.row; r <= source.bottomRight.row; r++)
        for (var c = source.topLeft.column; c <= source.bottomRight.column; c++)
          CellAddress(c + columns, r + rows): switch (cells[CellAddress(
            c,
            r,
          )]) {
            null => null,
            final cell => move(cell, columns: columns, rows: rows),
          },
    };
  }

  /// The rectangle a paste at [at] writes.
  CellRect pastedAt(CellAddress at) => CellRect(
    at,
    CellAddress(at.column + source.width - 1, at.row + source.height - 1),
  );
}

/// Which way [sheetFillWrites] fills.
enum SheetFill {
  /// The top row of the range into every row below it.
  down,

  /// The left column of the range into every column right of it.
  right,
}

/// What filling [range] of [sheet] from its first row ([SheetFill.down]) or
/// first column ([SheetFill.right]) writes, each target moved by its distance
/// from its source exactly as a paste would. Empty when the range is one row
/// high filled down, or one column wide filled right.
Map<CellAddress, FormulaCell?> sheetFillWrites(
  Sheet sheet,
  CellRect range,
  SheetFill direction, {
  SheetCellMover move = sheetMoveCell,
}) {
  final writes = <CellAddress, FormulaCell?>{};
  final top = range.topLeft;
  final bottom = range.bottomRight;
  if (direction == SheetFill.down) {
    for (var c = top.column; c <= bottom.column; c++) {
      final source = sheet.cells[CellAddress(c, top.row)];
      for (var r = top.row + 1; r <= bottom.row; r++) {
        writes[CellAddress(c, r)] = source == null
            ? null
            : move(source, columns: 0, rows: r - top.row);
      }
    }
  } else {
    for (var r = top.row; r <= bottom.row; r++) {
      final source = sheet.cells[CellAddress(top.column, r)];
      for (var c = top.column + 1; c <= bottom.column; c++) {
        writes[CellAddress(c, r)] = source == null
            ? null
            : move(source, columns: c - top.column, rows: 0);
      }
    }
  }
  return writes;
}

/// What clearing [range] writes: every cell empty.
Map<CellAddress, FormulaCell?> sheetClearWrites(CellRect range) => {
  for (var r = range.topLeft.row; r <= range.bottomRight.row; r++)
    for (var c = range.topLeft.column; c <= range.bottomRight.column; c++)
      CellAddress(c, r): null,
};
