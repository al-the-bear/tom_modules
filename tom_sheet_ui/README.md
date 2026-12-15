# tom_sheet_ui

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> This package is BSD-3-Clause licensed.

The spreadsheet grid over [`tom_sheet`](../tom_sheet/): a PlutoGrid of a
sheet's cells with their computed values, a formula bar, row heights and
column widths, copy, paste and fill, row and column commands, and *Show as
Dart*. The host owns the sheet's storage through an editor interface and draws
what its embedded cells hold.

## Overview

- **The grid** (`TomSheetGrid`) draws a `Sheet` with a `tom_formula`
  `SheetEngine` over its cells — the host's, or one the grid builds and
  rebuilds after every edit. A formula shows its computed value in italic; a
  literal its value; an embedded cell is drawn by the host's
  `embeddedCellBuilder`, scrolling within its row. A typed edit — in a cell
  or in the formula bar — goes through `SheetEngine.setRaw`, which
  recalculates its readers. An embedded cell takes no typing; its text
  (`embeddedText`) shows read-only in the bar, with *Open* when the host gives
  `onOpenEmbedded`. An editable grid shows at least A–J and rows 1–30 and one
  empty column and row past the content; a grid that is no editor shows only
  what the sheet has and always draws its scrollbars. Where nothing bounds
  its height it takes its rows' own (`embeddedHeight`), capped at
  `maxEmbeddedHeight`.
- **The editor** (`TomSheetEditor`) is where every change goes — a stored
  cell edit, paste, fill, clear, a row or column operation, a row height, the
  widths of one column drag — each one edit for the host to record.
  `TomSheetMemoryEditor` keeps a sheet in memory. Without an editor the grid
  is a view: it scrolls, selects and copies.
- **Row heights** come from `Sheet.heightOf` and are drawn through the fork's
  per-row `PlutoRow.height`; dragging the divider under a row number redraws
  the row as it goes and stores the height when the pointer lifts. A column
  resize stores the widths when the pointer lifts.
- **Copy and paste** (`TomSheetClipboard`) move cell sources: a copy puts the
  computed values on the text clipboard (`TomSheetTextClipboard`, the system's
  by default) and holds the `SheetClip`; a paste while the clipboard still
  holds that text pastes the sources, formulas shifted, and text copied
  elsewhere pastes as typed entries. A host makes the clip itself with
  `copyClip` when its embedded cells have a text of their own. Ctrl/Cmd+C, V,
  D (fill down) and R (fill right) work over the selection.
- **Commands** (`TomSheetCommand`): `TomSheetGridState.commandsAt` lists a
  cell's commands in menu order — Copy, Paste, Fill down, Fill right, the
  host's `hostCommands`, Clear, the six row and column commands
  (`tomSheetShiftCommands`, `tomSheetShiftFor`) and *Show as Dart* on a
  formula cell — drawn as the cell's context menu on a right-click. A host
  that draws menus itself is asked first (`onContextMenu`), and a host that
  offers the commands elsewhere reaches the same list through a
  `TomSheetGridController`, which also exposes the active cell and the
  selection.
- **Show as Dart** (`showTomSheetFormulaAsDart`) shows a formula's lowered
  Dart expression in a copyable, read-only panel — diagnostic only.
- **References**: a host that knows which sheets a formula reads gives
  `referencesOf`, shown as a tooltip on the cell and beside the bar, and
  `onPickReference`, which the bar's *Insert a reference* inserts as
  `'<sheet>'!A1`.

## Texts and authorization

Texts and elements are in `lib/resources/tom_sheet_ui_en.json` and
`tom_sheet_ui_auth.json`, read under the scope the grid is constructed in. A
grid whose `grid.sheetEditor` is below `write` (the `read` grade included)
changes nothing and offers only what changes nothing; a command whose element
is not shown is left out, and one that is shown and not granted is disabled.

## The pluto_grid fork

The grid takes `pluto_grid` 8.1.0 from the `al-the-bear/tom_pluto_grid` fork,
branch `tom/8.1.0-row-heights`: upstream lays every row out at one fixed
extent, and the fork adds per-row heights and paints an always-shown
scrollbar's horizontal thumb before the first sideways scroll. What the
branch carries is recorded in [`pluto_grid_fork.yaml`](pluto_grid_fork.yaml)
and held by `test/woneqrb11_fork_conformance_test.dart`; both changes are
offered upstream, and the dependency goes back to pub.dev once a release
carries them. While it takes the fork by git, this package cannot be
published to pub.dev. See [THIRD_PARTY.md](THIRD_PARTY.md).

## Usage

```dart
final sheet = const SheetCodec().sheetFromContent({
  'cells': {
    'A1': {'value': 2},
    'B1': {'formula': '=A1*10'},
  },
});
final grid = runInScopePath(
  'tom_sheet_ui',
  () => TomSheetGrid(sheet: sheet, editor: TomSheetMemoryEditor(sheet)),
);
```

## License

BSD-3-Clause; see [LICENSE](LICENSE).
