/// The kanban body codec, the `match:` grammar and the sort keys (webwork
/// 07_woneb25: moved here from Webwork's core so every application reads a
/// board alike).
///
/// - BC-1: a body reads into a board and writes back in the D8 §5.1 key order,
///   the same mapping;
/// - BC-2: the refusals: an unknown key, a column with both or neither of
///   `match` and `manual`, `sort` on a manual column, a pin twice;
/// - BC-3: the grammar's facets: `tag` lowers onto an item's tags, `due:
///   overdue` holds only on open items, a column of item facets is an item
///   column;
/// - BC-4: a pin is written `#<id>`; format 1's `#<holder>!<item>` names the
///   item.
library;

import 'package:test/test.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

void main() {
  const codec = BoardCodec();

  test('BC-1: a body round-trips in the D8 §5.1 order [1229]', () {
    final body = <String, Object?>{
      'sort': 'priority',
      'columns': [
        {
          'name': 'Open',
          'match': {
            'status': 'not-started',
            'tag': 'x',
          },
          'sort': 'due',
        },
        {
          'name': 'Next',
          'manual': true,
          'milestone': {'target': '2027-01-15'},
          'order': ['#a1', '#b2'],
        },
      ],
    };
    final board = codec.boardFromContent(body);
    expect(board.sort, BoardSortKeys.priority);
    expect(board.columns.map((c) => c.manual), [false, true]);
    expect(board.columns.last.order, [
      BoardAnchor.parse('#a1'),
      BoardAnchor.parse('#b2'),
    ]);
    expect(codec.contentFromBoard(board), body);
    expect(
      (codec.contentFromBoard(board)['columns']! as List).first.keys.toList(),
      ['name', 'match', 'sort'],
    );
  });

  test('BC-2: the refusals [1229]', () {
    void refused(Map<String, Object?> body) =>
        expect(() => codec.boardFromContent(body), throwsFormatException);
    refused({'colums': []});
    refused({
      'columns': [
        {'name': 'X', 'manual': true, 'match': {}},
      ],
    });
    refused({
      'columns': [
        {'name': 'X'},
      ],
    });
    refused({
      'columns': [
        {'name': 'X', 'manual': true, 'sort': 'due'},
      ],
    });
    refused({
      'columns': [
        {
          'name': 'X',
          'manual': true,
          'order': ['#a'],
        },
        {
          'name': 'Y',
          'manual': true,
          'order': ['#a'],
        },
      ],
    });
  });

  test('BC-3: the facets [1229]', () {
    final today = DateTime.utc(2026, 12, 29);
    final tagged = boardMatchGrammar.parse({
      'tag': ['urgent'],
    });
    expect(tagged.hasItemFacets, isTrue);
    final item = TomItem(id: 'i1', headline: 'T', tags: const ['urgent']);
    expect(
      tagged.lower(today: today).matches((k) => boardItemProperty(item, k)),
      isTrue,
    );
    final overdue = boardMatchGrammar.parse({'due': 'overdue'});
    TomItem due(TomTodoStatus status) => TomItem(
      id: 'd',
      headline: 'D',
      status: status,
      due: DateTime.utc(2026, 12, 1),
    );
    bool matches(TomItem i) =>
        overdue.lower(today: today).matches((k) => boardItemProperty(i, k));
    expect(matches(due(TomTodoStatus.inProgress)), isTrue);
    expect(matches(due(TomTodoStatus.completed)), isFalse);
    expect(
      boardMatchGrammar.parse({
        'category': ['work'],
      }).hasItemFacets,
      isFalse,
    );
  });

  test('BC-4: pins [1229]', () {
    expect(boardEncodeAnchor(BoardAnchor.parse('#s!i')), '#i');
    expect(
      boardAnchorNamesItem(
        BoardAnchor.parse('#s!i'),
        holderId: 's',
        itemId: 'i',
      ),
      isTrue,
    );
    expect(
      boardAnchorNamesItem(BoardAnchor.parse('#i'), holderId: 's', itemId: 'i'),
      isTrue,
    );
  });
}
