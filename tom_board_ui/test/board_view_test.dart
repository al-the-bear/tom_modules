/// The board widget over a plain in-memory item store: what it shows, what a
/// drag, a menu and a dialog ask of the host, and how its grades present it.
library;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_board_ui/tom_board_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

final grammar = MatchGrammar([
  const MatchValueFacet('kind'),
  MatchValueFacet(
    'status',
    item: true,
    check: (v) => TomTodoStatus.fromWire(v).wire,
  ),
  const MatchDateFacet('due', item: true),
  const MatchValueFacet('tag', property: 'tags', item: true),
], label: 'board match');

final today = DateTime.utc(2026, 12, 16);

/// A host: the board and the items in memory, projected on every build.
class Host extends StatefulWidget {
  const Host({
    super.key,
    required this.board,
    required this.source,
    this.readOnly = false,
    this.scope = 'tom_board_ui',
  });

  final Board board;
  final InMemoryBoardSource source;
  final bool readOnly;
  final String scope;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  final edits = <String>[];
  final drops = <(String, int, BoardDropPlan)>[];
  final refusals = <String>[];
  final opened = <String>[];

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: runInScopePath(
        widget.scope,
        () => TomBoardView(
          projection: BoardProjection.build(
            board: widget.board,
            source: widget.source,
            today: today,
          ),
          grammar: grammar,
          today: today,
          readOnly: widget.readOnly,
          facets: [
            const TomBoardFacetRow(
              facet: 'status',
              label: 'Status',
              choices: ['not-started', 'in-progress', 'completed'],
            ),
            const TomBoardFacetRow(facet: 'due', label: 'Due'),
            TomBoardFacetRow(
              facet: 'tag',
              label: 'Tag',
              freeText: true,
              display: (v) => '#$v',
            ),
          ],
          sortKeys: const [MatchSortKey('headline', caseInsensitive: true)],
          onEditBoard: (label, edit) => setState(() {
            edits.add(label);
            edit(widget.board);
          }),
          onApplyDrop: (card, column, plan) async =>
              setState(() => drops.add((card.title, column, plan))),
          onOpenCard: (card) => opened.add(card.title),
          pinCandidates: () => widget.source.records.toList(),
          describeRecord: (record) => record.labels.join(', '),
          onRefuse: refusals.add,
        ),
      ),
    ),
  );
}

BoardRecord record(String id, String kind, List<TomItem> items) => BoardRecord(
  id: id,
  title: 'Record $id',
  lookup: (key) => key == 'kind' ? kind : null,
  labels: {kind},
  items: [for (final item in items) BoardItem(item)],
);

InMemoryBoardSource store() => InMemoryBoardSource([
  record('groceries', 'list', [
    TomItem(id: 'milk', headline: 'Milk'),
    TomItem(id: 'eggs', headline: 'Eggs', tags: ['fridge']),
  ]),
  record('chores', 'list', [
    TomItem(id: 'dishes', headline: 'Dishes', status: TomTodoStatus.inProgress),
  ]),
]);

Board board() => Board(
  columns: [
    BoardColumn.condition(
      name: 'Open',
      match: grammar.parse({'status': 'not-started'}),
    ),
    BoardColumn.condition(
      name: 'Doing',
      match: grammar.parse({'status': 'in-progress'}),
    ),
    BoardColumn.manual(
      name: 'Today',
      order: [const BoardAnchor(recordId: 'gone', itemId: 'x')],
    ),
  ],
);

Future<HostState> pump(
  WidgetTester tester, {
  Board? on,
  bool readOnly = false,
  String scope = 'tom_board_ui',
}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Host(
      board: on ?? board(),
      source: store(),
      readOnly: readOnly,
      scope: scope,
    ),
  );
  return tester.state<HostState>(find.byType(Host));
}

Future<void> drag(WidgetTester tester, String card, Finder onto) =>
    dragTo(tester, card, tester.getCenter(onto));

Future<void> dragTo(WidgetTester tester, String card, Offset to) async {
  final from = tester.getCenter(find.text(card));
  final gesture = await tester.startGesture(from);
  await tester.pump(const Duration(milliseconds: 50));
  await gesture.moveTo(to);
  await tester.pump(const Duration(milliseconds: 50));
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the columns, their cards and the board\'s texts', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Add column'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Eggs'), findsOneWidget);
    expect(find.text('Dishes'), findsOneWidget);
    expect(find.text('Unresolved card'), findsOneWidget);
    expect(find.text('#gone!x'), findsOneWidget);
  });

  testWidgets('a drop onto a condition column is planned and handed to the '
      'host', (tester) async {
    final host = await pump(tester);
    await drag(tester, 'Milk', find.text('Dishes'));
    expect(host.drops, hasLength(1));
    final (title, column, plan) = host.drops.single;
    expect(title, 'Milk');
    expect(column, 1);
    expect(plan.status, TomTodoStatus.inProgress);
    expect(host.refusals, isEmpty);
  });

  testWidgets('a drop that would still not match is refused in words', (
    tester,
  ) async {
    final b = board()
      ..columns[1] = BoardColumn.condition(
        name: 'Doing',
        match: grammar.parse({'status': 'in-progress', 'tag': 'freezer'}),
      );
    final host = await pump(tester, on: b);
    // Into the column's body: its header is the target that reorders columns.
    await dragTo(
      tester,
      'Milk',
      tester.getCenter(find.text('Doing')) + const Offset(0, 120),
    );
    expect(host.drops, isEmpty);
    expect(host.refusals.single, contains('cannot be moved into “Doing”'));
  });

  testWidgets('a drop back into its own condition column says why nothing '
      'moves', (tester) async {
    final host = await pump(tester);
    await drag(tester, 'Milk', find.text('Eggs'));
    expect(host.drops, isEmpty);
    expect(host.refusals.single, contains('as they appear in the source'));
  });

  testWidgets('a drop onto a manual column pins the card as one board edit', (
    tester,
  ) async {
    final host = await pump(tester);
    await drag(tester, 'Milk', find.text('Unresolved card'));
    expect(host.edits, ['Pin card']);
    expect(
      host.widget.board.columns[2].order.first,
      const BoardAnchor(recordId: 'groceries', itemId: 'milk'),
    );
    expect(find.text('Milk'), findsOneWidget, reason: 'it left "Open"');
  });

  testWidgets('a column is added and renamed through its dialogs', (
    tester,
  ) async {
    final host = await pump(tester);
    await tester.tap(find.text('Add column'));
    await tester.pumpAndSettle();
    expect(find.text('New column'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('tom-board-column-name')),
      'Later',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(host.edits, ['Add column']);
    expect(find.text('Later'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tom-board-column-options')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename…'));
    await tester.pumpAndSettle();
    expect(find.text('Rename column'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('tom-board-column-name')),
      'Backlog',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(host.edits.last, 'Rename column');
    expect(host.widget.board.columns.first.name, 'Backlog');
  });

  testWidgets('the condition editor writes the grammar from its chips', (
    tester,
  ) async {
    final host = await pump(tester);
    await tester.tap(find.byKey(const Key('tom-board-column-options')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-board-edit-condition')));
    await tester.pumpAndSettle();
    expect(find.text('Condition of “Open”'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('tom-board-condition-status-in-progress')),
    );
    await tester.enterText(
      find.byKey(const Key('tom-board-condition-tag-field')),
      'fridge',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('tom-board-condition-editor')),
        matching: find.text('#fridge'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tom-board-condition-due-overdue')));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(host.edits, ['Edit column condition']);
    expect(host.widget.board.columns.first.match!.toMap(), {
      'status': ['not-started', 'in-progress'],
      'due': 'overdue',
      'tag': 'fridge',
    });
  });

  testWidgets('clearing every choice warns that the column will be empty', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('tom-board-column-options')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-board-edit-condition')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tom-board-condition-empty')), findsNothing);
    await tester.tap(
      find.byKey(const Key('tom-board-condition-status-not-started')),
    );
    await tester.pump();
    expect(
      find.text('With no choice made the column shows no cards.'),
      findsOneWidget,
    );
  });

  testWidgets('a record is pinned from the picker', (tester) async {
    final host = await pump(tester);
    await tester.tap(find.byKey(const Key('tom-board-column-options')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-board-pin')));
    await tester.pumpAndSettle();
    expect(find.text('Pin into “Today”'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-board-pin-chores')));
    await tester.pumpAndSettle();
    expect(host.edits, ['Pin record']);
    expect(
      host.widget.board.columns.last.order.last,
      const BoardAnchor(recordId: 'chores'),
    );
    // Once as the pinned record's card, once as Dishes' origin line.
    expect(find.text('Record chores'), findsNWidgets(2));
  });

  testWidgets('a card moves through its menu as a drag would', (tester) async {
    final host = await pump(tester);
    await tester.tapAt(
      tester.getCenter(find.text('Milk')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to…'));
    await tester.pumpAndSettle();
    expect(find.text('Move “Milk” to'), findsOneWidget);
    expect(find.text('Open (here)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-board-move-to-1')));
    await tester.pumpAndSettle();
    expect(host.drops.single.$2, 1);
  });

  testWidgets('a read-only board shows its columns and moves nothing', (
    tester,
  ) async {
    await pump(tester, readOnly: true);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Add column'), findsNothing);
    expect(find.byKey(const Key('tom-board-column-options')), findsNothing);
    expect(find.byType(Draggable<BoardCardDrag>), findsNothing);
  });

  group('grades', () {
    testWidgets('read: the columns are shown, no card moves and the column '
        'menus are inactive', (tester) async {
      await withAuthGrades({'tom_board_ui.*': TomAuthState.read}, () async {
        final host = await pump(tester);
        expect(find.text('Milk'), findsOneWidget);
        expect(find.byType(Draggable<BoardCardDrag>), findsNothing);
        await tester.tap(find.text('Add column'));
        await tester.pumpAndSettle();
        expect(find.text('New column'), findsNothing);
        expect(host.edits, isEmpty);
      });
    });

    testWidgets('moving not granted: no drag and no "Move to…"', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_board_ui.card.moveMenuItem': TomAuthState.none},
        () async {
          await pump(tester);
          expect(find.byType(Draggable<BoardCardDrag>), findsNothing);
          await tester.tapAt(
            tester.getCenter(find.text('Milk')),
            buttons: kSecondaryButton,
          );
          await tester.pumpAndSettle();
          expect(find.text('Move to…'), findsNothing);
        },
      );
    });

    testWidgets('none: "Add column" is not built; disabled: it is inactive', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_board_ui.board.addColumnButton': TomAuthState.none},
        () async {
          await pump(tester);
          expect(find.text('Add column'), findsNothing);
        },
      );
      await withAuthGrades(
        {'tom_board_ui.board.addColumnButton': TomAuthState.disabled},
        () async {
          final host = await pump(tester);
          expect(find.text('Add column'), findsOneWidget);
          await tester.tap(find.text('Add column'));
          await tester.pumpAndSettle();
          expect(find.text('New column'), findsNothing);
          expect(host.edits, isEmpty);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, it names no package in its ids', (
    tester,
  ) async {
    PackageTexts.load('tom_board_ui').install('app.boards');
    await pump(tester, scope: 'app.boards');
    expect(find.text('Add column'), findsOneWidget);
    expect(find.text('Unresolved card'), findsOneWidget);
  });
}
