# tom_contacts_model

Published on pub.dev as [`tom_contacts_model` 0.1.0](https://pub.dev/packages/tom_contacts_model).

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed and published on pub.dev.

Contacts as vCard 4.0 records (RFC 6350), property by property: a person or
an organisation with names, addresses, phone numbers, email addresses and the
rest, each with the parameters it was written with, and every property the
record does not name kept as it was read. `.vcf` files are read (vCard 4.0
and 3.0) and written (vCard 4.0) without losing anything; an import is
matched by `UID`, two edited copies of a list merge per record, and the list
has a map form a document stores it in. Pure Dart, no I/O.

## Overview

- **The record** (`Contact`) holds `UID`, `KIND`, `FN`, `N`, `NICKNAME`,
  `PHOTO`, `BDAY`, `ADR`, `TEL`, `EMAIL`, `ORG`, `TITLE`, `ROLE`, `URL`,
  `NOTE`, `CATEGORIES` and `REV`. A single-valued property is a
  `ContactValue` (the value and its parameters); a repeated one a list of
  `ContactEntry` (the value, `TYPE`, `PREF`, `LABEL` and the other
  parameters). Structured values are `ContactName`, `ContactAddress` and
  `ContactOrg`. A property the record does not name — another vendor's `X-`
  property, `GENDER`, `IMPP`, `ANNIVERSARY` — is a `ContactProperty` in
  `extra`, in the order read, and is written back unchanged. A vCard group
  (`item1.EMAIL`, as Apple writes it) is kept under `contactGroupKey`.
- **Identity** is the `UID`, compared as written. `displayName` falls back
  from `FN` to the structured name, the organisation, the first email
  address and the `UID`; `touched` writes `REV`.
- **`.vcf`** (`VCardCodec`): `decode` unfolds lines, reads quoted and RFC
  6868 parameter values and vCard 3.0's forms (`type=pref` becomes `PREF=1`,
  an inline `PHOTO;ENCODING=b` a `data:` URI), mints a `urn:uuid:` id for a
  card without a `UID` and reports what it could not read as `VCardProblem`s.
  `encode` writes vCard 4.0 — `VERSION:4.0` on every card, text escaped,
  lines folded at 75 octets without splitting a character, `CRLF` — and
  `encodeGroup` the cards of one category.
- **Import** (`ContactsImportPlan`): each card matched by `UID` — a known one
  replaces its record whole, an unknown one is added — with the added,
  updated and unchanged cards listed for a review and `apply` giving the
  list after it.
- **Merge** (`mergeContacts`): three-way per record by `UID`. A record changed
  on one side is taken; changed on both, the later `REV` wins; deleted on one
  side and changed on the other, it is kept. Every decision is listed as a
  `ContactConflict` for a merge view.
- **Map form** (`ContactsSectionCodec`): `{contacts: [record…]}`, each
  record's keys in a fixed order (`uid`, `kind`, `fn`, `n`, `nickname`,
  `photo`, `bday`, `adr`, `tel`, `email`, `org`, `title`, `role`, `url`,
  `note`, `categories`, `rev`, `extra`), each entry's in `value`, `type`,
  `pref`, `label`, `params`. A single-valued property is its bare value, or
  `{value, params}` when it has parameters.

## Example

```dart
import 'package:tom_contacts_model/tom_contacts_model.dart';

void main() {
  const exported =
      'BEGIN:VCARD\r\nVERSION:3.0\r\nUID:ada\r\nFN:Ada Lovelace\r\n'
      'EMAIL;type=INTERNET;type=WORK;type=pref:ada@engines.example\r\n'
      'X-ABUID:4B2A:ABPerson\r\nEND:VCARD\r\n';

  final read = VCardCodec().decode(exported);
  final ada = read.contacts.single;
  print('${ada.displayName} <${ada.email.single.value}> '
      'pref ${ada.email.single.pref}');
  // Ada Lovelace <ada@engines.example> pref 1

  final existing = [const Contact(uid: 'ada', fn: ContactValue('Ada'))];
  final plan = ContactsImportPlan(existing, read);
  print('${plan.added.length} new, ${plan.updated.length} updated');
  // 0 new, 1 updated

  final body = const ContactsSectionCodec().encode(plan.apply());
  print((body['contacts']! as List).single);
  // {uid: ada, fn: Ada Lovelace, email: [{value: ada@engines.example,
  //  type: [internet, work], pref: 1}], extra: [{name: X-ABUID,
  //  value: 4B2A:ABPerson}]}

  print(VCardCodec().encode(plan.apply()));
  // BEGIN:VCARD
  // VERSION:4.0
  // UID:ada
  // FN:Ada Lovelace
  // EMAIL;TYPE=internet,work;PREF=1:ada@engines.example
  // X-ABUID:4B2A:ABPerson
  // END:VCARD
}
```

The example is `example/readme_example.dart`; `test/readme_example_test.dart`
holds what it prints.

## Tests

The `.vcf` tests read exports in the forms Apple Contacts and Google
Contacts write (vCard 3.0, with Apple's item groups, `X-AB…` properties and
an inline photo) and a vCard 4.0 file, and require a read–write–read round
trip to give the same contacts.

## License

BSD 3-Clause License, see [LICENSE](LICENSE).
