/// webwork 05a_woneb12 — a collaboration todo is an item (D11 §1.3): the
/// item in the todo-file form with its own provenance, plus `blockId`.
library;

import 'package:test/test.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'support/names.dart';

const _anchor = '7f3c9e21-2222-4a5b-8c6d-000000000002';
const _id = 'd0000000-0000-4000-8000-000000000001';
final _t0 = DateTime.utc(2026, 12, 15, 9);
final _t1 = DateTime.utc(2026, 12, 15, 10);

TomAnnotatedTodo _todo({DateTime? updated, String? editedBy}) =>
    TomAnnotatedTodo(
      item: TomItem(
        id: _id,
        headline: 'Review the intro',
        status: TomTodoStatus.inProgress,
        priority: TomTodoPriority.high,
        dependencies: const ['d0000000-0000-4000-8000-000000000099'],
        created: _t0,
        updated: updated,
        author: 'ann',
        editedBy: editedBy,
      ),
      blockId: 'block-3',
    );

void main() {
  group('the entry', () {
    test('WONEBF12-1: is the item\'s todo-file form, then blockId — the keys '
        'and values TomItem.toMap writes, nothing renamed', () {
      final t = _todo(updated: _t1, editedBy: 'bob');
      final map = t.toMap();
      expect(map, {...t.item.toMap(), 'blockId': 'block-3'});
      expect(map['title'], 'Review the intro');
      expect(map['edited_by'], 'bob');
      expect(map['author'], 'ann');
      expect(map['created'], '2026-12-15T09:00:00Z');
      expect(map['updated'], '2026-12-15T10:00:00Z');
      expect(TomAnnotatedTodo.fromMap(map), t);
    });

    test('WONEBF12-2: an entry without created or author is refused, as an '
        'item without them is refused as a collaboration todo', () {
      final map = _todo().toMap()..remove('author');
      expect(
        () => TomAnnotatedTodo.fromMap(map),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => TomAnnotatedTodo(
          item: TomItem(id: _id, headline: 'x'),
        ),
        throwsArgumentError,
      );
    });

    test('WONEBF12-3: a key the item does not have is refused — an old '
        'envelope key such as editedBy is not read', () {
      final map = _todo().toMap()..['editedBy'] = 'bob';
      expect(
        () => TomAnnotatedTodo.fromMap(map),
        throwsA(isA<FormatException>()),
      );
    });

    test('WONEBF12-4: times are kept to the second in UTC, so a stamp from '
        'now() reads back equal', () {
      final t = TomAnnotatedTodo(
        item: TomItem(
          id: _id,
          headline: 'x',
          created: DateTime.utc(2026, 12, 15, 9, 0, 0, 123),
          author: 'ann',
        ),
      );
      expect(t.item.created, _t0);
      expect(TomAnnotatedTodo.fromMap(t.toMap()), t);
    });
  });

  group('editing', () {
    test('WONEBF12-5: editedAt stamps the item\'s updated and edited_by and '
        'keeps author; withItem keeps author and created', () {
      final edited = _todo().editedAt(_t1, editor: 'bob');
      expect(edited.item.updated, _t1);
      expect(edited.item.editedBy, 'bob');
      expect(edited.item.author, 'ann');
      expect(edited.mergeStamp, _t1);
      expect(_todo().mergeStamp, _t0);
      final replaced = _todo().withItem(
        TomItem(id: _id, headline: 'Other', created: _t1, author: 'eve'),
      );
      expect(replaced.item.author, 'ann');
      expect(replaced.item.created, _t0);
      expect(replaced.blockId, 'block-3');
    });

    test('WONEBF12-6: an update through the edit keeps author and created '
        'from the stored todo, stamps the item, and its undo restores the '
        'stored todo whole', () async {
      final store = TomSidecarAnnotationStore(
        medium: TomMemoryBundleMedium(),
        scope: const TomAnnotationScope(names: testNames, 'mem://f'),
      );
      await store.load();
      addTearDown(store.dispose);
      await TomTodoAnnotationEdit.add(store, _anchor, _todo());
      final changed = _todo().item
        ..headline = 'Review the intro again'
        ..author = 'someone-else';
      final edit = await TomTodoAnnotationEdit.update(
        store,
        _anchor,
        _todo().withItem(changed),
        editedAt: _t1,
        editor: 'bob',
      );
      final stored = store.annotationsFor(_anchor).todos.single;
      expect(stored.item.headline, 'Review the intro again');
      expect(stored.item.author, 'ann');
      expect(stored.item.editedBy, 'bob');
      expect(stored.item.updated, _t1);
      await edit!.undo();
      expect(store.annotationsFor(_anchor).todos.single, _todo());
    });
  });

  group('merge', () {
    test('WONEBF12-7: two edits of one todo settle by the item\'s updated '
        'stamp', () {
      TomCollaboration with_(TomAnnotatedTodo t) => TomCollaboration(
        buckets: {
          _anchor: TomAnchorAnnotations(todos: [t]),
        },
      );
      final base = with_(_todo());
      final ours = with_(
        _todo()
            .withItem(_todo().item..headline = 'ours')
            .editedAt(_t1, editor: 'ann'),
      );
      final theirs = with_(
        _todo()
            .withItem(_todo().item..headline = 'theirs')
            .editedAt(_t1.add(const Duration(minutes: 5)), editor: 'bob'),
      );
      final merged = tomMergeAnnotations(ours, theirs, base: base);
      expect(
        merged.merged.buckets[_anchor]!.todos.single.item.headline,
        'theirs',
      );
    });
  });
}
