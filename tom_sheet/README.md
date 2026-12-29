# tom_sheet

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

A spreadsheet model over `tom_formula`'s cells: the sheet, its codec, its row
and column operations and its cell operations. Pure Dart: no Flutter, no
storage. The grid is [`tom_sheet_ui`](../tom_sheet_ui/).

## Overview

- **The sheet** (`Sheet`) is its cells by address (`tom_formula`'s
  `FormulaCell` keyed by `CellAddress`), its column definitions
  (`SheetColumn`: the key is the column's letters, a width when it has one)
  and its row overrides (`SheetRow`: a 1-based row and its height). A cell is
  a literal, a formula, or an **embedded** object — whatever a host places in
  a cell; the sheet never looks inside one. `heightOf` is a row's height: its
  override, else `embeddedRowFactor` (4) × the base for a row holding an
  embedded cell, else the base. `write`, `setRowHeight` and
  `setColumnWidth` (which declares the columns before it) edit it; `copy`
  shares nothing with the original. A sheet's cells map is kept as given, so a
  `SheetEngine` over it computes over the sheet itself.
- **The codec** (`SheetCodec`) converts a sheet to and from a plain map:
  `columns`, `rows` and `cells` by A1 address, each cell exactly one of
  `value`, `formula` or `$ref`. An embedded cell is stored through the host's
  `SheetEmbeddedCodec` (`SheetEmbeddedCodec.plain` keeps the string). A
  `columns` list whose keys are not their positions' letters is refused with a
  `SheetColumnKeyException`. Writing is deterministic — columns in order, rows
  by number, cells by column then row — and declares every column a cell sits
  in.
- **CSV** (`SheetCsvCodec`): the sheet as comma-separated values (RFC 4180),
  the open standard it is exchanged in. Fields read as typed entries from
  `A1` (a leading `=` a formula, numeric text a number); writing covers every
  row and column up to the last cell, writes formulas as their text (so a
  file reads back to the same sheet), quotes where needed and ends records
  with `\r\n`. The separator can be `;`. Widths and heights are not part of
  the format.
- **Row and column operations** (`SheetShift`): insert or delete rows or
  columns at a 0-based index. `applyTo` moves the cells, re-letters the
  columns with their widths, moves the row overrides and rewrites every
  formula so it keeps reading the cells it read — `$`-absolute references
  included, a reference to a deleted cell becoming `#REF!`, a range narrowing
  or widening. A host says which sheet strings name this sheet (`isSelf`);
  `rewriteFormula` does the same for a formula on another sheet that reads
  this one, and `moveAnchor` for a host's anchor on a cell. A shift has a map
  form (`toMap` / `fromMap`).
- **Cell operations** as writes — what each puts at which address, for a host
  to store as one edit: `SheetClip` (copy a rectangle's sources and their text
  flavor, `SheetClip.fromText` for text copied elsewhere — tabs or a Markdown
  table, a leading `=` a formula, numbers numbers; `pasteWrites` and
  `pastedAt`), `sheetFillWrites` (down or right) and `sheetClearWrites`.
  A copied formula moves by `sheetShiftFormula`: relative references by the
  offset, `$` parts kept, off the sheet `#REF!`. An embedded cell moves as it
  is, or through the host's `SheetCellMover`.

## Usage

```dart
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

void main() {
  const codec = SheetCodec();
  final sheet = codec.sheetFromContent({
    'cells': {
      'A1': {'value': 2},
      'A2': {'value': 3},
      'B1': {'formula': '=SUM(A1:A2)'},
    },
  });
  final shifted = SheetShift.insertRows(0).applyTo(sheet);
  print(shifted.cells[CellAddress.parse('B2')]!.formula); // =SUM(A2:A3)
  print(codec.contentFromSheet(shifted)['cells']);
}
```

## License

BSD-3-Clause; see [LICENSE](LICENSE).
