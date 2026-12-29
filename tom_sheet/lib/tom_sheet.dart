/// A spreadsheet model over `tom_formula`.
///
/// * [Sheet] — the cells, the columns with their widths and the rows with
///   their heights;
/// * [SheetCodec] — the sheet to and from a plain map, an embedded cell
///   through the host's [SheetEmbeddedCodec];
/// * [SheetShift] — a row or column inserted or deleted, applied to a sheet
///   and to a formula of any sheet that reads it, every reference kept on its
///   cell;
/// * [SheetClip], [sheetFillWrites], [sheetClearWrites], [sheetShiftFormula]
///   — copy, paste, fill and clear as cell writes a host stores as one edit.
library;

export 'src/cells.dart';
export 'src/codec.dart';
export 'src/csv.dart';
export 'src/sheet.dart';
export 'src/shift.dart';
