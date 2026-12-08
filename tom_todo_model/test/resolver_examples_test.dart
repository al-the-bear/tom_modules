/// The resolver (`TomTodoResolver`) against the shared example list
/// `test/fixtures/resolver_examples.yaml`, which the extension's TypeScript
/// twin (`src/utils/todoResolver.ts`) passes too.
///
///   RX-1 every resolve case: the record, the chain, the finding codes
///   RX-2 every members case: the members depth first, the finding codes
///   RX-3 every releases case: the derived release membership
///   RX-4 the rules across todos: the codes over all quests
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:yaml/yaml.dart';

final YamlMap examples =
    loadYaml(File('test/fixtures/resolver_examples.yaml').readAsStringSync())
        as YamlMap;

TomTodoResolver resolver() => TomTodoResolver(
  TomTodoMemorySource({
    for (final MapEntry(key: quest, value: files)
        in (examples['quests'] as YamlMap).entries)
      '$quest': {
        for (final MapEntry(key: name, value: todos)
            in (files as YamlMap).entries)
          '$name': jsonEncode({'todos': todos}),
      },
  }),
);

List<String> codes(Iterable<TomTodoFinding> findings) => [
  for (final f in findings) f.code.name,
];

void main() {
  test('RX-1: every resolve case', () {
    final r = resolver();
    for (final c in examples['resolve'] as YamlList) {
      final res = r.resolve('${c['quest']}', '${c['id']}');
      final what = '${c['quest']}/${c['id']}';
      expect(res.record?.ref, c['record'], reason: what);
      expect(
        res.chain,
        List<String>.from(c['chain'] as YamlList),
        reason: what,
      );
      expect(
        codes(res.findings),
        List<String>.from(c['findings'] as YamlList),
        reason: what,
      );
    }
  });

  test('RX-2: every members case', () {
    final r = resolver();
    for (final c in examples['members'] as YamlList) {
      final tree = r.members('${c['quest']}', '${c['id']}');
      final what = '${c['quest']}/${c['id']}';
      expect(
        [for (final m in tree.root.all) ?m.resolution.record?.ref],
        List<String>.from(c['all'] as YamlList),
        reason: what,
      );
      expect(
        codes(tree.findings),
        List<String>.from(c['findings'] as YamlList),
        reason: what,
      );
    }
  });

  test('RX-3: every releases case', () {
    final r = resolver();
    for (final c in examples['releases'] as YamlList) {
      expect(
        [for (final t in r.releasesOf('${c['quest']}', '${c['id']}')) t.ref],
        List<String>.from(c['releases'] as YamlList),
        reason: '${c['quest']}/${c['id']}',
      );
    }
  });

  test('RX-4: the rules across todos', () {
    final found = {for (final f in resolver().check()) f.code.name}.toList()
      ..sort();
    expect(found, List<String>.from(examples['check'] as YamlList));
  });
}
