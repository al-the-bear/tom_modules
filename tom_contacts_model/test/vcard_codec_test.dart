/// The `.vcf` reader and writer against exports as Apple Contacts and Google
/// Contacts write them (vCard 3.0) and a vCard 4.0 file: every property D41
/// §3.1 names mapped, every other one kept, and a round trip that loses
/// nothing.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

VCardCodec _codec() {
  var n = 0;
  return VCardCodec(mintUid: () => 'urn:uuid:minted-${++n}');
}

/// The logical lines of [text] (unfolded), BEGIN/END/VERSION left out.
List<String> _logicalLines(String text) {
  final out = <String>[];
  for (final line in text.replaceAll('\r\n', '\n').split('\n')) {
    if (line.startsWith(' ') && out.isNotEmpty) {
      out.add(out.removeLast() + line.substring(1));
    } else if (line.isNotEmpty) {
      out.add(line);
    }
  }
  return out;
}

void main() {
  group('VCARD-APPLE: an Apple Contacts export (vCard 3.0)', () {
    late VCardReadResult read;
    late Contact ada;
    setUp(() {
      read = _codec().decode(_fixture('apple_contacts.vcf'));
      ada = read.contacts.first;
    });

    test('VCARD-APPLE-1: both cards are read, with no problem', () {
      expect(read.contacts, hasLength(2));
      expect(read.problems, isEmpty);
    });

    test(
      'VCARD-APPLE-2: the names, organisation and title map to their keys',
      () {
        expect(ada.uid, '4b2a1e6c-1d2f-4c3a-9f00-1234567890ab');
        expect(ada.fn?.value, 'Ada Lovelace');
        expect(ada.n?.value.family, ['Lovelace']);
        expect(ada.n?.value.given, ['Ada']);
        expect(ada.n?.value.additional, ['Augusta']);
        expect(ada.n?.value.prefixes, ['Countess']);
        expect(ada.nickname.single.value, ['Ada']);
        expect(
          ada.org?.value,
          const ContactOrg('Analytical Engines Ltd.', units: ['Research']),
        );
        expect(ada.title?.value, 'Mathematician');
      },
    );

    test('VCARD-APPLE-3: TYPE values are lower-case and a 3.0 `type=pref` is '
        'PREF 1', () {
      expect(ada.email.first.value, 'ada@engines.example');
      expect(ada.email.first.type, ['internet', 'work']);
      expect(ada.email.first.pref, 1);
      expect(ada.email.last.pref, isNull);
      expect(ada.tel.first.type, ['cell', 'voice']);
      expect(ada.tel.first.pref, 1);
    });

    test('VCARD-APPLE-4: a grouped property keeps its group, and the '
        'grouped X- properties keep it in their name', () {
      final adr = ada.adr.single;
      expect(adr.params[contactGroupKey], 'item1');
      expect(adr.value.street, ["12 St James's Square"]);
      expect(adr.value.locality, ['London']);
      expect(adr.value.code, ['SW1Y 4JH']);
      expect(adr.value.country, ['United Kingdom']);
      expect(ada.url.single.params[contactGroupKey], 'item2');
      expect(ada.extra.map((p) => p.name), [
        'PRODID',
        'item1.X-ABADR',
        'item2.X-ABLabel',
        'item3.X-ABRELATEDNAMES',
        'item3.X-ABLabel',
        'X-ABUID',
      ]);
      expect(ada.extra[2].value, r'_$!<HomePage>!$_');
      expect(ada.extra[3].params, {'TYPE': 'pref'});
    });

    test('VCARD-APPLE-5: text is unescaped, a dated birthday keeps its '
        'parameter, categories are a list', () {
      expect(
        ada.note?.value,
        'First programmer, by most accounts.\nWrote the notes on the engine.',
      );
      expect(ada.bday?.value, '1815-12-10');
      expect(ada.bday?.params, {'VALUE': 'date'});
      expect(ada.groups, ['Science', 'History']);
      expect(ada.rev?.value, '2026-11-18T09:00:00Z');
    });

    test('VCARD-APPLE-6: an inline 3.0 photo becomes a data: URI with its '
        'bytes intact', () {
      final photo = ada.photo!.value;
      expect(photo, startsWith('data:image/jpeg;base64,'));
      final bytes = base64.decode(photo.substring(photo.indexOf(',') + 1));
      expect(bytes, [
        for (var i = 0; i < 3; i++) ...List.generate(256, (b) => b),
      ]);
      expect(ada.photo!.params, isEmpty);
    });

    test('VCARD-APPLE-7: a company card reads as one with its organisation '
        'and a grouped email', () {
      final company = read.contacts.last;
      expect(company.displayName, 'Analytical Engines Ltd.');
      expect(company.org?.value, const ContactOrg('Analytical Engines Ltd.'));
      expect(company.email.single.params[contactGroupKey], 'item1');
      expect(company.extra.map((p) => p.name), contains('X-ABShowAs'));
    });
  });

  group('VCARD-GOOGLE: a Google Contacts export (vCard 3.0)', () {
    late VCardReadResult read;
    setUp(() => read = _codec().decode(_fixture('google_contacts.vcf')));

    test('VCARD-GOOGLE-1: cards without a UID get a minted one, reported', () {
      expect(read.contacts.map((c) => c.uid), [
        'urn:uuid:minted-1',
        'urn:uuid:minted-2',
      ]);
      expect(read.problems.map((p) => (p.kind, p.detail)), [
        (VCardProblemKind.mintedUid, 'urn:uuid:minted-1'),
        (VCardProblemKind.mintedUid, 'urn:uuid:minted-2'),
      ]);
      expect(read.problems.first.line, 1);
    });

    test('VCARD-GOOGLE-2: the properties map, a quoted word and an escaped '
        'comma in a note included', () {
      final grace = read.contacts.first;
      expect(
        grace.n?.value.display,
        'Rear Admiral Grace Brewster Murray Hopper',
      );
      expect(grace.email.map((e) => e.value), [
        'grace@navy.example',
        'hopper@example.org',
      ]);
      expect(grace.email.first.type, ['internet', 'work']);
      expect(grace.adr.single.value.region, ['DC']);
      expect(grace.url.single.value, 'https://www.example.org/hopper');
      expect(
        grace.note?.value,
        "Coined \"debugging\"; said: it's easier to ask forgiveness, than "
        'permission.',
      );
      expect(grace.groups, ['myContacts', 'Navy']);
      expect(read.contacts.last.extra.single.name, 'item1.X-ABLabel');
      expect(read.contacts.last.extra.single.value, '');
    });
  });

  group('VCARD-V4: a vCard 4.0 file', () {
    late Contact emilie;
    setUp(
      () => emilie = _codec().decode(_fixture('vcard4.vcf')).contacts.single,
    );

    test('VCARD-V4-1: UTF-8 names, several nicknames, KIND and ROLE', () {
      expect(emilie.uid, 'urn:uuid:0f3c2b1a-0000-4000-8000-000000000001');
      expect(emilie.kindValue, ContactKind.individual);
      expect(emilie.fn?.value, 'Émilie du Châtelet');
      expect(emilie.n?.value.additional, [
        'Gabrielle',
        'Le Tonnelier de Breteuil',
      ]);
      expect(emilie.nickname.single.value, ['Émilie', 'La divine']);
      expect(emilie.role?.value, 'Translator of Newton');
      expect(emilie.bday?.value, '--1217');
    });

    test('VCARD-V4-2: LABEL is read with its ^ escapes, other parameters are '
        'kept verbatim', () {
      final adr = emilie.adr.single;
      expect(adr.label, 'Château de Cirey\nCirey-sur-Blaise');
      expect(adr.type, ['home']);
      expect(adr.pref, 1);
      final tel = emilie.tel.single;
      expect(tel.value, 'tel:+33-1-23-45-67-89');
      expect(tel.type, ['voice', 'cell']);
      expect(tel.params, {'VALUE': 'uri'});
      expect(emilie.org?.params, {'SORT-AS': '"Cirey"'});
      expect(emilie.org?.value.units, ['Bibliothèque', 'Physique']);
    });

    test('VCARD-V4-3: properties the record does not name are kept in '
        'order', () {
      expect(emilie.extra.map((p) => p.name), [
        'GENDER',
        'LANG',
        'IMPP',
        'X-SOCIALPROFILE',
        'ANNIVERSARY',
      ]);
      expect(emilie.extra[1].params, {'PREF': '1'});
    });
  });

  group('VCARD-RT: the round trip', () {
    for (final name in [
      'apple_contacts.vcf',
      'google_contacts.vcf',
      'vcard4.vcf',
    ]) {
      test('VCARD-RT-1: $name read, written and read again is the same '
          'contacts', () {
        final codec = _codec();
        final first = codec.decode(_fixture(name)).contacts;
        final written = codec.encode(first);
        final again = codec.decode(written);
        expect(again.problems, isEmpty);
        expect(again.contacts, first);
      });

      test('VCARD-RT-2: $name written is vCard 4.0 — VERSION:4.0 on every '
          'card, CRLF, no line over 75 octets', () {
        final written = _codec().encode(
          _codec().decode(_fixture(name)).contacts,
        );
        final physical = written.split('\r\n')..removeLast();
        expect(written.replaceAll('\r\n', ''), isNot(contains('\n')));
        for (final line in physical) {
          expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
        }
        final logical = _logicalLines(written);
        final cards = logical.where((l) => l == 'BEGIN:VCARD').length;
        expect(logical.where((l) => l == 'VERSION:4.0').length, cards);
        expect(written, endsWith('END:VCARD\r\n'));
      });
    }

    test('VCARD-RT-3: a written 4.0 file reads back to identical text', () {
      final codec = _codec();
      final once = codec.encode(codec.decode(_fixture('vcard4.vcf')).contacts);
      final twice = codec.encode(codec.decode(once).contacts);
      expect(twice, once);
    });

    test('VCARD-RT-4: every property of the 4.0 file is written back with '
        'its value; only parameter order and folding differ', () {
      final source = _logicalLines(_fixture('vcard4.vcf'));
      final written = _logicalLines(
        _codec().encode(_codec().decode(_fixture('vcard4.vcf')).contacts),
      );
      String nameAndValue(String line) {
        final head = line.substring(0, line.indexOf(RegExp('[;:]')));
        return '$head${line.substring(_valueStart(line))}';
      }

      expect(
        written.map(nameAndValue).toSet(),
        source.map(nameAndValue).toSet(),
      );
    });
  });

  group('VCARD-TEXT: escaping, folding, malformed input', () {
    test('VCARD-TEXT-1: commas, semicolons, backslashes and newlines survive '
        'every text property', () {
      const nasty =
          r'a,b;c\d'
          '\nline two';
      final contact = Contact(
        uid: 'u1',
        fn: const ContactValue(nasty),
        note: const ContactValue(nasty),
        n: const ContactValue(ContactName(family: [nasty], given: ['x,y'])),
        org: const ContactValue(ContactOrg(nasty, units: [nasty])),
        nickname: const [
          ContactEntry([nasty, 'two']),
        ],
        adr: const [
          ContactEntry(ContactAddress(street: [nasty])),
        ],
      );
      final codec = VCardCodec();
      final back = codec.decode(codec.encode([contact])).contacts.single;
      expect(back, contact);
    });

    test('VCARD-TEXT-2: a long line of multi-byte text folds without '
        'splitting a character', () {
      final contact = Contact(uid: 'u2', note: ContactValue('Château ' * 40));
      final written = VCardCodec().encode([contact]);
      final physical = written.split('\r\n')..removeLast();
      expect(physical.where((l) => l.startsWith(' ')), isNotEmpty);
      for (final line in physical) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      expect(VCardCodec().decode(written).contacts.single, contact);
    });

    test('VCARD-TEXT-3: an unclosed card, a line without a colon and text '
        'outside a card are reported; the good card is kept', () {
      const text =
          'stray text\r\n'
          'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:a\r\nFN:Good\r\nno colon here\r\nEND:VCARD\r\n'
          'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:b\r\n';
      final read = VCardCodec().decode(text);
      expect(read.contacts.single.fn?.value, 'Good');
      expect(read.problems.map((p) => (p.kind, p.line)), [
        (VCardProblemKind.outsideCard, 1),
        (VCardProblemKind.malformedLine, 6),
        (VCardProblemKind.unclosedCard, 8),
      ]);
    });

    test('VCARD-TEXT-4: a second FN is kept as an unknown property, the first '
        'is the formatted name', () {
      final read = VCardCodec().decode(
        'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:c\r\nFN:One\r\nFN;LANGUAGE=fr:Un\r\n'
        'END:VCARD\r\n',
      );
      final c = read.contacts.single;
      expect(c.fn?.value, 'One');
      expect(c.extra.single.name, 'FN');
      expect(c.extra.single.params, {'LANGUAGE': 'fr'});
      expect(c.extra.single.value, 'Un');
    });

    test('VCARD-TEXT-5: a group is exported from the cards that carry its '
        'category', () {
      final read = _codec().decode(_fixture('google_contacts.vcf'));
      final navy = VCardCodec().encodeGroup(read.contacts, 'Navy');
      expect(VCardCodec().decode(navy).contacts.map((c) => c.displayName), [
        'Grace Hopper',
      ]);
    });
  });
}

/// Where a content line's value starts: after the first `:` outside a
/// quoted parameter value.
int _valueStart(String line) {
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    if (line[i] == '"') quoted = !quoted;
    if (line[i] == ':' && !quoted) return i;
  }
  return line.length;
}
