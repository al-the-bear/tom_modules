/// The in-memory item store and the item index over mixed stores (D2 §2.4,
/// §6a).
library;

import 'package:test/test.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const String _file = '''# Garden todos
quest: garden
todos:
  - id: gx1_ajka-plant
    title: Plant the beds
    status: not-started
    due: 2026-12-20

  - id: gx2_ajka-water
    title: Water
    status: in-progress
''';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('TomInMemoryItemStore', () {
    test('MEM-1: reads, writes and deletes with their home; watch reports '
        'each change once', () async {
      final store = TomInMemoryItemStore(
        storeId: 'scratch',
        items: [TomItem(id: 'a', headline: 'A')],
        container: 'inbox',
      );
      addTearDown(store.dispose);
      final seen = <TomItemChange>[];
      store.watch().listen(seen.add);
      expect((await store.read('a'))!.home.container, 'inbox');
      await store.write(
        TomItem(id: 'b', headline: 'B'),
        container: 'later',
      );
      await store.write(TomItem(id: 'a', headline: 'A2'));
      await store.write(TomItem(id: 'a', headline: 'A2'));
      expect(await store.delete('b'), isTrue);
      expect(await store.delete('b'), isFalse);
      await settle();
      expect(
        [for (final c in seen) '${c.kind.name} ${c.id}'],
        ['added b', 'changed a', 'removed b'],
      );
      expect(
        (await store.read('a'))!.home.container,
        'inbox',
        reason: 'a write without a container keeps the item where it is',
      );
      expect(await store.readAll().map((i) => i.id).toList(), ['a']);
    });

    test('MEM-2: a field the store does not hold is refused, and a read-only '
        'store refuses every write', () async {
      final base = TomInMemoryItemStore(heldFields: TomFieldSet.base);
      await expectLater(
        base.write(
          TomItem(id: 'w', headline: 'W')
            ..workflow = TomItemWorkflow(userAction: true),
        ),
        throwsA(isA<TomFieldsNotHeldException>()),
      );
      final locked = TomInMemoryItemStore(readOnly: true);
      await expectLater(
        locked.write(TomItem(id: 'x', headline: 'X')),
        throwsA(isA<TomStoreReadOnlyException>()),
      );
      await expectLater(
        locked.delete('x'),
        throwsA(isA<TomStoreReadOnlyException>()),
      );
    });
  });

  group('TomItemIndex', () {
    late TomInMemoryItemStore memory;
    late TomTodoFileStore file;
    late TomInMemoryMailStore mail;
    late TomItemIndex index;

    setUp(() async {
      memory = TomInMemoryItemStore(
        storeId: 'doc',
        container: 'journal-1',
        items: [
          TomItem(id: 'n1', headline: 'Morning note')
            ..memberships = [const TomItemMembership(ref: '#journal-1')],
          TomItem(id: 'n2', headline: 'Errand', priority: TomTodoPriority.high),
        ],
      );
      file = TomTodoFileStore(
        storeId: 'garden.todo.yaml',
        text: TomMemoryTodoFileText(_file),
      );
      mail = TomInMemoryMailStore(
        storeId: 'mail',
        items: [
          TomItem(
            id: 'm1',
            headline: 'Invoice',
            mail: TomItemMail(messageId: '<m1@example.org>', mailbox: 'INBOX'),
          ),
        ],
      );
      index = await TomItemIndex.load(
        [memory, file, mail],
        contextOf: (stored) => TomItemTypeContext(
          kindOf: (ref) =>
              ref == '#journal-1' ? TomContainerKind.journal : null,
        ),
      );
    });

    tearDown(() async {
      await index.dispose();
      await memory.dispose();
      await file.dispose();
      await mail.dispose();
    });

    test('IDX-1: one entry per item of every store, in store order, with its '
        'home and its store as origin', () {
      expect(
        [for (final e in index.entries) e.id],
        ['n1', 'n2', 'gx1_ajka-plant', 'gx2_ajka-water', 'm1'],
      );
      final m1 = index.entryOf('m1')!;
      expect(m1.origin, 'mail');
      expect(m1.ownerId, 'INBOX');
      expect(index.entryOf('gx2_ajka-water')!.ownerId, 'garden.todo.yaml');
    });

    test('IDX-2: computed types come from the item and the context: a mail '
        'item is an email, a journal member a journal entry', () {
      expect(index.valueOf(index.entryOf('m1')!, 'type'), contains('email'));
      expect(
        index.valueOf(index.entryOf('n1')!, 'type'),
        contains('journal-entry'),
      );
      expect(
        index.valueOf(index.entryOf('n2')!, 'type'),
        isNot(contains('journal-entry')),
      );
    });

    test('IDX-3: query is tom_query\'s evaluator over every store: a status, '
        'a priority, a type and a date window', () {
      List<String> ids(List<TomQueryTerm> terms) => [
        for (final e in index.query(TomPropertyQuery(terms))) e.id,
      ];
      expect(
        ids([
          const TomQueryTerm('status', TomAnyOf(['in-progress'])),
        ]),
        ['gx2_ajka-water'],
      );
      expect(
        ids([
          const TomQueryTerm('priority', TomAnyOf(['high'])),
        ]),
        ['n2'],
      );
      expect(
        ids([
          const TomQueryTerm('type', TomAnyOf(['email'])),
        ]),
        ['m1'],
      );
      expect(
        ids([
          TomQueryTerm(
            'due',
            TomDateWindow(
              from: DateTime.utc(2026, 12, 15),
              to: DateTime.utc(2026, 12, 31),
            ),
          ),
        ]),
        ['gx1_ajka-plant'],
      );
      expect(index.properties, containsAll(['type', 'due', 'status']));
    });

    test('IDX-4: following, the index converges on every store\'s writes '
        'and deletions', () async {
      index.follow();
      var moved = 0;
      index.changes.listen((_) => moved++);
      await memory.write(TomItem(id: 'n3', headline: 'New'));
      await file.write(
        (await file.read('gx2_ajka-water'))!.item..headline = 'Water often',
      );
      await mail.delete('m1');
      await settle();
      await settle();
      expect(index.entryOf('n3')!.payload.headline, 'New');
      expect(index.entryOf('gx2_ajka-water')!.payload.headline, 'Water often');
      expect(index.entryOf('m1'), isNull);
      expect(moved, 3);
    });

    test('IDX-5: a move between two indexed stores leaves one entry, in the '
        'target', () async {
      index.follow();
      await TomItemMove(source: memory, target: mail, id: 'n2').run();
      await settle();
      await settle();
      expect(index.entryOf('n2')!.origin, 'mail');
      expect(
        [for (final e in index.entries) e.id].where((i) => i == 'n2'),
        hasLength(1),
      );
    });
  });
}
