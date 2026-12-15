/// The board over a plain in-memory item store: anchors and pins, the
/// projection's rules, sorting, and drop planning.
library;

import 'package:test/test.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// Records have a `kind` (`list` or `note`); items the todo facets.
final grammar = MatchGrammar([
  const MatchValueFacet('kind'),
  MatchValueFacet(
    'status',
    item: true,
    check: (v) => TomTodoStatus.fromWire(v).wire,
  ),
  MatchValueFacet(
    'priority',
    item: true,
    check: (v) => TomTodoPriority.fromWire(v).wire,
  ),
  const MatchDateFacet('due', item: true),
  const MatchValueFacet('tag', property: 'tags', item: true),
], label: 'board match');

TomItem todo(
  String id,
  String title, {
  TomTodoStatus status = TomTodoStatus.notStarted,
  TomTodoPriority? priority,
  DateTime? due,
  List<String> tags = const [],
}) => TomItem(
  id: id,
  headline: title,
  status: status,
  priority: priority,
  due: due,
  tags: tags,
);

BoardRecord record(String id, String kind, List<TomItem> items) => BoardRecord(
  id: id,
  title: 'Record $id',
  lookup: (key) => key == 'kind' ? kind : null,
  labels: {kind},
  items: [for (final item in items) BoardItem(item, origin: 'body')],
);

final today = DateTime.utc(2026, 12, 16);

InMemoryBoardSource store() => InMemoryBoardSource([
  record('groceries', 'list', [
    todo('milk', 'Milk', priority: TomTodoPriority.high),
    todo(
      'bread',
      'Bread',
      status: TomTodoStatus.completed,
      priority: TomTodoPriority.low,
    ),
    todo('eggs', 'eggs', due: DateTime.utc(2026, 12, 15), tags: ['fridge']),
  ]),
  record('ideas', 'note', const []),
  record('chores', 'list', [
    todo('dishes', 'Dishes', status: TomTodoStatus.inProgress),
  ]),
]);

List<String> titles(BoardColumnProjection column) => [
  for (final card in column.cards) card.title,
];

BoardColumn byCondition(
  String name,
  Map<String, Object?> match, {
  MatchSortKey? sort,
}) =>
    BoardColumn.condition(name: name, match: grammar.parse(match), sort: sort);

void main() {
  group('anchors and pins', () {
    test('an anchor reads and writes #record[!item]', () {
      expect(BoardAnchor.parse('#a').encode(), '#a');
      expect(
        BoardAnchor.parse('#a!b'),
        const BoardAnchor(recordId: 'a', itemId: 'b'),
      );
      for (final bad in ['a', '#', '#a!', '#!b']) {
        expect(
          () => BoardAnchor.parse(bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('pinning moves an anchor out of the manual column it was in', () {
      const milk = BoardAnchor(recordId: 'groceries', itemId: 'milk');
      final board = Board(
        columns: [
          BoardColumn.manual(name: 'Today', order: [milk]),
          BoardColumn.manual(name: 'Later'),
          byCondition('Open', {'status': 'not-started'}),
        ],
      );
      board.pin(milk, column: 1);
      expect(board.columns[0].order, isEmpty);
      expect(board.manualColumnOf(milk), 1);
      expect(() => board.pin(milk, column: 2), throwsArgumentError);
    });

    test('an anchor pinned twice is refused', () {
      const a = BoardAnchor(recordId: 'a');
      expect(
        () => Board(
          columns: [
            BoardColumn.manual(name: 'X', order: [a]),
            BoardColumn.manual(name: 'Y', order: [a]),
          ],
        ).checkAnchorsUnique(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('both "X" and "Y"'),
          ),
        ),
      );
    });
  });

  group('projection', () {
    test('a record facet selects records; an item facet selects items', () {
      final p = BoardProjection.build(
        board: Board(
          columns: [
            byCondition('Lists', {'kind': 'list'}),
            byCondition('Open', {
              'status': ['not-started', 'in-progress'],
            }),
          ],
        ),
        source: store(),
        today: today,
      );
      expect(titles(p.columns[0]), ['Record groceries', 'Record chores']);
      expect(p.columns[0].cards.first.kind, BoardCardKind.record);
      expect(titles(p.columns[1]), ['Milk', 'eggs', 'Dishes']);
      final milk = p.columns[1].cards.first;
      expect(milk.kind, BoardCardKind.item);
      expect(milk.originTitle, 'Record groceries');
      expect(milk.origin, 'body');
      expect(milk.labels, {'list'});
    });

    test('a record facet and an item facet together filter items of the '
        'records that match', () {
      final p = BoardProjection.build(
        board: Board(
          columns: [
            byCondition('Open list items', {
              'kind': 'note',
              'status': 'not-started',
            }),
          ],
        ),
        source: store(),
        today: today,
      );
      expect(p.columns.single.cards, isEmpty);
    });

    test(
      'a pinned card leaves every condition column, even an earlier one',
      () {
        final p = BoardProjection.build(
          board: Board(
            columns: [
              byCondition('Open', {'status': 'not-started'}),
              BoardColumn.manual(
                name: 'Today',
                order: [
                  const BoardAnchor(recordId: 'groceries', itemId: 'milk'),
                  const BoardAnchor(recordId: 'ideas'),
                  const BoardAnchor(recordId: 'gone', itemId: 'x'),
                  const BoardAnchor(recordId: 'groceries', itemId: 'gone'),
                ],
              ),
            ],
          ),
          source: store(),
          today: today,
        );
        expect(titles(p.columns[0]), ['eggs']);
        expect(
          [for (final card in p.columns[1].cards) card.kind],
          [
            BoardCardKind.item,
            BoardCardKind.record,
            BoardCardKind.placeholder,
            BoardCardKind.placeholder,
          ],
        );
        expect(p.columns[1].cards[2].rawReference, '#gone!x');
      },
    );

    test('a condition that names nothing shows nothing', () {
      final p = BoardProjection.build(
        board: Board(columns: [byCondition('New', {})]),
        source: store(),
        today: today,
      );
      expect(p.columns.single.cards, isEmpty);
    });

    test('relative dates resolve against the day given', () {
      final overdue = Board(
        columns: [
          byCondition('Late', {'due': 'overdue'}),
        ],
      );
      expect(
        titles(
          BoardProjection.build(
            board: overdue,
            source: store(),
            today: today,
          ).columns.single,
        ),
        ['eggs'],
      );
      expect(
        BoardProjection.build(
          board: overdue,
          source: store(),
          today: DateTime.utc(2026, 12, 15),
        ).columns.single.cards,
        isEmpty,
      );
    });

    test('a column sorts by its key, falling back to the board\'s, then to '
        'source order; unset last', () {
      const title = MatchSortKey('headline', caseInsensitive: true);
      const priority = MatchSortKey('priority', descending: true);
      final p = BoardProjection.build(
        board: Board(
          sort: title,
          columns: [
            byCondition('All', {
              'kind': 'list',
              'status': ['not-started', 'in-progress', 'completed'],
            }),
            byCondition('By priority', {
              'status': ['not-started', 'in-progress', 'completed'],
            }, sort: priority),
          ],
        ),
        source: store(),
        today: today,
      );
      expect(titles(p.columns[0]), ['Bread', 'Dishes', 'eggs', 'Milk']);
      // eggs and Dishes have no priority: last, then by record id
      // (chores before groceries).
      expect(titles(p.columns[1]), ['Milk', 'Bread', 'Dishes', 'eggs']);
    });

    test('a host answers its own sort keys', () {
      const newest = MatchSortKey('created', descending: true);
      final created = {'groceries': 1, 'chores': 2};
      final p = BoardProjection.build(
        board: Board(
          columns: [
            byCondition('Lists', {'kind': 'list'}, sort: newest),
          ],
        ),
        source: store(),
        sortValue: (card, key) =>
            key == newest ? created[card.recordId] : boardSortValue(card, key),
      );
      expect(titles(p.columns.single), ['Record chores', 'Record groceries']);
    });

    test('a pin resolves to the first item of an id', () {
      final source = InMemoryBoardSource([
        BoardRecord(
          id: 'r',
          title: 'R',
          items: [
            BoardItem(todo('x', 'In the body'), origin: 'body'),
            BoardItem(todo('x', 'Elsewhere'), origin: 'side'),
          ],
        ),
      ]);
      final card = BoardProjection.build(
        board: Board(
          columns: [
            BoardColumn.manual(
              name: 'M',
              order: [const BoardAnchor(recordId: 'r', itemId: 'x')],
            ),
          ],
        ),
        source: source,
      ).columns.single.cards.single;
      expect(card.title, 'In the body');
      expect(card.origin, 'body');
    });
  });

  group('drop planning', () {
    final groceries = store().record('groceries')!;
    final eggs = groceries.item('eggs')!.item;

    test('a single-valued status or priority is derived and checked', () {
      final plan = BoardDrop.plan(
        column: byCondition('Doing', {
          'status': 'in-progress',
          'priority': 'high',
        }),
        item: eggs,
        record: groceries,
        today: today,
      );
      expect(plan.accepted, isTrue);
      expect(plan.status, TomTodoStatus.inProgress);
      expect(plan.priority, TomTodoPriority.high);
      expect(plan.changes(eggs), isTrue);
      final copy = eggs.copy();
      plan.applyTo(copy, on: today);
      expect(copy.status, TomTodoStatus.inProgress);
      expect(
        eggs.status,
        TomTodoStatus.notStarted,
        reason: 'planning edits nothing',
      );
    });

    test('a drop that would still not match is refused with a reason', () {
      final plan = BoardDrop.plan(
        column: byCondition('Doing', {
          'status': 'in-progress',
          'tag': 'freezer',
        }),
        item: eggs,
        record: groceries,
        today: today,
      );
      expect(plan.accepted, isFalse);
      expect(plan.refusal, BoardDropRefusal.stillNoMatch);
      expect(plan.reason, contains('"Doing"'));
      expect(() => plan.applyTo(eggs.copy(), on: today), throwsStateError);
    });

    test('a manual column and an empty condition refuse', () {
      expect(
        BoardDrop.plan(
          column: BoardColumn.manual(name: 'M'),
          item: eggs,
          record: groceries,
        ).refusal,
        BoardDropRefusal.manualColumn,
      );
      final empty = BoardDrop.plan(
        column: byCondition('New', {}),
        item: eggs,
        record: groceries,
      );
      expect(empty.refusal, BoardDropRefusal.noCondition);
      expect(empty.reason, contains('no condition yet'));
    });

    test('a column naming several statuses derives none', () {
      final plan = BoardDrop.plan(
        column: byCondition('Any', {
          'status': ['not-started', 'in-progress'],
        }),
        item: eggs,
        record: groceries,
        today: today,
      );
      expect(plan.accepted, isTrue);
      expect(plan.status, isNull);
      expect(plan.changes(eggs), isFalse);
    });
  });

  test('an item\'s properties are read by the schema\'s names', () {
    final item = todo(
      'm',
      'Milk',
      priority: TomTodoPriority.high,
      tags: ['fridge'],
    );
    expect(boardItemProperty(item, 'status'), 'not-started');
    expect(boardItemProperty(item, 'priority'), 'high');
    expect(boardItemProperty(item, 'tags'), ['fridge']);
    expect(boardItemProperty(item, 'title'), 'Milk');
    expect(boardItemProperty(item, 'nope'), isNull);
  });
}
