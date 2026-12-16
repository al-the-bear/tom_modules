/// The map form a document stores a contacts list in (D1 §7.12, D41 §3.1):
/// key order, the bare and the `{value, params}` forms, and a round trip
/// through the `.vcf` files.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';

void main() {
  const codec = ContactsSectionCodec();

  test('CONTACTS-SEC-1: the D1 §7.12 example reads', () {
    final contacts = codec.decode({
      'contacts': [
        {
          'uid': 'urn:uuid:4b2a',
          'fn': 'Ada Lovelace',
          'n': {'family': 'Lovelace', 'given': 'Ada'},
          'email': [
            {
              'value': 'ada@example.org',
              'type': ['work'],
              'pref': 1,
            },
          ],
          'tel': [
            {
              'value': '+44 20 7946 0000',
              'type': ['cell'],
            },
          ],
          'org': 'Analytical Engines',
          'rev': '2026-11-18T09:00:00Z',
        },
      ],
    });
    final ada = contacts.single;
    expect(ada.uid, 'urn:uuid:4b2a');
    expect(ada.n?.value.family, ['Lovelace']);
    expect(ada.email.single.pref, 1);
    expect(ada.org?.value, const ContactOrg('Analytical Engines'));
    expect(ada.tel.single.type, ['cell']);
  });

  test('CONTACTS-SEC-2: a record is written in D41 §3.1 key order, an entry '
      'in {value, type, pref, label, params} order, absent keys left out', () {
    const c = Contact(
      uid: 'u',
      extra: [ContactProperty('GENDER', 'F')],
      rev: ContactValue('20261118T090000Z'),
      categories: [
        ContactEntry(['a']),
      ],
      note: ContactValue('n'),
      url: [ContactEntry('https://x.example')],
      role: ContactValue('r'),
      title: ContactValue('t'),
      org: ContactValue(ContactOrg('o', units: ['u1'])),
      email: [
        ContactEntry(
          'e@x.example',
          params: {'X-A': '1'},
          label: 'L',
          pref: 2,
          type: ['work'],
        ),
      ],
      tel: [ContactEntry('1')],
      adr: [
        ContactEntry(ContactAddress(street: ['s'], locality: ['l'])),
      ],
      bday: ContactValue('--1217'),
      photo: ContactValue('https://x.example/p.jpg'),
      nickname: [
        ContactEntry(['a', 'b']),
      ],
      n: ContactValue(ContactName(given: ['g'], family: ['f'])),
      fn: ContactValue('F'),
      kind: ContactValue('org'),
      other: {'zeta': 1, 'alpha': 2},
    );
    final map = codec.recordToMap(c);
    expect(map.keys, [...contactRecordKeys, 'alpha', 'zeta']);
    expect((map['email'] as List).single, {
      'value': 'e@x.example',
      'type': ['work'],
      'pref': 2,
      'label': 'L',
      'params': {'X-A': '1'},
    });
    expect(((map['email'] as List).single as Map).keys, contactEntryKeys);
    expect(map['n'], {'family': 'f', 'given': 'g'});
    expect(map['adr'], [
      {
        'value': {'street': 's', 'locality': 'l'},
      },
    ]);
    expect(map['nickname'], [
      {
        'value': ['a', 'b'],
      },
    ]);
    expect(map['org'], {
      'name': 'o',
      'units': ['u1'],
    });
    expect(codec.recordFromMap(map), c);
  });

  test('CONTACTS-SEC-3: a single-valued property with parameters is '
      '{value, params}, without them the bare value', () {
    const c = Contact(
      uid: 'u',
      uidParams: {'VALUE': 'text'},
      fn: ContactValue('Plain'),
      org: ContactValue(ContactOrg('Co'), params: {'SORT-AS': '"C"'}),
      n: ContactValue(
        ContactName(family: ['F']),
        params: {contactGroupKey: 'item1'},
      ),
    );
    final map = codec.recordToMap(c);
    expect(map['uid'], {
      'value': 'u',
      'params': {'VALUE': 'text'},
    });
    expect(map['fn'], 'Plain');
    expect(map['org'], {
      'value': 'Co',
      'params': {'SORT-AS': '"C"'},
    });
    expect(map['n'], {
      'value': {'family': 'F'},
      'params': {contactGroupKey: 'item1'},
    });
    expect(codec.recordFromMap(map), c);
  });

  test('CONTACTS-SEC-4: a record without a uid, or a body that is no list, '
      'is refused with where', () {
    expect(
      () => codec.decode({
        'contacts': [
          {'fn': 'Nobody'},
        ],
      }),
      throwsA(
        isA<ContactsFormatException>().having(
          (e) => e.path,
          'path',
          'contacts[0].uid',
        ),
      ),
    );
    expect(
      () => codec.decode({'contacts': 'no'}),
      throwsA(isA<ContactsFormatException>()),
    );
    expect(codec.decode(null), isEmpty);
    expect(codec.decode({}), isEmpty);
  });

  for (final name in [
    'apple_contacts.vcf',
    'google_contacts.vcf',
    'vcard4.vcf',
  ]) {
    test('CONTACTS-SEC-5: $name through the map form and back is the same '
        'contacts, and normalizing is idempotent', () {
      final contacts = VCardCodec(
        mintUid: () => 'urn:uuid:x',
      ).decode(File('test/fixtures/$name').readAsStringSync()).contacts;
      final body = codec.encode(contacts);
      expect(codec.decode(body), contacts);
      expect(codec.normalize(body), body);
    });
  }
}
