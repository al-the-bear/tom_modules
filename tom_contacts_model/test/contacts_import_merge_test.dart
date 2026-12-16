/// Import matched by `UID` (D41 §4) and the merge per record (D41 §3.2).
library;

import 'package:test/test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';

Contact _c(String uid, String name, {String? rev}) => Contact(
  uid: uid,
  fn: ContactValue(name),
  rev: rev == null ? null : ContactValue(rev),
);

void main() {
  group('CONTACTS-IMP: import', () {
    test('CONTACTS-IMP-1: a known UID updates, an unknown one adds, an equal '
        'card is unchanged; apply keeps the order and appends', () {
      final existing = [_c('a', 'Ann'), _c('b', 'Bob'), _c('c', 'Cy')];
      final read = VCardCodec().decode(
        VCardCodec().encode([_c('b', 'Bobby'), _c('d', 'Dee'), _c('c', 'Cy')]),
      );
      final plan = ContactsImportPlan(existing, read);
      expect(plan.added.map((c) => c.uid), ['d']);
      expect(plan.updated.single.before.displayName, 'Bob');
      expect(plan.updated.single.after.displayName, 'Bobby');
      expect(plan.unchanged.map((c) => c.uid), ['c']);
      expect(plan.changesAnything, isTrue);
      expect(plan.apply().map((c) => c.displayName), [
        'Ann',
        'Bobby',
        'Cy',
        'Dee',
      ]);
    });

    test('CONTACTS-IMP-2: a card replaces the record whole, its unknown '
        'properties included', () {
      final existing = [
        const Contact(
          uid: 'a',
          fn: ContactValue('Ann'),
          extra: [ContactProperty('X-OLD', '1')],
        ),
      ];
      final read = VCardCodec().decode(
        'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:a\r\nFN:Ann\r\nX-NEW:2\r\nEND:VCARD\r\n',
      );
      final after = ContactsImportPlan(existing, read).apply().single;
      expect(after.extra.map((p) => p.name), ['X-NEW']);
    });

    test('CONTACTS-IMP-3: what reading found is in the plan', () {
      final read = VCardCodec(
        mintUid: () => 'urn:uuid:m',
      ).decode('BEGIN:VCARD\r\nVERSION:3.0\r\nFN:No id\r\nEND:VCARD\r\n');
      final plan = ContactsImportPlan(const [], read);
      expect(plan.problems.single.kind, VCardProblemKind.mintedUid);
      expect(plan.added.single.uid, 'urn:uuid:m');
    });
  });

  group('CONTACTS-MERGE: merge per record by UID', () {
    final base = [_c('a', 'Ann'), _c('b', 'Bob'), _c('c', 'Cy')];

    test('CONTACTS-MERGE-1: a change on one side is taken, additions on both '
        'sides kept, a deletion on one side applied', () {
      final r = mergeContacts(
        base: base,
        ours: [_c('a', 'Anne'), _c('b', 'Bob'), _c('c', 'Cy'), _c('o', 'Ours')],
        theirs: [_c('a', 'Ann'), _c('t', 'Theirs'), _c('c', 'Cyrus')],
      );
      expect(r.contacts.map((c) => c.displayName), [
        'Anne',
        'Theirs',
        'Cyrus',
        'Ours',
      ]);
      expect(r.conflicts, isEmpty);
    });

    test('CONTACTS-MERGE-2: a record changed on both sides takes the later '
        'REV, and is a conflict', () {
      final r = mergeContacts(
        base: base,
        ours: [
          _c('a', 'Ann (ours)', rev: '20261201T100000Z'),
          _c('b', 'Bob'),
          _c('c', 'Cy'),
        ],
        theirs: [
          _c('a', 'Ann (theirs)', rev: '2026-12-01T11:00:00Z'),
          _c('b', 'Bob'),
          _c('c', 'Cy'),
        ],
      );
      expect(r.contacts.first.displayName, 'Ann (theirs)');
      final conflict = r.conflicts.single;
      expect(conflict.kind, ContactConflictKind.bothChanged);
      expect(conflict.base?.displayName, 'Ann');
      expect(conflict.ours?.displayName, 'Ann (ours)');
      expect(conflict.taken, same(conflict.theirs));
    });

    test('CONTACTS-MERGE-3: without a later REV ours is taken', () {
      final r = mergeContacts(
        base: base,
        ours: [_c('a', 'Ours'), _c('b', 'Bob'), _c('c', 'Cy')],
        theirs: [_c('a', 'Theirs'), _c('b', 'Bob'), _c('c', 'Cy')],
      );
      expect(r.conflicts.single.taken.displayName, 'Ours');
    });

    test('CONTACTS-MERGE-4: deleted on one side and changed on the other is '
        'kept and flagged', () {
      final r = mergeContacts(
        base: base,
        ours: [_c('a', 'Ann'), _c('c', 'Cy')],
        theirs: [_c('a', 'Ann'), _c('b', 'Bobby'), _c('c', 'Cy')],
      );
      expect(r.contacts.map((c) => c.displayName), ['Ann', 'Bobby', 'Cy']);
      expect(r.conflicts.single.kind, ContactConflictKind.deletedAndChanged);
      expect(r.conflicts.single.ours, isNull);
    });

    test('CONTACTS-MERGE-5: deleted on one side and unchanged on the other '
        'is deleted', () {
      final r = mergeContacts(
        base: base,
        ours: [_c('a', 'Ann'), _c('c', 'Cy')],
        theirs: base,
      );
      expect(r.contacts.map((c) => c.uid), ['a', 'c']);
      expect(r.conflicts, isEmpty);
    });

    test('CONTACTS-MERGE-6: the same UID added differently on both sides is '
        'a conflict', () {
      final r = mergeContacts(
        base: const [],
        ours: [_c('n', 'New (ours)')],
        theirs: [_c('n', 'New (theirs)', rev: '20261201T000000Z')],
      );
      expect(r.contacts.single.displayName, 'New (theirs)');
      expect(r.conflicts.single.kind, ContactConflictKind.bothAdded);
    });
  });

  test('CONTACTS-REV: an edit writes REV in UTC, and REV reads in both '
      'forms', () {
    final touched = _c(
      'a',
      'Ann',
    ).touched(DateTime.utc(2026, 12, 16, 18, 5, 9));
    expect(touched.rev?.value, '20261216T180509Z');
    expect(
      parseContactTimestamp('20261216T180509Z'),
      DateTime.utc(2026, 12, 16, 18, 5, 9),
    );
    expect(
      parseContactTimestamp('2026-12-16T18:05:09Z'),
      DateTime.utc(2026, 12, 16, 18, 5, 9),
    );
    expect(parseContactTimestamp('not a time'), isNull);
  });

  test('CONTACTS-NAME: the display name falls back from FN to N, ORG, email, '
      'UID', () {
    expect(const Contact(uid: 'u').displayName, 'u');
    expect(
      const Contact(uid: 'u', email: [ContactEntry('e@x')]).displayName,
      'e@x',
    );
    expect(
      const Contact(uid: 'u', org: ContactValue(ContactOrg('Co'))).displayName,
      'Co',
    );
    expect(
      const Contact(
        uid: 'u',
        n: ContactValue(ContactName(given: ['A'], family: ['B'])),
      ).displayName,
      'A B',
    );
  });
}
