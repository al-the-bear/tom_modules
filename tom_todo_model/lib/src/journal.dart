/// Journal entries (webwork D8 §11.4, D1 §7.9): an entry is a light item
/// whose membership in a journal carries the **entry date** as its order key
/// — an ISO moment with its offset, editable, kept per journal, so one item
/// may be filed under different dates in two journals.
///
/// The rules here are the item's, whatever store holds it:
///
/// - **Filing** gives the item a membership in the journal at a date;
///   filing it again changes the date.
/// - **Moving** the entry to another list keeps its journals: memberships
///   are the item's own, so they travel with it; across documents a
///   same-document reference is rewritten to name its document
///   ([tomRebaseMemberships]).
/// - **Removing** an entry from a journal removes one membership; the item
///   stays in its home list.
/// - **"Move to todo" is one way**: the item gets the `todo` type and the
///   status `not-started` in place, its id, home and memberships kept, so it
///   is a journal entry and a todo. No journal rule removes the `todo` type
///   again; a migrated entry ([tomIsMigratedEntry]) is shown read-only in
///   its journals.
///
/// A journal is named by a membership reference (`#<id>` in its own
/// document, `<document>#<id>` from another); [names] predicates say which
/// references name the journal at hand.
library;

import 'item.dart';
import 'todo.dart';
import 'todo_reminders.dart';

/// A predicate over membership references: whether one names the journal.
typedef TomJournalNames = bool Function(String ref);

/// The predicate for the journal [journalId] of [journalLocator], read from
/// an item at home in [hostLocator]: `#<id>` when both are the same
/// document, `<journalLocator>#<id>` always.
TomJournalNames tomJournalNames(
  String journalId, {
  required String journalLocator,
  required String? hostLocator,
}) =>
    (ref) =>
        ref == '$journalLocator#$journalId' ||
        (ref == '#$journalId' && hostLocator == journalLocator);

/// The membership reference an item at home in [hostLocator] writes for
/// the journal [journalId] of [journalLocator].
String tomJournalRef(
  String journalId, {
  required String journalLocator,
  required String? hostLocator,
}) => hostLocator == journalLocator
    ? '#$journalId'
    : '$journalLocator#$journalId';

/// A new journal entry: a light item (no todo status) with [headline], its
/// Markdown [description] and a membership [journalRef] dated [at].
TomItem tomNewJournalEntry({
  required String id,
  required String headline,
  String? description,
  required String journalRef,
  required DateTime at,
}) => TomItem(
  id: id,
  headline: headline,
  description: (description ?? '').trim().isEmpty ? null : description,
  status: TomTodoStatus.none,
  itemTypes: const [],
  memberships: [TomItemMembership(ref: journalRef, order: tomFormatMoment(at))],
);

/// Files [item] in the journal [journalRef] at [at]: a membership is added,
/// or the existing one (named by [names], default [journalRef] itself) gets
/// the new entry date.
void tomFileInJournal(
  TomItem item,
  String journalRef,
  DateTime at, {
  TomJournalNames? names,
}) {
  final matches = names ?? (ref) => ref == journalRef;
  final date = tomFormatMoment(at);
  final next = <TomItemMembership>[];
  var found = false;
  for (final m in item.memberships) {
    if (!matches(m.ref)) {
      next.add(m);
    } else if (!found) {
      next.add(TomItemMembership(ref: m.ref, order: date));
      found = true;
    }
  }
  if (!found) next.add(TomItemMembership(ref: journalRef, order: date));
  item.memberships = next;
}

/// The entry date of [item] in the journal [names] names, or null when it
/// is not filed there (or its order key is no moment).
DateTime? tomEntryDate(TomItem item, TomJournalNames names) {
  for (final m in item.memberships) {
    if (names(m.ref)) return tomParseMoment(m.order);
  }
  return null;
}

/// Whether [item] is filed in the journal [names] names.
bool tomInJournal(TomItem item, TomJournalNames names) =>
    item.memberships.any((m) => names(m.ref));

/// Removes [item] from the journal [names] names: one membership goes, the
/// item stays where it is. Answers whether one was removed.
bool tomRemoveFromJournal(TomItem item, TomJournalNames names) {
  final before = item.memberships.length;
  item.memberships = [
    for (final m in item.memberships)
      if (!names(m.ref)) m,
  ];
  return item.memberships.length != before;
}

/// Whether [item] is a migrated entry: it has the `todo` type ("Move to
/// todo" was applied, or it was a todo filed in the journal).
bool tomIsMigratedEntry(TomItem item) => item.hasStoredType(TomItemType.todo);

/// **Move to todo** (one way): [item] gets the `todo` type and, when it had
/// no todo status, `not-started`; its id, home and memberships stay.
/// Answers whether anything changed. There is no journal rule that reverses
/// it; undo reverses the edit, the generic item view can remove the type.
bool tomMoveEntryToTodo(TomItem item) {
  if (tomIsMigratedEntry(item)) return false;
  item.addType(TomItemType.todo);
  if (item.status == TomTodoStatus.none) item.status = TomTodoStatus.notStarted;
  return true;
}

/// The entries of [items] filed in the journal [names] names, newest first
/// ([newestFirst] false: oldest first); an entry without a readable date
/// last, the ties by headline.
List<TomItem> tomJournalEntries(
  Iterable<TomItem> items,
  TomJournalNames names, {
  bool newestFirst = true,
}) {
  final entries = [
    for (final item in items)
      if (tomInJournal(item, names)) item,
  ];
  entries.sort((a, b) {
    final x = tomEntryDate(a, names);
    final y = tomEntryDate(b, names);
    if (x == null || y == null) {
      if (x != null) return -1;
      if (y != null) return 1;
      return a.headline.compareTo(b.headline);
    }
    final c = newestFirst ? y.compareTo(x) : x.compareTo(y);
    return c != 0 ? c : a.headline.compareTo(b.headline);
  });
  return entries;
}

/// The local day of [at] as `yyyy-MM-dd`: the day an entry is grouped
/// under.
String tomJournalDay(DateTime at) {
  final local = at.toLocal();
  return TomItem.encodeDate(DateTime.utc(local.year, local.month, local.day));
}

/// Rewrites [item]'s same-document membership references when it moves
/// from the document [from] to the document [to], so it stays in its
/// journals: `#<id>` becomes `<from>#<id>`, and `<to>#<id>` becomes
/// `#<id>`. A move within one document changes nothing.
void tomRebaseMemberships(
  TomItem item, {
  required String from,
  required String to,
}) {
  if (from == to) return;
  item.memberships = [
    for (final m in item.memberships)
      if (m.ref.startsWith('#'))
        TomItemMembership(ref: '$from${m.ref}', order: m.order)
      else if (m.ref.startsWith('$to#'))
        TomItemMembership(ref: m.ref.substring(to.length), order: m.order)
      else
        m,
  ];
}

/// Removes every membership [names] names from [items] (a journal
/// deleted): the entries stay in their lists. Answers the items changed.
List<TomItem> tomRemoveJournalMemberships(
  Iterable<TomItem> items,
  TomJournalNames names,
) => [
  for (final item in items)
    if (tomRemoveFromJournal(item, names)) item,
];
