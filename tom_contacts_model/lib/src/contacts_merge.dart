/// The three-way merge of a contacts list per record by `UID`.
library;

import 'contact.dart';

/// Why a record needed a decision in a merge.
enum ContactConflictKind {
  /// Both sides changed the record differently; the later `REV` was taken
  /// (ours when neither is later).
  bothChanged,

  /// One side deleted the record and the other changed it; the changed
  /// record was kept.
  deletedAndChanged,

  /// Both sides added a record with this `UID`, differently; the later `REV`
  /// was taken (ours when neither is later).
  bothAdded,
}

/// A record the merge decided automatically and a host shows in its merge
/// view: the three versions and the one taken.
final class ContactConflict {
  /// A conflict.
  const ContactConflict({
    required this.kind,
    required this.uid,
    required this.base,
    required this.ours,
    required this.theirs,
    required this.taken,
  });

  /// What happened.
  final ContactConflictKind kind;

  /// The record's `UID`.
  final String uid;

  /// The common ancestor's record, null when it had none.
  final Contact? base;

  /// Our record, null when we deleted it.
  final Contact? ours;

  /// Their record, null when they deleted it.
  final Contact? theirs;

  /// The record the merge kept.
  final Contact taken;
}

/// A merged contacts list and the records that needed a decision.
final class ContactsMergeResult {
  /// A result.
  const ContactsMergeResult(this.contacts, this.conflicts);

  /// The merged list: our order, records only they added after their
  /// predecessor in their list (at the end when it has none in ours).
  final List<Contact> contacts;

  /// The records decided automatically, in the merged list's order.
  final List<ContactConflict> conflicts;
}

/// Merges [ours] and [theirs], which both descend from [base], record by
/// record by `UID`: a record changed on one side only is taken; one changed
/// on both is a conflict whose automatic winner is the later `REV`; one
/// deleted on one side and changed on the other is kept and flagged.
ContactsMergeResult mergeContacts({
  required List<Contact> base,
  required List<Contact> ours,
  required List<Contact> theirs,
}) {
  final b = {for (final c in base) c.uid: c};
  final o = {for (final c in ours) c.uid: c};
  final t = {for (final c in theirs) c.uid: c};
  final conflicts = <String, ContactConflict>{};

  Contact? decide(String uid) {
    final inBase = b[uid];
    final mine = o[uid];
    final their = t[uid];
    if (inBase == null) {
      if (mine == null) return their;
      if (their == null || mine == their) return mine;
      final taken = _later(mine, their);
      conflicts[uid] = ContactConflict(
        kind: ContactConflictKind.bothAdded,
        uid: uid,
        base: null,
        ours: mine,
        theirs: their,
        taken: taken,
      );
      return taken;
    }
    final mineChanged = mine != inBase;
    final theirChanged = their != inBase;
    if (!theirChanged) return mine;
    if (!mineChanged) return their;
    if (mine == their) return mine;
    if (mine == null || their == null) {
      final kept = (mine ?? their)!;
      conflicts[uid] = ContactConflict(
        kind: ContactConflictKind.deletedAndChanged,
        uid: uid,
        base: inBase,
        ours: mine,
        theirs: their,
        taken: kept,
      );
      return kept;
    }
    final taken = _later(mine, their);
    conflicts[uid] = ContactConflict(
      kind: ContactConflictKind.bothChanged,
      uid: uid,
      base: inBase,
      ours: mine,
      theirs: their,
      taken: taken,
    );
    return taken;
  }

  // Our order first; a record only they hold follows the record before it
  // in their list.
  final order = [for (final c in ours) c.uid];
  final placed = order.toSet();
  String? previous;
  final insertAfter = <String?, List<String>>{};
  for (final c in theirs) {
    if (!placed.contains(c.uid)) {
      insertAfter.putIfAbsent(previous, () => []).add(c.uid);
    } else {
      previous = c.uid;
    }
  }
  final uids = <String>[
    for (final uid in order) ...[uid, ...?insertAfter[uid]],
    ...?insertAfter[null],
  ];

  final merged = <Contact>[];
  for (final uid in uids) {
    final c = decide(uid);
    if (c != null) merged.add(c);
  }
  return ContactsMergeResult(merged, [
    for (final c in merged)
      if (conflicts[c.uid] case final conflict?) conflict,
  ]);
}

/// The record with the later `REV`; [ours] when neither is later.
Contact _later(Contact ours, Contact theirs) {
  final a = ours.rev == null ? null : parseContactTimestamp(ours.rev!.value);
  final b = theirs.rev == null
      ? null
      : parseContactTimestamp(theirs.rev!.value);
  if (b != null && (a == null || b.isAfter(a))) return theirs;
  return ours;
}
