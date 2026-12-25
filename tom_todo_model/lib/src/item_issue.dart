/// The issue extension (`issue:`): an issue item kept in a quest's
/// `issues*.todo.yaml` file, one per product or one for the quest itself.
library;

import 'extension_fields.dart';
import 'todo_release.dart';

/// An issue id, `<KEY>-<date code><two letters>[<letter>]`: the quest's issue
/// key (2–6 upper case letters and digits, starting with a letter), the
/// four-letter date code and a suffix. Accepted only on items whose stored
/// types include `issue`.
const String tomIssueIdPattern =
    r'^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$';

final RegExp tomIssueIdRe = RegExp(tomIssueIdPattern);

/// Whether [id] is an issue id ([tomIssueIdPattern]).
bool tomIsIssueId(String id) => tomIssueIdRe.hasMatch(id);

/// How bad an issue is; [normal] when not written.
enum TomIssueSeverity { critical, high, normal, low }

/// The issue extension. Nested mappings are kept as written once their keys
/// and values are checked.
class TomItemIssue {
  TomItemIssue({
    this.severity,
    Map<String, Object?>? reporter,
    Map<String, Object?>? report,
    List<String> labels = const [],
    this.context,
    this.expected,
    this.rootCause,
    this.resolution,
    this.duplicateOf,
    this.candidate,
    List<String> changeItems = const [],
    List<Map<String, Object?>> tests = const [],
    Map<String, Object?>? mirror,
    Map<String, Object?>? migratedFrom,
    Map<String, Object?> unknownFields = const {},
  }) : unknownFields = tomExtensionUnknownFields(unknownFields, const []),
       reporter = _map(reporter),
       report = _map(report),
       labels = List.of(labels),
       changeItems = List.of(changeItems),
       tests = [for (final t in tests) _map(t)!],
       mirror = _map(mirror),
       migratedFrom = _map(migratedFrom) {
    check();
  }

  /// `critical`, `high`, `normal` or `low`; null reads as `normal`.
  String? severity;

  /// `{login}` or `{name}` (or both): who reported it.
  Map<String, Object?>? reporter;

  /// `{repo, number, url}`: where it was reported.
  Map<String, Object?>? report;

  List<String> labels;
  String? context;
  String? expected;
  String? rootCause;
  String? resolution;

  /// The issue id this one duplicates.
  String? duplicateOf;

  /// The candidate todo it is planned through, `<quest>/<id>`.
  String? candidate;

  /// The change items that fix it, `<product>@<version>#<change item id>`.
  List<String> changeItems;

  /// `[{project, module, ids, scanned, spec_sections}]`: the tests of it.
  List<Map<String, Object?>> tests;

  /// `{status, at}`: the mirrored issue's state.
  Map<String, Object?>? mirror;

  /// `{repo, number, ids}`: the issue it was migrated from.
  Map<String, Object?>? migratedFrom;

  /// The keys this model does not know, kept as written and written back
  /// after the known ones, sorted by code point (webwork D1 §3.5): a field a
  /// later minor adds survives this writer. Only the extension's own keys;
  /// the nested mappings stay checked.
  Map<String, Object?> unknownFields;

  static const List<String> fields = [
    'severity',
    'reporter',
    'report',
    'labels',
    'context',
    'expected',
    'root_cause',
    'resolution',
    'duplicate_of',
    'candidate',
    'change_items',
    'tests',
    'mirror',
    'migrated_from',
  ];

  static const List<String> reporterFields = ['login', 'name'];
  static const List<String> reportFields = ['repo', 'number', 'url'];
  static const List<String> testFields = [
    'project',
    'module',
    'ids',
    'scanned',
    'spec_sections',
  ];
  static const List<String> mirrorFields = ['status', 'at'];
  static const List<String> migratedFromFields = ['repo', 'number', 'ids'];

  static final RegExp _repoRe = RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$');
  static final RegExp _projectRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]*$');

  /// The severity, `normal` when not written.
  TomIssueSeverity get effectiveSeverity => severity == null
      ? TomIssueSeverity.normal
      : TomIssueSeverity.values.byName(severity!);

  bool get isEmpty => toMap().isEmpty;

  /// Refuses a severity outside the four, a reporter with neither `login`
  /// nor `name`, a report number that is not a positive whole number, a
  /// `repo` that is not `<owner>/<repo>`, a candidate that is not
  /// `<quest>/<id>`, a change item outside its pattern, a test without a
  /// project id and a timestamp that is not a date or a zoned timestamp.
  void check() {
    if (severity != null &&
        !TomIssueSeverity.values.any((s) => s.name == severity)) {
      throw FormatException(
        'Issue "severity" must be critical, high, normal or low: "$severity"',
      );
    }
    if (reporter != null) {
      _known(reporter!, reporterFields, 'issue.reporter');
      if (reporter!['login'] == null && reporter!['name'] == null) {
        throw const FormatException('Issue "reporter" needs a login or a name');
      }
    }
    if (report != null) {
      _known(report!, reportFields, 'issue.report');
      _number(report!['number'], 'report.number');
      _repo(report!['repo'], 'report.repo');
    }
    if (candidate != null && !tomQualifiedTodoRe.hasMatch(candidate!)) {
      throw FormatException(
        'Issue "candidate" must read <quest>/<id>: "$candidate"',
      );
    }
    for (final c in changeItems) {
      if (!tomChangeItemRe.hasMatch(c)) {
        throw FormatException(
          'Issue "change_items" entries read <product>@<version>#<change item id>: "$c"',
        );
      }
    }
    for (final t in tests) {
      _known(t, testFields, 'issue.tests');
      final project = t['project'];
      if (project == null || !_projectRe.hasMatch('$project')) {
        throw FormatException(
          'Issue "tests" entries need a project id: "$project"',
        );
      }
      _timestamp(t['scanned'], 'tests.scanned');
    }
    if (mirror != null) {
      _known(mirror!, mirrorFields, 'issue.mirror');
      _timestamp(mirror!['at'], 'mirror.at');
    }
    if (migratedFrom != null) {
      _known(migratedFrom!, migratedFromFields, 'issue.migrated_from');
      _repo(migratedFrom!['repo'], 'migrated_from.repo');
      if (migratedFrom!['number'] != null) {
        _number(migratedFrom!['number'], 'migrated_from.number');
      }
    }
  }

  static void _number(Object? value, String field) {
    if (value is! int || value < 1) {
      throw FormatException(
        'Issue "$field" must be a positive whole number: "$value"',
      );
    }
  }

  static void _repo(Object? value, String field) {
    if (value != null && !_repoRe.hasMatch('$value')) {
      throw FormatException(
        'Issue "$field" must read <owner>/<repo>: "$value"',
      );
    }
  }

  static void _timestamp(Object? value, String field) {
    if (value != null && !tomDateOrTimestampRe.hasMatch('$value')) {
      throw FormatException(
        'Issue "$field" must be a date or a timestamp with its zone: "$value"',
      );
    }
  }

  TomItemIssue copy() => TomItemIssue.fromMap(toMap());

  Map<String, Object?> toMap() => {
    'severity': ?severity,
    if (reporter != null) 'reporter': _map(reporter),
    if (report != null) 'report': _map(report),
    if (labels.isNotEmpty) 'labels': List.of(labels),
    'context': ?context,
    'expected': ?expected,
    'root_cause': ?rootCause,
    'resolution': ?resolution,
    'duplicate_of': ?duplicateOf,
    'candidate': ?candidate,
    if (changeItems.isNotEmpty) 'change_items': List.of(changeItems),
    if (tests.isNotEmpty) 'tests': [for (final t in tests) _map(t)],
    if (mirror != null) 'mirror': _map(mirror),
    if (migratedFrom != null) 'migrated_from': _map(migratedFrom),
    ...tomExtensionWrittenUnknown(unknownFields),
  };

  /// Reads the extension; a key it does not know is kept in [unknownFields].
  static TomItemIssue fromMap(Map<dynamic, dynamic> map) {
    Map<String, Object?>? sub(String key) {
      final v = map[key];
      if (v == null) return null;
      if (v is! Map) {
        throw FormatException('Issue "$key" must be a mapping: $v');
      }
      return _map(v);
    }

    final tests = map['tests'];
    return TomItemIssue(
      severity: map['severity']?.toString(),
      reporter: sub('reporter'),
      report: sub('report'),
      labels: [for (final l in (map['labels'] as List? ?? const [])) '$l'],
      context: map['context']?.toString(),
      expected: map['expected']?.toString(),
      rootCause: map['root_cause']?.toString(),
      resolution: map['resolution']?.toString(),
      duplicateOf: map['duplicate_of']?.toString(),
      candidate: map['candidate']?.toString(),
      changeItems: [
        for (final c in (map['change_items'] as List? ?? const [])) '$c',
      ],
      tests: [
        for (final t in (tests as List? ?? const []))
          t is Map
              ? _map(t)!
              : throw FormatException('Issue "tests" entries are mappings: $t'),
      ],
      mirror: sub('mirror'),
      migratedFrom: sub('migrated_from'),
      unknownFields: tomExtensionUnknownFields(map, fields),
    );
  }
}

Map<String, Object?>? _map(Map<dynamic, dynamic>? value) => value == null
    ? null
    : {for (final e in value.entries) '${e.key}': _copy(e.value)};

Object? _copy(Object? value) => switch (value) {
  Map() => _map(value),
  List() => [for (final v in value) _copy(v)],
  _ => value,
};

void _known(Map<dynamic, dynamic> map, List<String> fields, String what) {
  for (final key in map.keys) {
    if (!fields.contains(key)) {
      throw FormatException('Unknown $what field: "$key"');
    }
  }
}
