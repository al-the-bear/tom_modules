/// The resource notation (`TomTodoResource`) against the shared example list
/// `test/fixtures/resource_examples.yaml`, which the extension's TypeScript
/// twin (`src/utils/todoResource.ts`) passes too.
///
///   RN-1 every parse example: the normal form and its parts, or the refusal
///   RN-2 every remote example
///   RN-3 every overlap example, both ways round
///   RN-4 the normal form reads back as itself
///   RN-5 the workflow warns on older and refused forms; normalising writes
///        the notation
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:yaml/yaml.dart';

final YamlMap examples =
    loadYaml(File('test/fixtures/resource_examples.yaml').readAsStringSync())
        as YamlMap;

Object? part(TomTodoResource r, String key) => switch (key) {
  'type' => r.type.wire,
  'server' => r.server,
  'port' => r.port,
  'owner' => r.owner,
  'repository' => r.repository,
  'branch' => r.branch,
  'path' => r.path,
  'tag' => r.tag,
  'asset' => r.asset,
  'name' => r.name,
  'legacy' => r.isLegacy,
  'normal' => r.format(),
  _ => throw ArgumentError('unknown example key $key'),
};

void main() {
  test('RN-1: every parse example', () {
    for (final e in examples['parse'] as YamlList) {
      final input = '${e['input']}';
      if (e['error'] != null) {
        expect(
          () => TomTodoResource.parse(input),
          throwsA(
            isA<TomTodoResourceException>().having(
              (x) => x.code.name,
              'code',
              e['error'],
            ),
          ),
          reason: input,
        );
        continue;
      }
      final r = TomTodoResource.parse(input);
      for (final key in (e as YamlMap).keys.where((k) => k != 'input')) {
        expect(part(r, '$key'), e[key], reason: '$input: $key');
      }
    }
  });

  test('RN-2: every remote example', () {
    for (final e in examples['remotes'] as YamlList) {
      final remote = '${e['remote']}';
      TomTodoResource read() => TomTodoResource.fromRemote(
        remote,
        branch: e['branch'] as String?,
        path: e['path'] as String?,
      );
      if (e['error'] != null) {
        expect(
          read,
          throwsA(
            isA<TomTodoResourceException>().having(
              (x) => x.code.name,
              'code',
              e['error'],
            ),
          ),
          reason: remote,
        );
      } else {
        expect(read().format(), e['normal'], reason: remote);
      }
    }
  });

  test('RN-3: every overlap example, both ways round', () {
    for (final e in examples['overlap'] as YamlList) {
      final a = TomTodoResource.parse('${e['a']}');
      final b = TomTodoResource.parse('${e['b']}');
      expect(a.overlaps(b), e['overlap'], reason: '${e['a']} / ${e['b']}');
      expect(b.overlaps(a), e['overlap'], reason: '${e['b']} / ${e['a']}');
    }
  });

  test('RN-4: the normal form reads back as itself', () {
    for (final e in examples['parse'] as YamlList) {
      if (e['error'] != null) continue;
      final normal = TomTodoResource.parse('${e['input']}').format();
      final again = TomTodoResource.parse(normal);
      expect(again.format(), normal);
      expect(again.isLegacy, isFalse);
      expect(again, TomTodoResource.parse('${e['input']}'));
    }
    expect(
      TomTodoResource.git(
        server: 'GitHub.com',
        owner: 'o',
        repository: 'r.git',
        path: 'lib/',
      ).format(),
      'git://github.com/o/r#lib/',
    );
    expect(TomTodoResource.tryParse('tom_core'), isNull);
  });

  test('RN-5: the workflow warns, normalising writes the notation', () {
    final wf = TomItemWorkflow(
      resources: const [
        'git://github.com/o/r#lib/',
        'al-the-bear/tom_modules#tom_todo_model/**',
        'tom_core',
      ],
    );
    final warnings = wf.resourceWarnings();
    expect(warnings, hasLength(2));
    expect(
      warnings.first,
      contains(
        'write "git://github.com/al-the-bear/tom_modules#tom_todo_model/"',
      ),
    );
    expect(warnings.last, contains('short form'));
    expect(wf.normaliseResources, throwsA(isA<TomTodoResourceException>()));
    expect(wf.resources!.last, 'tom_core', reason: 'nothing changed');
    wf.resources = ['infra:fleet', 'GITHUB/o/r'.toLowerCase()];
    wf.normaliseResources();
    expect(wf.resources, ['named://infra/fleet', 'git://github.com/o/r']);
    expect(wf.resourceWarnings(), isEmpty);
  });
}
