import 'package:test/test.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

CellAddress a(String text) => CellAddress.parse(text);

void main() {
  group('codec', () {
    const codec = SheetCodec();

    test('a sheet round-trips, written deterministically', () {
      final content = {
        'columns': [
          {'key': 'A', 'width': 120.0},
          {'key': 'B'},
        ],
        'rows': [
          {'key': '2', 'height': 40.0},
        ],
        'cells': {
          'B1': {'formula': '=A1*2'},
          'A1': {'value': 21},
          'A2': {r'$ref': 'part-1'},
        },
      };
      final sheet = codec.sheetFromContent(content);
      expect(sheet.cells[a('A2')]!.embedded, 'part-1');
      final written = codec.contentFromSheet(sheet);
      expect((written['cells'] as Map).keys, ['A1', 'A2', 'B1']);
      expect(written['rows'], [
        {'key': '2', 'height': 40.0},
      ]);
      expect(codec.contentFromSheet(codec.sheetFromContent(written)), written);
    });

    test('a column whose key is not its position\'s letters is refused', () {
      expect(
        () => codec.sheetFromContent({
          'columns': [
            {'key': 'B'},
          ],
        }),
        throwsA(
          isA<SheetColumnKeyException>()
              .having((e) => e.expected, 'expected', 'A')
              .having((e) => e.position, 'position', 0),
        ),
      );
    });

    test('a cell holds exactly one of value, formula and \$ref', () {
      expect(
        () => codec.cellFromMap('A1', {'value': 1, 'formula': '=1'}),
        throwsFormatException,
      );
    });

    test('a column a cell sits in is declared on write, none past it', () {
      final sheet = Sheet(columns: const [])
        ..cells[a('C1')] = FormulaCell.value(1);
      expect(codec.contentFromSheet(sheet)['columns'], [
        {'key': 'A'},
        {'key': 'B'},
        {'key': 'C'},
      ]);
    });

    test('an embedded object goes through the host\'s codec', () {
      final host = SheetCodec(
        embedded: SheetEmbeddedCodec(
          decode: (stored) => Uri.parse(stored),
          encode: (object) => (object as Uri).toString(),
        ),
      );
      final sheet = host.sheetFromContent({
        'cells': {
          'A1': {r'$ref': 'https://example.org/x'},
        },
      });
      expect(sheet.cells[a('A1')]!.embedded, isA<Uri>());
      expect((host.contentFromSheet(sheet)['cells'] as Map)['A1'], {
        r'$ref': 'https://example.org/x',
      });
    });
  });

  group('model', () {
    test('a row with an embedded cell is four times the base, an override '
        'wins', () {
      final sheet = Sheet(columns: const [])
        ..cells[a('A2')] = FormulaCell.embedded('x');
      expect(sheet.heightOf(1, base: 20), 20);
      expect(sheet.heightOf(2, base: 20), 80);
      sheet.setRowHeight(2, 30);
      expect(sheet.heightOf(2, base: 20), 30);
      sheet.setRowHeight(2, null);
      expect(sheet.heightOf(2, base: 20), 80);
    });

    test('a column width past the declared ones declares those before it', () {
      final sheet = Sheet(columns: const [])..setColumnWidth(2, 90);
      expect([for (final c in sheet.columns) c.key], ['A', 'B', 'C']);
      expect(sheet.columns[2].width, 90);
    });
  });

  group('shift', () {
    Sheet sheet() => Sheet(
      columns: const [
        SheetColumn(key: 'A', width: 50),
        SheetColumn(key: 'B', width: 60),
      ],
      cells: {
        a('A1'): FormulaCell.value(1),
        a('A2'): FormulaCell.value(2),
        a('B1'): FormulaCell.formula(r'=SUM(A1:A2)+$A$2'),
        a('B2'): FormulaCell.formula("='other'!A1+'self'!A1"),
      },
      rows: const [SheetRow(row: 2, height: 30)],
    );

    test('an insert above keeps every formula on its cells, \$ ones too, '
        'and moves the row heights', () {
      final shifted = SheetShift.insertRows(0).applyTo(sheet());
      expect(shifted.cells[a('B2')]!.formula, r'=SUM(A2:A3)+$A$3');
      expect(shifted.rows.single.row, 3);
    });

    test('a reference into another sheet stays; one the host names as this '
        'sheet moves', () {
      final shifted = SheetShift.insertRows(
        0,
      ).applyTo(sheet(), isSelf: (s) => s == 'self');
      expect(shifted.cells[a('B3')]!.formula, "='other'!A1+'self'!A2");
    });

    test('a delete turns a reference to a deleted cell into #REF! and '
        'narrows a range', () {
      final shifted = SheetShift.deleteRows(1).applyTo(sheet());
      expect(shifted.cells[a('B1')]!.formula, r'=SUM(A1:A1)+#REF!');
    });

    test('a column insert re-letters the columns and moves their widths', () {
      final shifted = SheetShift.insertColumns(0).applyTo(sheet());
      expect(
        [for (final c in shifted.columns) (c.key, c.width)],
        [('A', null), ('B', 50), ('C', 60)],
      );
    });

    test('an anchor moves with its cell, and one that is no address stays', () {
      expect(SheetShift.insertRows(0).moveAnchor('A1'), 'A2');
      expect(SheetShift.deleteRows(0).moveAnchor('A1'), isNull);
      expect(SheetShift.insertRows(0).moveAnchor('block-7'), 'block-7');
    });

    test('a shift round-trips through its map', () {
      final shift = SheetShift.deleteColumns(3, count: 2);
      expect(SheetShift.fromMap(shift.toMap()), shift);
    });
  });

  group('cells', () {
    test('a copied formula shifts its relative parts and keeps \$ ones', () {
      expect(
        sheetShiftFormula(r'=A1+$B$1+C$1', columns: 1, rows: 2),
        r'=B3+$B$1+D$1',
      );
      expect(sheetShiftFormula('=A1', columns: -1, rows: 0), '=#REF!');
      expect(sheetShiftFormula('=A1 + 1', columns: 0, rows: 0), '=A1 + 1');
    });

    test('a clip from text reads tabs, a Markdown table, numbers and '
        'formulas', () {
      final tabs = SheetClip.fromText('1\t=A1\nx', at: a('B2'));
      expect(tabs.cells[a('B2')]!.value, 1);
      expect(tabs.cells[a('C2')]!.formula, '=A1');
      expect(tabs.cells[a('B3')]!.value, 'x');
      final table = SheetClip.fromText(
        '| a | b |\n| --- | --- |\n| 1 | 2 |',
        at: a('A1'),
      );
      expect(
        (table.source.topLeft, table.source.bottomRight),
        (a('A1'), a('B2')),
      );
    });

    test('a paste writes the whole rectangle, shifted, empties included', () {
      final sheet = Sheet(columns: const [])
        ..cells[a('A1')] = FormulaCell.formula('=A2');
      final clip = SheetClip.copy(
        sheet,
        CellRect(a('A1'), a('A2')),
        textOf: (_) => 'v',
      );
      expect(clip.text, 'v\n');
      final writes = clip.pasteWrites(a('C3'));
      expect(writes[a('C3')]!.formula, '=C4');
      expect(writes.containsKey(a('C4')), isTrue);
      expect(writes[a('C4')], isNull);
      final pasted = clip.pastedAt(a('C3'));
      expect((pasted.topLeft, pasted.bottomRight), (a('C3'), a('C4')));
    });

    test('fill down and fill right move each copy by its distance', () {
      final sheet = Sheet(columns: const [])
        ..cells[a('A1')] = FormulaCell.formula('=B1');
      final down = sheetFillWrites(
        sheet,
        CellRect(a('A1'), a('A3')),
        SheetFill.down,
      );
      expect(down[a('A3')]!.formula, '=B3');
      final right = sheetFillWrites(
        sheet,
        CellRect(a('A1'), a('B1')),
        SheetFill.right,
      );
      expect(right[a('B1')]!.formula, '=C1');
      expect(
        sheetFillWrites(sheet, CellRect(a('A1'), a('A1')), SheetFill.down),
        isEmpty,
      );
    });

    test('clear empties the range, and a write applies it', () {
      final sheet = Sheet(columns: const [])
        ..cells[a('A1')] = FormulaCell.value(1)
        ..cells[a('B1')] = FormulaCell.value(2);
      sheet.write(sheetClearWrites(CellRect(a('A1'), a('A1'))));
      expect(sheet.cells.keys, [a('B1')]);
    });
  });
}
