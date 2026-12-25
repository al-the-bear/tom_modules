import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';

CellAddress a(String text) => CellAddress.parse(text);

/// A text clipboard in memory.
class MemoryClipboard implements TomSheetTextClipboard {
  String? text;

  @override
  Future<String?> getText() async => text;

  @override
  Future<void> setText(String text) async => this.text = text;
}

/// A host over a sheet in memory: the grid, its memory editor, a count of
/// the edits it made.
class Host {
  Host(this.sheet);

  final Sheet sheet;
  final controller = TomSheetGridController();
  final clipboard = MemoryClipboard();
  int edits = 0;
  final opened = <CellAddress>[];
}

/// The cell at [text]'s place showing [value] — row numbers show numbers too.
Finder cellText(String value) => find.descendant(
  of: find.byType(TomSheetCellView),
  matching: find.text(value),
);

Sheet sample() => Sheet(
  columns: const [],
  cells: {
    a('A1'): FormulaCell.value(2),
    a('A2'): FormulaCell.value(3),
    a('B1'): FormulaCell.formula('=A1*10'),
    a('B2'): FormulaCell.formula('=SUM(A1:A2)'),
  },
);

Future<Host> pump(
  WidgetTester tester, {
  Sheet? sheet,
  bool editable = true,
  bool bounded = true,
  Size size = const Size(1000, 700),
  String scope = 'tom_sheet_ui',
}) async {
  final host = Host(sheet ?? sample());
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final editor = TomSheetMemoryEditor(
    host.sheet,
    onChanged: () => host.edits++,
  );
  Widget grid() => runInScopePath(
    scope,
    () => TomSheetGrid(
      sheet: host.sheet,
      editor: editable ? editor : null,
      controller: host.controller,
      clipboard: host.clipboard,
      embeddedText: (embedded) => 'part:$embedded',
      embeddedCellBuilder: (context, address, embedded) =>
          Text('embedded $embedded', key: Key('embedded-${address.encode()}')),
      onOpenEmbedded: host.opened.add,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: bounded
            ? grid()
            : SingleChildScrollView(child: Column(children: [grid()])),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return host;
}

TomSheetGridState gridState(WidgetTester tester) =>
    tester.state<TomSheetGridState>(find.byType(TomSheetGrid));

void main() {
  setUp(TomSheetClipboard.reset);

  testWidgets('cells show their computed values, formulas in italic', (
    tester,
  ) async {
    await pump(tester);
    expect(cellText('20'), findsOneWidget);
    expect(cellText('5'), findsOneWidget);
    final value = tester.widget<Text>(cellText('20'));
    expect(value.style?.fontStyle, FontStyle.italic);
  });

  testWidgets('a typed edit recalculates its readers and is stored', (
    tester,
  ) async {
    final host = await pump(tester);
    expect(gridState(tester).applyRawEdit(a('A1'), '7'), isTrue);
    await tester.pumpAndSettle();
    expect(cellText('70'), findsOneWidget);
    expect(cellText('10'), findsOneWidget);
    expect(host.sheet.cells[a('A1')]!.value, 7);
    expect(host.edits, 1);
  });

  testWidgets('the formula bar shows the raw form and commits on Enter', (
    tester,
  ) async {
    final host = await pump(tester);
    gridState(tester).active.value = a('B1');
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('tom-sheet-formula-bar'));
    expect(
      tester
          .widget<TextField>(
            find.descendant(of: bar, matching: find.byType(TextField)),
          )
          .controller!
          .text,
      '=A1*10',
    );
    await tester.enterText(bar, '=A1+1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(host.sheet.cells[a('B1')]!.formula, '=A1+1');
    expect(cellText('3'), findsWidgets);
  });

  testWidgets('an embedded cell is drawn by the host, its row is four times '
      'the base, it takes no typing, and its text is read-only with Open', (
    tester,
  ) async {
    final sheet = sample()..cells[a('A3')] = FormulaCell.embedded('x');
    final host = await pump(tester, sheet: sheet);
    expect(find.byKey(const Key('embedded-A3')), findsOneWidget);
    expect(
      gridState(tester).heightOf(3),
      TomSheetGrid.baseRowHeight * Sheet.embeddedRowFactor,
    );
    expect(gridState(tester).applyRawEdit(a('A3'), 'text'), isFalse);
    gridState(tester).active.value = a('A3');
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('tom-sheet-formula-bar')),
        matching: find.byType(TextField),
      ),
    );
    expect(field.controller!.text, 'part:x');
    expect(field.readOnly, isTrue);
    await tester.tap(find.byKey(const Key('tom-sheet-formula-open')));
    expect(host.opened, [a('A3')]);
  });

  testWidgets('the commands of a cell, in menu order', (tester) async {
    final host = await pump(tester);
    final ids = [for (final c in host.controller.commandsAt(a('B2'))) c.id];
    expect(ids, [
      'clipboard.copy',
      'clipboard.paste',
      'clipboard.fill-down',
      'clipboard.fill-right',
      'cell.clear',
      tomSheetInsertRowAbove,
      tomSheetInsertRowBelow,
      tomSheetDeleteRow,
      tomSheetInsertColumnLeft,
      tomSheetInsertColumnRight,
      tomSheetDeleteColumn,
      'formula.show-as-dart',
    ]);
    final labels = {
      for (final c in host.controller.commandsAt(a('B2'))) c.id: c.label,
    };
    expect(labels[tomSheetDeleteRow], 'Delete row 2');
    expect(labels[tomSheetDeleteColumn], 'Delete column B');
  });

  testWidgets('a grid with no editor offers what changes nothing', (
    tester,
  ) async {
    final host = await pump(tester, editable: false);
    expect(
      [for (final c in host.controller.commandsAt(a('B2'))) c.id],
      ['clipboard.copy', 'formula.show-as-dart'],
    );
    expect(find.byKey(const Key('tom-sheet-formula-bar')), findsNothing);
    expect(gridState(tester).applyRawEdit(a('A1'), '9'), isFalse);
  });

  testWidgets('copy and paste move sources, a formula shifted', (tester) async {
    final host = await pump(tester);
    final grid = gridState(tester);
    await grid.copy(CellRect(a('B1'), a('B1')));
    expect(host.clipboard.text, '20');
    expect(await grid.paste(a('C2')), isTrue);
    await tester.pumpAndSettle();
    expect(host.sheet.cells[a('C2')]!.formula, '=B2*10');
    expect(cellText('50'), findsOneWidget);
  });

  testWidgets('text from elsewhere pastes as typed entries', (tester) async {
    final host = await pump(tester);
    host.clipboard.text = '1\t=C1+1';
    expect(await gridState(tester).paste(a('C1')), isTrue);
    await tester.pumpAndSettle();
    expect(host.sheet.cells[a('C1')]!.value, 1);
    expect(host.sheet.cells[a('D1')]!.formula, '=C1+1');
  });

  testWidgets('fill down shifts each copy by its distance', (tester) async {
    final host = await pump(tester);
    expect(
      gridState(tester).fill(CellRect(a('B1'), a('B3')), SheetFill.down),
      isTrue,
    );
    expect(host.sheet.cells[a('B3')]!.formula, '=A3*10');
    expect(
      gridState(tester).fill(CellRect(a('B1'), a('B1')), SheetFill.down),
      isFalse,
    );
  });

  testWidgets('clear empties the range', (tester) async {
    final host = await pump(tester);
    expect(gridState(tester).clear(CellRect(a('A1'), a('A2'))), isTrue);
    expect(host.sheet.cells.keys, isNot(contains(a('A1'))));
  });

  testWidgets('a row command inserts a row and keeps formulas on their cells', (
    tester,
  ) async {
    final host = await pump(tester);
    final insert = host.controller
        .commandsAt(a('A1'))
        .firstWhere((c) => c.id == tomSheetInsertRowAbove);
    await insert.run();
    await tester.pumpAndSettle();
    expect(host.sheet.cells[a('B3')]!.formula, '=SUM(A2:A3)');
    expect(cellText('5'), findsOneWidget);
  });

  testWidgets('dragging a row divider stores the row height', (tester) async {
    final host = await pump(tester);
    final divider = find.byKey(const Key('tom-sheet-row-divider-2'));
    final gesture = await tester.startGesture(tester.getCenter(divider));
    await tester.pump();
    // The first move carries the pointer past the recognizer's slop and
    // starts the drag, the second is a drag update.
    await gesture.moveBy(const Offset(0, 25));
    await tester.pumpAndSettle();
    await gesture.moveBy(const Offset(0, 30));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(host.sheet.rows.single.row, 2);
    expect(
      host.sheet.rows.single.height,
      closeTo(TomSheetGrid.baseRowHeight + 30, 1),
    );
  });

  testWidgets('the context menu opens on a right-click and runs a command', (
    tester,
  ) async {
    final host = await pump(tester);
    await tester.tapAt(
      tester.getCenter(cellText('20')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Show as Dart'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-sheet-command-cell.clear')));
    await tester.pumpAndSettle();
    expect(host.sheet.cells.keys, isNot(contains(a('B1'))));
  });

  testWidgets('a host that draws the menu is asked first', (tester) async {
    final host = Host(sample());
    List<TomSheetCommand>? offered;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: runInScopePath(
            'tom_sheet_ui',
            () => TomSheetGrid(
              sheet: host.sheet,
              onContextMenu: (cell, position, commands) async {
                offered = commands;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(cellText('20')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(offered, isNotNull);
    expect(find.text('Show as Dart'), findsNothing);
  });

  testWidgets('Show as Dart shows the lowered expression and copies it', (
    tester,
  ) async {
    final host = await pump(tester);
    unawaited(
      host.controller
          .commandsAt(a('B2'))
          .firstWhere((c) => c.id == 'formula.show-as-dart')
          .run(),
    );
    await tester.pumpAndSettle();
    expect(find.text('B2 as Dart'), findsOneWidget);
    final expression = tester.widget<SelectableText>(
      find.byKey(const Key('tom-sheet-dart-expression')),
    );
    expect(expression.data, contains('formula.'));
    await tester.tap(find.byKey(const Key('tom-sheet-dart-copy')));
    expect(host.clipboard.text, expression.data);
  });

  testWidgets('where nothing bounds it the grid takes its rows\' height', (
    tester,
  ) async {
    await pump(tester, bounded: false, editable: false);
    final box = tester.getSize(find.byType(TomSheetGrid));
    expect(box.height, TomSheetGrid.embeddedHeight(2, sheet: sample()));
  });

  testWidgets('the grid follows the theme\'s brightness', (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      final style = tomSheetGridStyle(theme);
      expect(style.gridBackgroundColor, theme.colorScheme.surface);
      expect(style.cellTextStyle.color, theme.colorScheme.onSurface);
    }
  });

  group('grades', () {
    testWidgets('read: the grid shows the sheet and changes nothing', (
      tester,
    ) async {
      await withAuthGrades({'tom_sheet_ui.*': TomAuthState.read}, () async {
        final host = await pump(tester);
        expect(cellText('20'), findsOneWidget);
        expect(gridState(tester).editable, isFalse);
        expect(gridState(tester).applyRawEdit(a('A1'), '9'), isFalse);
        expect(find.byKey(const Key('tom-sheet-formula-bar')), findsNothing);
        expect(
          [for (final c in host.controller.commandsAt(a('B2'))) c.id],
          ['clipboard.copy', 'formula.show-as-dart'],
        );
        expect(host.edits, 0);
      });
    });

    testWidgets('none on a command leaves it out; disabled keeps it inactive', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_sheet_ui.commands.deleteRowMenuItem': TomAuthState.none},
        () async {
          final host = await pump(tester);
          expect(
            host.controller.commandsAt(a('B2')).map((c) => c.id),
            isNot(contains(tomSheetDeleteRow)),
          );
        },
      );
      await withAuthGrades(
        {'tom_sheet_ui.commands.deleteRowMenuItem': TomAuthState.disabled},
        () async {
          final host = await pump(tester);
          final delete = host.controller
              .commandsAt(a('B2'))
              .firstWhere((c) => c.id == tomSheetDeleteRow);
          expect(delete.enabled, isFalse);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, it names no package in its ids', (
    tester,
  ) async {
    PackageTexts.load('tom_sheet_ui').install('app.sheets');
    final host = await pump(tester, scope: 'app.sheets');
    expect(
      host.controller.commandsAt(a('B2')).map((c) => c.label),
      contains('Delete row 2'),
    );
    expect(cellText('20'), findsOneWidget);
  });
}
