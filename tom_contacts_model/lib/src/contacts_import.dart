/// A `.vcf` import into a contacts list, matched by `UID`.
library;

import 'contact.dart';
import 'vcard_codec.dart';

/// What importing a file into a contacts list would do, for the review a
/// host shows before it applies it.
///
/// Each card is matched by `UID`, compared as written: a known `UID` updates
/// that record — the card replaces it, unknown properties included — and an
/// unknown one is added. A card whose `UID` appears twice in the file counts
/// once, the last one winning.
final class ContactsImportPlan {
  ContactsImportPlan._(
    this._existing,
    this.added,
    this.updated,
    this.unchanged,
    this.problems,
  );

  /// The plan for reading [read] into [existing].
  factory ContactsImportPlan(List<Contact> existing, VCardReadResult read) {
    final byUid = {for (final c in existing) c.uid: c};
    final cards = <String, Contact>{};
    for (final card in read.contacts) {
      cards.remove(card.uid);
      cards[card.uid] = card;
    }
    final added = <Contact>[];
    final updated = <({Contact before, Contact after})>[];
    final unchanged = <Contact>[];
    for (final card in cards.values) {
      final known = byUid[card.uid];
      if (known == null) {
        added.add(card);
      } else if (known == card) {
        unchanged.add(card);
      } else {
        updated.add((before: known, after: card));
      }
    }
    return ContactsImportPlan._(
      List.unmodifiable(existing),
      List.unmodifiable(added),
      List.unmodifiable(updated),
      List.unmodifiable(unchanged),
      List.unmodifiable(read.problems),
    );
  }

  final List<Contact> _existing;

  /// Cards whose `UID` the list does not hold, in file order.
  final List<Contact> added;

  /// Records a card changes: the record before and the card that replaces it.
  final List<({Contact before, Contact after})> updated;

  /// Cards equal to the record they match.
  final List<Contact> unchanged;

  /// What reading the file found: cards or lines not readable, and the ids
  /// minted for cards without a `UID`.
  final List<VCardProblem> problems;

  /// Whether applying changes the list.
  bool get changesAnything => added.isNotEmpty || updated.isNotEmpty;

  /// The list after the import: updated records in their places, new ones
  /// after them in file order. The host applies it as one undo step.
  List<Contact> apply() {
    final replacement = {for (final u in updated) u.before.uid: u.after};
    return [for (final c in _existing) replacement[c.uid] ?? c, ...added];
  }
}
