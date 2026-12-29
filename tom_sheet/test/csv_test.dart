/// webwork 07_woneb12 — a sheet as comma-separated values (RFC 4180), the
/// open standard the sheet's Forge adapter opens (`tom_forge_sheet_editor`).
library;

import 'package:test/test.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';

CellAddress a(String address) => CellAddress.parse(address);

void main() {
  const codec = SheetCsvCodec();

  test('CSV-1: fields become typed cells from A1; empty fields stay empty '
      '[1229]', () {
    final sheet = codec.decode('Name,Qty,Total\r\nApples,3,=B2*2\r\n,,\r\n');
    expect(sheet.cells[a('A1')]!.value, 'Name');
    expect(sheet.cells[a('B2')]!.value, 3);
    expect(sheet.cells[a('C2')]!.formula, '=B2*2');
    expect(sheet.cells.containsKey(a('A3')), isFalse);
    expect(sheet.cells, hasLength(6));
  });

  test('CSV-2: quoted fields hold separators, quotes and line breaks; a bare '
      'newline also ends a record [1229]', () {
    final sheet = codec.decode('"a, b","say ""hi""","two\nlines"\nx,y,z');
    expect(sheet.cells[a('A1')]!.value, 'a, b');
    expect(sheet.cells[a('B1')]!.value, 'say "hi"');
    expect(sheet.cells[a('C1')]!.value, 'two\nlines');
    expect(sheet.cells[a('C2')]!.value, 'z');
  });

  test('CSV-3: encode writes every row and column up to the last cell, '
      'quoting where needed, and reads back to the same cells [1229]', () {
    final sheet = Sheet(
      columns: const [],
      cells: {
        a('A1'): FormulaCell.value('Item'),
        a('C1'): FormulaCell.value('Note, with comma'),
        a('A2'): FormulaCell.value(2.5),
        a('B3'): FormulaCell.formula('=A2*2'),
        a('C3'): FormulaCell.value('a "quote"'),
      },
    );
    final text = codec.encode(sheet);
    expect(
      text,
      'Item,,"Note, with comma"\r\n2.5,,\r\n,=A2*2,"a ""quote"""\r\n',
    );
    final back = codec.decode(text);
    expect(back.cells.keys.toSet(), sheet.cells.keys.toSet());
    expect(back.cells[a('B3')]!.formula, '=A2*2');
    expect(back.cells[a('A2')]!.value, 2.5);
    expect(back.cells[a('C3')]!.value, 'a "quote"');
  });

  test('CSV-4: an empty sheet is an empty file, and a semicolon separator '
      'reads and writes [1229]', () {
    expect(codec.encode(Sheet(columns: const [])), '');
    expect(
      codec.decode(''),
      isA<Sheet>().having((s) => s.cells, 'cells', isEmpty),
    );
    const semicolon = SheetCsvCodec(separator: ';');
    final sheet = semicolon.decode('1;2\n3;"4;5"\n');
    expect(sheet.cells[a('B2')]!.value, '4;5');
    expect(semicolon.encode(sheet), '1;2\r\n3;"4;5"\r\n');
  });
}
