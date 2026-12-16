// An unknown key inside an item extension (people, mail, issue) is kept as
// written and written back after the known keys, sorted by code point
// (webwork D1 §3.5), so a field a later minor adds survives an older writer.
import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

Map<String, Object?> _record() => {
  'id': 'x1',
  'title': 'Mail',
  'people': {
    'from': {'address': 'a@example.org'},
    'zeta': 1,
    'alpha': {
      'nested': [1, 2],
    },
  },
  'mail': {'message_id': '<m@x>', 'thread_ref': 't-9', 'Upper': true},
  'issue': {
    'severity': 'high',
    'triage': {'by': 'bot'},
  },
};

void main() {
  test('EXTUNK-1: unknown keys are read, kept and written after the known '
      'ones, sorted by code point', () {
    final item = TomItem.fromMap(_record());
    expect(item.people!.unknownFields, {
      'zeta': 1,
      'alpha': {
        'nested': [1, 2],
      },
    });
    final map = item.toMap();
    expect((map['people']! as Map).keys.toList(), ['from', 'alpha', 'zeta']);
    expect((map['mail']! as Map).keys.toList(), [
      'message_id',
      'Upper',
      'thread_ref',
    ]);
    expect((map['issue']! as Map).keys.toList(), ['severity', 'triage']);
    expect(TomItem.fromMap(map).toMap(), map);
  });

  test('EXTUNK-2: copy and copyWith keep them, deeply copied', () {
    final item = TomItem.fromMap(_record());
    final copy = item.copy();
    expect(copy, item);
    ((copy.people!.unknownFields['alpha']! as Map)['nested']! as List).add(3);
    expect((item.people!.unknownFields['alpha']! as Map)['nested'], [
      1,
      2,
    ], reason: 'the copy shares nothing with the original');
    expect(item.copyWith(headline: 'Other').mail!.unknownFields, {
      'thread_ref': 't-9',
      'Upper': true,
    });
  });

  test('EXTUNK-3: they are part of value equality', () {
    final a = TomItem.fromMap(_record());
    final changed = _record();
    (changed['issue']! as Map)['triage'] = {'by': 'person'};
    expect(TomItem.fromMap(changed), isNot(a));
  });

  test('EXTUNK-4: an extension holding only an unknown key is not empty', () {
    final item = TomItem.fromMap({
      'id': 'x2',
      'title': 'Later',
      'mail': {'future': 'kept'},
    });
    expect(item.mail!.isEmpty, isFalse);
    expect(item.toMap()['mail'], {'future': 'kept'});
  });

  test('EXTUNK-5: code-point order puts a character above U+FFFF after '
      'U+E000', () {
    final item = TomItem.fromMap({
      'id': 'x3',
      'title': 'Order',
      'people': {'\u{1F600}': 1, '': 2, 'b': 3},
    });
    expect((item.toMap()['people']! as Map).keys.toList(), [
      'b',
      '',
      '\u{1F600}',
    ]);
  });
}
