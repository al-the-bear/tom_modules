import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

/// One command of a cell: what the cell's context menu offers, and what a
/// host may offer elsewhere (a frame's menu) from the same list.
class TomSheetCommand {
  const TomSheetCommand({
    required this.id,
    required this.label,
    required this.run,
    this.enabled = true,
    this.tomId,
  });

  /// The command's id: `<group>.<name>` — `clipboard.copy`,
  /// `sheet.insertRowAbove`. A host's own commands use groups of their own
  /// or the grid's.
  final String id;

  /// The caption, resolved.
  final String label;

  final Future<void> Function() run;

  final bool enabled;

  /// The command's element id under the grid's scope, or null for a host's
  /// command, which names its own.
  final String? tomId;

  /// The menu group: [id] up to its first dot. A menu draws a divider
  /// between groups.
  String get group {
    final dot = id.indexOf('.');
    return dot < 0 ? id : id.substring(0, dot);
  }
}

/// The ids of the six row and column commands, in menu order.
const tomSheetShiftCommands = [
  tomSheetInsertRowAbove,
  tomSheetInsertRowBelow,
  tomSheetDeleteRow,
  tomSheetInsertColumnLeft,
  tomSheetInsertColumnRight,
  tomSheetDeleteColumn,
];

const tomSheetInsertRowAbove = 'sheet.insertRowAbove';
const tomSheetInsertRowBelow = 'sheet.insertRowBelow';
const tomSheetDeleteRow = 'sheet.deleteRow';
const tomSheetInsertColumnLeft = 'sheet.insertColumnLeft';
const tomSheetInsertColumnRight = 'sheet.insertColumnRight';
const tomSheetDeleteColumn = 'sheet.deleteColumn';

/// The row or column operation of the command [id] at [cell], or null for
/// an id that is not one of [tomSheetShiftCommands]. Above and left insert
/// at the cell's own index.
SheetShift? tomSheetShiftFor(String id, CellAddress cell) {
  final row = cell.row - 1;
  final column = cell.column;
  return switch (id) {
    tomSheetInsertRowAbove => SheetShift.insertRows(row),
    tomSheetInsertRowBelow => SheetShift.insertRows(row + 1),
    tomSheetDeleteRow => SheetShift.deleteRows(row),
    tomSheetInsertColumnLeft => SheetShift.insertColumns(column),
    tomSheetInsertColumnRight => SheetShift.insertColumns(column + 1),
    tomSheetDeleteColumn => SheetShift.deleteColumns(column),
    _ => null,
  };
}
