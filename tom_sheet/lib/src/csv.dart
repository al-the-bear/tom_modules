import 'package:tom_formula/tom_formula.dart';

import 'codec.dart';
import 'sheet.dart';

/// A sheet as comma-separated values (RFC 4180), the open standard a sheet
/// is exchanged in.
///
/// **Reading** ([decode]): one row per record and one cell per field, from
/// `A1`; a field is read as a typed entry as pasted text is
/// ([SheetClip.fromText]): a leading `=` is a formula, numeric text a number,
/// anything else a string, and an empty field an empty cell. Quoted fields
/// may hold the separator, line breaks and doubled quotes. Both `\r\n` and
/// `\n` end a record; an empty last record (the file's closing line break)
/// adds no row.
///
/// **Writing** ([encode]): every row from 1 to the last one holding a cell,
/// every column from `A` to the widest, a formula as its text (`=SUM(A1:A3)`,
/// so reading the file back gives the same sheet), a number as Dart writes
/// it, an embedded cell as its stored string ([SheetEmbeddedCodec.encode]).
/// A field holding the separator, a quote or a line break is quoted, quotes
/// doubled; records end with `\r\n`, as RFC 4180 has it. Column widths and
/// row heights are not part of the format and are not written.
class SheetCsvCodec {
  const SheetCsvCodec({
    this.separator = ',',
    this.embedded = SheetEmbeddedCodec.plain,
  });

  /// The field separator: `,` by default, `;` for the files some locales
  /// write.
  final String separator;

  /// How an embedded cell's object is written as text.
  final SheetEmbeddedCodec embedded;

  /// The sheet [text] holds.
  Sheet decode(String text) {
    final records = _records(text);
    final cells = <CellAddress, FormulaCell>{};
    for (var row = 0; row < records.length; row++) {
      final fields = records[row];
      for (var column = 0; column < fields.length; column++) {
        final raw = fields[column];
        if (raw.isEmpty) continue;
        cells[CellAddress(column, row + 1)] = raw.startsWith('=')
            ? FormulaCell.formula(raw)
            : FormulaCell.value(num.tryParse(raw) ?? raw);
      }
    }
    return Sheet(columns: const [], cells: cells);
  }

  /// [sheet] as comma-separated values.
  String encode(Sheet sheet) {
    if (sheet.cells.isEmpty) return '';
    var lastRow = 0;
    var widest = 0;
    for (final address in sheet.cells.keys) {
      if (address.row > lastRow) lastRow = address.row;
      if (address.column > widest) widest = address.column;
    }
    final out = StringBuffer();
    for (var row = 1; row <= lastRow; row++) {
      for (var column = 0; column <= widest; column++) {
        if (column > 0) out.write(separator);
        final cell = sheet.cells[CellAddress(column, row)];
        if (cell != null) out.write(_quoted(_textOf(cell)));
      }
      out.write('\r\n');
    }
    return out.toString();
  }

  String _textOf(FormulaCell cell) => switch (cell.kind) {
    FormulaCellKind.formula => cell.formula!,
    FormulaCellKind.embedded => embedded.encode(cell.embedded!),
    FormulaCellKind.value => cell.value == null ? '' : '${cell.value}',
  };

  String _quoted(String field) {
    final needsQuotes =
        field.contains(separator) ||
        field.contains('"') ||
        field.contains('\n') ||
        field.contains('\r');
    return needsQuotes ? '"${field.replaceAll('"', '""')}"' : field;
  }

  /// The records of [text], each a list of fields.
  List<List<String>> _records(String text) {
    final records = <List<String>>[];
    var fields = <String>[];
    final field = StringBuffer();
    var quoted = false;
    var i = 0;
    void endField() {
      fields.add(field.toString());
      field.clear();
    }

    void endRecord() {
      endField();
      records.add(fields);
      fields = <String>[];
    }

    while (i < text.length) {
      final char = text[i];
      if (quoted) {
        if (char == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          quoted = false;
        } else {
          field.write(char);
        }
        i++;
        continue;
      }
      if (char == '"' && field.isEmpty) {
        quoted = true;
      } else if (char == separator) {
        endField();
      } else if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') {
        endRecord();
        i++;
      } else if (char == '\n') {
        endRecord();
      } else {
        field.write(char);
      }
      i++;
    }
    // The last record, unless the text ended with its line break.
    if (field.isNotEmpty || fields.isNotEmpty || quoted) endRecord();
    return records;
  }
}
