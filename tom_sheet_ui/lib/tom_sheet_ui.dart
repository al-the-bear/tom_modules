/// The spreadsheet grid over `tom_sheet`.
///
/// [TomSheetGrid] draws a `tom_sheet` `Sheet` in a PlutoGrid — computed values, per-row
/// heights, column widths, a formula bar — and sends every change through a
/// [TomSheetEditor], the host's storage of the sheet; [TomSheetMemoryEditor]
/// keeps a sheet in memory. An embedded cell is drawn by the host's
/// [TomSheetEmbeddedCellBuilder]. Copy and paste move cell sources through
/// [TomSheetClipboard]; a cell's commands ([TomSheetCommand]) are its context
/// menu, and a host may offer them elsewhere through a
/// [TomSheetGridController].
///
/// Texts and authorization are read under the scope the grid is constructed
/// in (`lib/resources/tom_sheet_ui_en.json`, `tom_sheet_ui_auth.json`); a
/// grid whose `grid.sheetEditor` is below `write` changes nothing.
///
/// License: BSD-3-Clause.
library;

export 'src/cell_view.dart';
export 'src/clipboard.dart';
export 'src/commands.dart';
export 'src/dart_panel.dart';
export 'src/editor.dart';
export 'src/formula_bar.dart';
export 'src/grid.dart';
export 'src/grid_style.dart';
export 'src/row_header.dart';
