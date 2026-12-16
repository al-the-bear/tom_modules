/// What the README example prints, asserted — the expectations are written
/// here, so the test states a claim of its own.
library;

import 'dart:async';

import 'package:test/test.dart';

import '../example/readme_example.dart' as example;

List<String> _printed(void Function() body) {
  final lines = <String>[];
  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => lines.add(line),
    ),
  );
  return lines;
}

void main() {
  test('the example reads an export, imports it by UID, stores it and '
      'writes vCard 4.0', () {
    expect(_printed(example.main), [
      'Ada Lovelace <ada@engines.example> pref 1',
      '0 new, 1 updated',
      '{uid: ada, fn: Ada Lovelace, email: [{value: ada@engines.example, '
          'type: [internet, work], pref: 1}], extra: [{name: X-ABUID, '
          'value: 4B2A:ABPerson}]}',
      'BEGIN:VCARD | VERSION:4.0 | UID:ada | FN:Ada Lovelace | '
          'EMAIL;TYPE=internet,work;PREF=1:ada@engines.example | '
          'X-ABUID:4B2A:ABPerson | END:VCARD | ',
    ]);
  });
}
