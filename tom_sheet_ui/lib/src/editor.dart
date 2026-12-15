import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

/// Where a grid's edits go: the host's storage of the sheet.
///
/// The grid computes and draws; every change it makes goes through this, and
/// each call is one edit for the host to record. After a call that changed
/// something the grid redraws from the sheet it is given — a host that
/// replaces the sheet with the one it stored passes the new one in.
///
/// [TomSheetMemoryEditor] is the editor of a sheet held in memory.
abstract interface class TomSheetEditor {
  /// [address] was set through the engine — and so in the sheet the engine
  /// computes over — to what the user typed: store it. Returns whether the
  /// stored sheet changed.
  bool storeCellEdit(CellAddress address);

  /// Pastes [clip] with its top-left at [at]. Returns whether anything
  /// changed; a host that refuses the paste says why itself and returns
  /// false.
  Future<bool> paste(SheetClip clip, CellAddress at);

  /// Fills [range] from its first row or column. Returns whether anything
  /// changed.
  bool fill(CellRect range, SheetFill direction);

  /// Empties [range]. Returns whether anything changed.
  bool clear(CellRect range);

  /// Inserts or deletes rows or columns.
  Future<void> restructure(SheetShift shift);

  /// Sets row [row]'s (1-based) height — the end of a divider drag. Returns
  /// whether anything changed.
  bool setRowHeight(int row, double height);

  /// Sets the widths of the columns resized in one drag, each `(column,
  /// width)` with a 0-based column. Returns whether anything changed.
  bool setColumnWidths(List<(int, double)> widths);
}

/// The editor of a sheet held in memory: every edit applied to [sheet], with
/// [onChanged] told after each one that changed it.
class TomSheetMemoryEditor implements TomSheetEditor {
  TomSheetMemoryEditor(this.sheet, {this.onChanged});

  /// The sheet the grid shows and computes over.
  final Sheet sheet;

  /// Told after an edit that changed [sheet].
  final void Function()? onChanged;

  bool _changed(bool changed) {
    if (changed) onChanged?.call();
    return changed;
  }

  bool _write(Map<CellAddress, FormulaCell?> writes) {
    final before = sheet.copy().cells;
    sheet.write(writes);
    return _changed(!_sameCells(before, sheet.cells));
  }

  static bool _sameCells(
    Map<CellAddress, FormulaCell> a,
    Map<CellAddress, FormulaCell> b,
  ) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      final other = b[key];
      if (other == null ||
          other.kind != value.kind ||
          other.value != value.value ||
          other.formula != value.formula ||
          other.embedded != value.embedded) {
        return false;
      }
    }
    return true;
  }

  @override
  bool storeCellEdit(CellAddress address) => _changed(true);

  @override
  Future<bool> paste(SheetClip clip, CellAddress at) async =>
      _write(clip.pasteWrites(at));

  @override
  bool fill(CellRect range, SheetFill direction) {
    final writes = sheetFillWrites(sheet, range, direction);
    return writes.isNotEmpty && _write(writes);
  }

  @override
  bool clear(CellRect range) => _write(sheetClearWrites(range));

  @override
  Future<void> restructure(SheetShift shift) async {
    final shifted = shift.applyTo(sheet);
    sheet.cells
      ..clear()
      ..addAll(shifted.cells);
    sheet.columns
      ..clear()
      ..addAll(shifted.columns);
    sheet.rows
      ..clear()
      ..addAll(shifted.rows);
    onChanged?.call();
  }

  @override
  bool setRowHeight(int row, double height) {
    sheet.setRowHeight(row, height);
    return _changed(true);
  }

  @override
  bool setColumnWidths(List<(int, double)> widths) {
    for (final (column, width) in widths) {
      sheet.setColumnWidth(column, width);
    }
    return _changed(widths.isNotEmpty);
  }
}
