import 'package:tom_formula/tom_formula.dart';

import 'sheet.dart';

/// How a host's embedded cell object is stored: [decode] reads the string
/// stored under a cell's `$ref` key, [encode] writes the object back.
///
/// Without one, an embedded cell holds the stored string itself.
class SheetEmbeddedCodec {
  const SheetEmbeddedCodec({required this.decode, required this.encode});

  final Object Function(String stored) decode;
  final String Function(Object embedded) encode;

  static Object _keep(String stored) => stored;
  static String _toText(Object embedded) => '$embedded';

  /// Keeps the stored string as the embedded object.
  static const plain = SheetEmbeddedCodec(decode: _keep, encode: _toText);
}

/// A `columns` entry whose key is not its position's letters.
class SheetColumnKeyException extends FormatException {
  SheetColumnKeyException(this.position, this.key, this.expected)
    : super(
        'spreadsheet column ${position + 1} has key "$key"; a column\'s key '
        'is its positional letters "$expected"',
      );

  /// The column's 0-based position.
  final int position;

  /// The key it was stored with.
  final Object? key;

  /// The key its position has.
  final String expected;
}

/// Converts between a [Sheet] and its plain map: `columns` (each `{key,
/// width}`), `rows` (each `{key, height}`) and `cells` by A1 address, each
/// cell holding exactly one of `value`, `formula` or `$ref` (an embedded
/// object, through [embedded]).
///
/// Writing is deterministic — columns in order, rows by number, cells sorted
/// by column then row — so a sheet written twice is written the same.
class SheetCodec {
  const SheetCodec({this.embedded = SheetEmbeddedCodec.plain});

  /// How an embedded cell is stored.
  final SheetEmbeddedCodec embedded;

  /// The cell [map] holds — exactly one of `value`, `formula` or `$ref` — or
  /// a [FormatException] naming [address].
  FormulaCell cellFromMap(String address, Map<String, Object?> map) {
    final keys = map.keys.where(
      (k) => k == 'value' || k == 'formula' || k == r'$ref',
    );
    if (keys.length != 1) {
      throw FormatException(
        'Cell $address must hold exactly one of value/formula/\$ref, '
        'got: ${map.keys.join(', ')}',
      );
    }
    return switch (keys.first) {
      'formula' => FormulaCell.formula(map['formula'] as String),
      r'$ref' => FormulaCell.embedded(embedded.decode(map[r'$ref'] as String)),
      _ => FormulaCell.value(map['value']),
    };
  }

  /// [cell] as its map.
  Map<String, Object?> cellToMap(FormulaCell cell) => switch (cell.kind) {
    FormulaCellKind.value => {'value': cell.value},
    FormulaCellKind.formula => {'formula': cell.formula},
    FormulaCellKind.embedded => {r'$ref': embedded.encode(cell.embedded!)},
  };

  /// Reads a sheet from [content].
  ///
  /// A column's key is its position's letters, so a `columns` list whose
  /// keys do not run `A`, `B`, … in order is refused with a
  /// [FormatException] naming the column: the key is what every reader takes
  /// the column's address from, and one that disagreed with the position
  /// would show a column under the wrong letters and write its width to the
  /// wrong one. That refusal is a [SheetColumnKeyException]; a malformed cell
  /// is a plain [FormatException].
  Sheet sheetFromContent(Map<String, Object?> content) {
    final rawColumns = content['columns'] as List? ?? const [];
    final columns = <SheetColumn>[];
    for (var position = 0; position < rawColumns.length; position++) {
      final raw = rawColumns[position] as Map;
      final key = raw['key'];
      final expected = CellAddress.lettersFromColumnIndex(position);
      if (key != expected) {
        throw SheetColumnKeyException(position, key, expected);
      }
      columns.add(
        SheetColumn(key: expected, width: (raw['width'] as num?)?.toDouble()),
      );
    }
    final cells = <CellAddress, FormulaCell>{};
    ((content['cells'] as Map?) ?? const {}).forEach((key, raw) {
      final address = CellAddress.parse(key as String);
      cells[address] = cellFromMap(
        key,
        (raw as Map).map((k, v) => MapEntry(k.toString(), v)),
      );
    });
    final rows = [
      for (final raw in (content['rows'] as List? ?? const []))
        SheetRow(
          row: int.parse('${(raw as Map)['key']}'),
          height: (raw['height'] as num?)?.toDouble(),
        ),
    ];
    return Sheet(columns: columns, cells: cells, rows: rows);
  }

  /// [sheet] as its map.
  ///
  /// `columns` covers every cell: a column a cell sits in but [sheet] does
  /// not declare is written bare (`{key}`), with the ones before it, because
  /// a cell in a column the map does not declare is one no grid draws.
  /// Columns past the widest cell are never added. `rows` is left out when
  /// there are no overrides.
  Map<String, Object?> contentFromSheet(Sheet sheet) {
    final sortedAddresses = sheet.cells.keys.toList()..sort();
    var widest = sheet.columns.length - 1;
    for (final address in sheet.cells.keys) {
      if (address.column > widest) widest = address.column;
    }
    return {
      'columns': [
        for (final column in sheet.columns)
          {'key': column.key, if (column.width != null) 'width': column.width},
        for (var c = sheet.columns.length; c <= widest; c++)
          {'key': CellAddress.lettersFromColumnIndex(c)},
      ],
      if (sheet.rows.isNotEmpty)
        'rows': [
          for (final row in [
            ...sheet.rows,
          ]..sort((a, b) => a.row.compareTo(b.row)))
            {'key': '${row.row}', if (row.height != null) 'height': row.height},
        ],
      'cells': {
        for (final address in sortedAddresses)
          address.encode(): cellToMap(sheet.cells[address]!),
      },
    };
  }
}
