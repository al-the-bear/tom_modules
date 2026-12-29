// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// webwork wwtsm2 — the office password host over the Tom Secrets Manager,
/// against the conformance suite's fake service (secrets_clients/
/// conformance/fake_service) with tsm's own `office-credential-tsm`
/// (test/support/office_helper.dart, compiled once):
///
/// - OSEC-1: a password the manager holds is filled without asking: `match`
///   with the file's key and `pick`, then `get` of `Password` (of
///   `OfficeModifyPassword` for the password to modify);
/// - OSEC-2: no service, no helper, or unreadable bytes: `null`, no place;
/// - OSEC-3: the wait ends at the host's timeout;
/// - OSEC-4: the place is the manager, offered after the open; *Save*
///   proposes the password with the file's key and name;
/// - OSEC-5: *Never for this file* is kept in the never store: no place for
///   that file, also for a new host on the same store;
/// - OSEC-6: a save moves the key (`rekeyFile` from the key read at the open
///   to the saved bytes'); the never list follows the file.
@Timeout(Duration(minutes: 5))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_office_secrets/tom_office_secrets.dart';
import 'package:tom_secrets_client/tom_secrets_client.dart'
    show tomSecretsFileKey;

const _document = 'file:///docs/budget.ods';
final _bytes = Uint8List.fromList(utf8.encode('encrypted budget, as read'));
final _saved = Uint8List.fromList(utf8.encode('encrypted budget, as saved'));
final _key = tomSecretsFileKey(_bytes);
final _savedKey = tomSecretsFileKey(_saved);

const _features = {
  'welcome': {
    'features': ['match', 'propose', 'fileKeys'],
  },
};

late Directory _scratch;
var _runs = 0;
late String _fakeService;
late String _tsm;

/// The conformance suite's fake service, compiled.
Future<String> _compileFakeService(String into) async {
  final source = Directory(
    '${Directory.current.path}/../../secrets_clients/conformance/fake_service',
  );
  if (!source.existsSync()) {
    throw StateError('the conformance fake service is not at ${source.path}');
  }
  if (!File('${source.path}/.dart_tool/package_config.json').existsSync()) {
    await _check(
      Process.run('dart', ['pub', 'get'], workingDirectory: source.path),
    );
  }
  final out = '$into/fake_service';
  await _check(
    Process.run('dart', [
      'compile',
      'exe',
      'bin/fake_service.dart',
      '-o',
      out,
    ], workingDirectory: source.path),
  );
  return out;
}

Future<void> _check(Future<ProcessResult> run) async {
  final result = await run;
  if (result.exitCode != 0) {
    throw StateError('${result.stdout}\n${result.stderr}');
  }
}

/// A running fake service with its runtime directory.
class _Service {
  _Service._(this.process, this.directory);

  final Process process;
  final Directory directory;

  /// Starts the fake service following [script].
  static Future<_Service> start(Map<String, Object?> script) async {
    // A short path: a Unix socket's path stays under 104 bytes on macOS.
    final directory = Directory('${_scratch.path}/r${++_runs}')..createSync();
    await Process.run('chmod', ['700', directory.path]);
    File('${directory.path}/script.json').writeAsStringSync(jsonEncode(script));
    final process = await Process.start(_fakeService, [
      '--dir',
      directory.path,
      '--script',
      '${directory.path}/script.json',
      '--record',
      '${directory.path}/record.json',
    ]);
    final errors = StringBuffer();
    final errorsDone = process.stderr
        .transform(utf8.decoder)
        .listen(errors.write)
        .asFuture<void>();
    final lines = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    final ready = await lines
        .cast<String?>()
        .firstWhere((_) => true, orElse: () => null)
        .timeout(const Duration(seconds: 30));
    if (ready != 'ready') {
      await errorsDone.timeout(const Duration(seconds: 5), onTimeout: () {});
      fail('the fake service did not start: $errors');
    }
    return _Service._(process, directory);
  }

  /// The helper's environment: this service's runtime directory.
  Map<String, String> get environment => {
    ...Platform.environment,
    'TSM_RUNTIME_DIR': directory.path,
  };

  /// Stops it and answers the messages it received.
  Future<List<Map<String, Object?>>> stop() async {
    await process.stdin.close();
    await process.exitCode.timeout(const Duration(seconds: 30));
    final record =
        jsonDecode(File('${directory.path}/record.json').readAsStringSync())
            as Map<String, Object?>;
    return [
      for (final r in record['received'] as List)
        if ((r as Map)['message'] case final Map message)
          message.cast<String, Object?>(),
    ];
  }
}

TomSecretsOfficePasswords _host(
  Map<String, String> environment, {
  Uint8List? Function()? bytes,
  TomSecretsOfficeNeverStore? never,
  Duration timeout = tomSecretsOfficeDefaultTimeout,
  String? tsm,
}) {
  final read = bytes ?? () => _bytes;
  return TomSecretsOfficePasswords(
    bytesOf: (_) async => read(),
    neverStore: never ?? TomSecretsOfficeMemoryNeverStore(),
    tsmExecutable: tsm ?? _tsm,
    environment: environment,
    timeout: timeout,
  );
}

Map<String, Object?> _matches(String key) => {
  'match': {'op': 'match', 'fileKey': key},
  'reply': [
    {
      'send': {
        'op': 'matches',
        'id': r'$id',
        'candidates': [
          {
            'entryId': 'team/~0f3c2a1b4d5e6f708192a3b4c5d6e7f8',
            'title': 'budget.ods',
            'userName': '',
            'matchedUrl': key,
            'hasTotp': false,
          },
        ],
      },
    },
  ],
};

Map<String, Object?> _value(String field, String value) => {
  'match': {'op': 'get', 'field': field},
  'reply': [
    {
      'send': {
        'op': 'value',
        'id': r'$id',
        'value': value,
        'encoding': 'utf8',
        'entry': {
          'store': 'team',
          'uuid': '0f3c2a1b4d5e6f708192a3b4c5d6e7f8',
          'source': 'local',
          'fetchedAt': '2026-12-29T08:59:30Z',
        },
        // The client takes a value only with its version.
        'version': {'modified': '2026-12-01T12:00:00Z', 'revision': 'b1946ac9'},
      },
    },
  ],
};

List<Map<String, Object?>> _ops(List<Map<String, Object?>> received) => [
  for (final m in received)
    if (m['op'] != 'hello') m,
];

void main() {
  setUpAll(() async {
    _scratch = Directory.systemTemp.createTempSync('osec');
    _fakeService = await _compileFakeService(_scratch.path);
    final bin = Directory('${_scratch.path}/bin')..createSync();
    // The helper is tsm under its fourth name: a stand-in tsm, and the
    // helper beside it.
    _tsm = '${bin.path}/tsm';
    File(_tsm).writeAsStringSync('');
    await _check(
      Process.run('dart', [
        'compile',
        'exe',
        'test/support/office_helper.dart',
        '-o',
        '${bin.path}/office-credential-tsm',
      ]),
    );
  });

  tearDownAll(() {
    if (_scratch.existsSync()) _scratch.deleteSync(recursive: true);
  });

  test('OSEC-1: a password the manager holds is filled without asking; the '
      'password to modify comes from OfficeModifyPassword [1229]', () async {
    final service = await _Service.start({
      ..._features,
      'rules': [
        _matches(_key),
        _value('Password', 'open-pw'),
        _value('OfficeModifyPassword', 'modify-pw'),
      ],
    });
    final host = _host(service.environment);
    expect(await host.passwordFor(_document, toModify: false), 'open-pw');
    expect(await host.passwordFor(_document, toModify: true), 'modify-pw');
    host.passwordFitted(_document, toModify: false, fitted: false);
    final sent = _ops(await service.stop());
    final match = sent.firstWhere((m) => m['op'] == 'match');
    expect(match['fileKey'], _key);
    expect(match['pick'], isTrue);
    expect(match.containsKey('url'), isFalse);
    expect([for (final m in sent) m['op']], ['match', 'get', 'match', 'get']);
    expect(
      [for (final m in sent.where((m) => m['op'] == 'get')) m['field']],
      ['Password', 'OfficeModifyPassword'],
    );
  });

  test('OSEC-2: no service, no helper or unreadable bytes: null and no '
      'place [1229]', () async {
    final empty = Directory('${_scratch.path}/empty')..createSync();
    await Process.run('chmod', ['700', empty.path]);
    final noService = _host({
      ...Platform.environment,
      'TSM_RUNTIME_DIR': empty.path,
    });
    expect(await noService.passwordFor(_document, toModify: false), isNull);

    final noHelper = _host(
      Platform.environment,
      tsm: '${_scratch.path}/nowhere/tsm',
    );
    expect(noHelper.helper, isNull);
    expect(await noHelper.passwordFor(_document, toModify: false), isNull);
    expect(noHelper.placeOf(_document), isNull);

    final unreadable = _host(Platform.environment, bytes: () => null);
    expect(await unreadable.passwordFor(_document, toModify: false), isNull);
    expect(unreadable.placeOf(_document), isNull);
  });

  test('OSEC-3: the wait ends at the host\'s timeout: null [1229]', () async {
    final service = await _Service.start({
      ..._features,
      'rules': [
        {
          'match': {'op': 'match'},
          'reply': [
            {
              'send': {'op': 'progress', 'id': r'$id', 'pending': 'unlock'},
            },
          ],
        },
      ],
    });
    final host = _host(
      service.environment,
      timeout: const Duration(seconds: 2),
    );
    final watch = Stopwatch()..start();
    expect(await host.passwordFor(_document, toModify: false), isNull);
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    final match = _ops(
      await service.stop(),
    ).firstWhere((m) => m['op'] == 'match');
    expect(match['timeoutMs'], 2000, reason: 'the helper waits as long');
  });

  test(
    'OSEC-4: the manager is the place, offered after the open; Save '
    'proposes the typed password with the file\'s key and name [1229]',
    () async {
      final service = await _Service.start({
        ..._features,
        'rules': [
          {
            'match': {'op': 'match'},
            'reply': [
              {
                'send': {
                  'op': 'matches',
                  'id': r'$id',
                  'candidates': <Object>[],
                },
              },
            ],
          },
          {
            'match': {'op': 'propose', 'fileKey': _key},
            'reply': [
              {
                'send': {'op': 'accepted', 'id': r'$id'},
              },
            ],
          },
        ],
      });
      final host = _host(service.environment);
      expect(host.offersAfterOpen, isTrue);
      expect(
        host.placeOf(_document),
        isNull,
        reason: 'its key is not read yet',
      );
      expect(await host.passwordFor(_document, toModify: false), isNull);
      final place = host.placeOf(_document)!;
      expect(place.container, 'Tom Secrets Manager');
      expect(place.headline, 'budget.ods');
      await host.remember(_document, password: 'typed-pw', toModify: false);
      final propose = _ops(
        await service.stop(),
      ).singleWhere((m) => m['op'] == 'propose');
      expect(propose['fileKey'], _key);
      expect(propose['title'], 'budget.ods');
      expect(propose['password'], 'typed-pw');
      expect(propose.containsKey('url'), isFalse);
    },
  );

  test('OSEC-5: Never for this file is kept: no place for that file, also '
      'for a new host on the same store [1229]', () async {
    final never = TomSecretsOfficeMemoryNeverStore();
    final empty = Directory('${_scratch.path}/empty5')..createSync();
    await Process.run('chmod', ['700', empty.path]);
    final environment = {
      ...Platform.environment,
      'TSM_RUNTIME_DIR': empty.path,
    };
    final host = _host(environment, never: never);
    await host.passwordFor(_document, toModify: false);
    expect(host.placeOf(_document), isNotNull);
    await host.neverFor(_document);
    expect(host.placeOf(_document), isNull);
    expect(await never.read(), {_key});

    final again = _host(environment, never: never);
    await again.passwordFor(_document, toModify: false);
    expect(again.placeOf(_document), isNull);
    expect(again.placeOf('file:///docs/other.ods'), isNull);
  });

  test('OSEC-6: a save moves the key from the one read at the open to the '
      'saved bytes\'; the never list follows the file [1229]', () async {
    final service = await _Service.start({
      ..._features,
      'rules': [
        {
          'match': {'op': 'match'},
          'reply': [
            {
              'send': {'op': 'matches', 'id': r'$id', 'candidates': <Object>[]},
            },
          ],
        },
        {
          'match': {'op': 'rekeyFile', 'fromKey': _key, 'toKey': _savedKey},
          'reply': [
            {
              'send': {'op': 'rekeyed', 'id': r'$id', 'entries': 1},
            },
          ],
        },
      ],
    });
    var bytes = _bytes;
    final never = TomSecretsOfficeMemoryNeverStore({_key});
    final host = _host(service.environment, bytes: () => bytes, never: never);
    await host.passwordFor(_document, toModify: false);
    bytes = _saved;
    await host.saved(_document);
    await host.saved(_document);
    final rekeys = _ops(
      await service.stop(),
    ).where((m) => m['op'] == 'rekeyFile').toList();
    expect(rekeys, hasLength(1), reason: 'an unchanged file moves nothing');
    expect(rekeys.single['fromKey'], _key);
    expect(rekeys.single['toKey'], _savedKey);
    expect(await never.read(), {_savedKey});
  });
}
