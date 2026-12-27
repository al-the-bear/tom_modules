/// webwork 07_woneb8 — journal entries (D8 §11.4, D1 §7.9): memberships
/// dated per journal, moving keeps the journals, removing removes one
/// membership, "Move to todo" one way.
library;

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const _doc = 'mem:/me/journal.webwork';
const _other = 'mem:/team/notes.webwork';

void main() {
  final morning = DateTime(2026, 12, 27, 8, 30);
  final evening = DateTime(2026, 12, 27, 21);
  final names = tomJournalNames(
    'diary',
    journalLocator: _doc,
    hostLocator: _doc,
  );

  test('J1: a new entry is a light item filed at its entry date [1227]', () {
    final entry = tomNewJournalEntry(
      id: 'e1',
      headline: 'Walked by the river',
      description: 'Cold, *bright*.',
      journalRef: '#diary',
      at: morning,
    );
    expect(entry.status, TomTodoStatus.none);
    expect(entry.itemTypes, isEmpty);
    expect(entry.memberships.single.ref, '#diary');
    expect(entry.memberships.single.order, tomFormatMoment(morning));
    expect(tomEntryDate(entry, names), morning);
    expect(
      tomNewJournalEntry(
        id: 'e2',
        headline: 'x',
        description: '  ',
        journalRef: '#d',
        at: morning,
      ).description,
      isNull,
    );
  });

  test('J2: the entry date is per journal and editable [1227]', () {
    final entry = tomNewJournalEntry(
      id: 'e1',
      headline: 'Idea',
      journalRef: '#diary',
      at: morning,
    );
    final work = tomJournalNames(
      'work',
      journalLocator: _other,
      hostLocator: _doc,
    );
    tomFileInJournal(entry, '$_other#work', evening);
    expect(entry.memberships, hasLength(2));
    expect(tomEntryDate(entry, names), morning);
    expect(tomEntryDate(entry, work), evening);
    tomFileInJournal(entry, '#diary', evening, names: names);
    expect(
      entry.memberships,
      hasLength(2),
      reason: 'filed again: the date moves',
    );
    expect(tomEntryDate(entry, names), evening);
  });

  test('J3: the journal reference names the journal from its own document '
      'and from another [1227]', () {
    expect(
      tomJournalRef('diary', journalLocator: _doc, hostLocator: _doc),
      '#diary',
    );
    expect(
      tomJournalRef('diary', journalLocator: _doc, hostLocator: _other),
      '$_doc#diary',
    );
    final fromOther = tomJournalNames(
      'diary',
      journalLocator: _doc,
      hostLocator: _other,
    );
    expect(fromOther('#diary'), isFalse, reason: 'that is another document\'s');
    expect(fromOther('$_doc#diary'), isTrue);
    expect(names('#diary'), isTrue);
  });

  test('J4: moving an entry to another list keeps its journals; across '
      'documents the references name their document [1227]', () {
    final entry =
        tomNewJournalEntry(
            id: 'e1',
            headline: 'Idea',
            journalRef: '#diary',
            at: morning,
          )
          ..memberships = [
            const TomItemMembership(
              ref: '#diary',
              order: '2026-12-27T08:30+01:00',
            ),
            const TomItemMembership(
              ref: '$_other#work',
              order: '2026-12-27T21:00+01:00',
            ),
          ];
    // Within one document the item moves with its memberships unchanged.
    tomRebaseMemberships(entry, from: _doc, to: _doc);
    expect(entry.memberships.first.ref, '#diary');
    // To the other document: '#diary' names the old one, the other's own
    // journal is now same-document.
    tomRebaseMemberships(entry, from: _doc, to: _other);
    expect(entry.memberships.map((m) => m.ref), ['$_doc#diary', '#work']);
    expect(entry.memberships.first.order, '2026-12-27T08:30+01:00');
    final stillIn = tomJournalNames(
      'diary',
      journalLocator: _doc,
      hostLocator: _other,
    );
    expect(tomInJournal(entry, stillIn), isTrue);
  });

  test('J5: removing from a journal removes one membership; deleting a '
      'journal removes every membership naming it [1227]', () {
    final a =
        tomNewJournalEntry(
            id: 'a',
            headline: 'A',
            journalRef: '#diary',
            at: morning,
          )
          ..memberships = [
            const TomItemMembership(
              ref: '#diary',
              order: '2026-12-27T08:30+01:00',
            ),
            const TomItemMembership(
              ref: '#travel',
              order: '2026-12-27T08:30+01:00',
            ),
          ];
    final b = tomNewJournalEntry(
      id: 'b',
      headline: 'B',
      journalRef: '#diary',
      at: evening,
    );
    final c = TomItem(id: 'c', headline: 'Unfiled');
    expect(tomRemoveFromJournal(a, names), isTrue);
    expect(a.memberships.single.ref, '#travel');
    expect(tomRemoveFromJournal(a, names), isFalse);
    final changed = tomRemoveJournalMemberships([a, b, c], names);
    expect(changed.map((i) => i.id), ['b']);
    expect(b.memberships, isEmpty);
  });

  test('J6: Move to todo gives the todo type and not-started in place, '
      'keeps the journals, and is one way [1227]', () {
    final entry = tomNewJournalEntry(
      id: 'e1',
      headline: 'Fix the gate',
      journalRef: '#diary',
      at: morning,
    );
    expect(tomIsMigratedEntry(entry), isFalse);
    expect(tomMoveEntryToTodo(entry), isTrue);
    expect(entry.id, 'e1');
    expect(entry.hasStoredType(TomItemType.todo), isTrue);
    expect(entry.status, TomTodoStatus.notStarted);
    expect(tomInJournal(entry, names), isTrue, reason: 'still in its journal');
    expect(tomIsMigratedEntry(entry), isTrue);
    expect(tomMoveEntryToTodo(entry), isFalse, reason: 'nothing to do again');
    // Removing it from the journal leaves the todo a todo.
    tomRemoveFromJournal(entry, names);
    expect(entry.hasStoredType(TomItemType.todo), isTrue);
    // An entry already in progress keeps its status.
    final started = TomItem(
      id: 'e2',
      headline: 'x',
      itemTypes: const [],
      status: TomTodoStatus.inProgress,
    );
    tomMoveEntryToTodo(started);
    expect(started.status, TomTodoStatus.inProgress);
  });

  test('J7: entries newest first or oldest first, undated last; grouped '
      'by local day [1227]', () {
    final items = [
      tomNewJournalEntry(
        id: 'm',
        headline: 'Morning',
        journalRef: '#diary',
        at: morning,
      ),
      tomNewJournalEntry(
        id: 'e',
        headline: 'Evening',
        journalRef: '#diary',
        at: evening,
      ),
      TomItem(
        id: 'u',
        headline: 'Undated',
        memberships: const [TomItemMembership(ref: '#diary')],
      ),
      TomItem(id: 'x', headline: 'Elsewhere'),
    ];
    expect(tomJournalEntries(items, names).map((i) => i.id), ['e', 'm', 'u']);
    expect(
      tomJournalEntries(items, names, newestFirst: false).map((i) => i.id),
      ['m', 'e', 'u'],
    );
    expect(tomJournalDay(evening), '2026-12-27');
  });
}
