/// The value types of the release model's todo keys: the processes started on
/// a todo (`processes`), the events it reacts to (`on_event`), its
/// specification link (`spec`), the group kinds, the revisioning mode, the
/// review setting and the patterns of products, releases and change items.
library;

import 'todo.dart';

/// A product id of a quest (`quest.yaml` § `products`): lower case letters,
/// digits and `_`, starting with a letter.
const String tomProductIdPattern = r'^[a-z][a-z0-9_]*$';

/// A release, `<product>@<version>`; the version starts with a digit (or `v`
/// and a digit).
const String tomReleasePattern = r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*$';

/// A change item of a release, `<product>@<version>#<change item id>`: the id
/// of its entry in the release's `PRM` change set, `CHI-ITEM-<n>`. Any list
/// item id is accepted; that it names an item of that release is the `PRM`'s
/// check.
const String tomChangeItemPattern =
    r'^[a-z][a-z0-9_]*@v?\d[A-Za-z0-9._+-]*#[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-[1-9]\d*$';

/// A dependency change's id, `DEP-<n>`: its key in the dependency changes of
/// a release's `PRM`. Accepted only on an item of type `dependency-change`.
const String tomDependencyChangeIdPattern = r'^DEP-[1-9][0-9]*$';

/// A todo of a quest, `<quest>/<id>`.
const String tomQualifiedTodoPattern = r'^[A-Za-z0-9][A-Za-z0-9_-]*/[^/\s]+$';

final RegExp tomProductIdRe = RegExp(tomProductIdPattern);
final RegExp tomReleaseRe = RegExp(tomReleasePattern);
final RegExp tomChangeItemRe = RegExp(tomChangeItemPattern);
final RegExp tomDependencyChangeIdRe = RegExp(tomDependencyChangeIdPattern);

/// Whether [id] is a dependency change id ([tomDependencyChangeIdPattern]).
bool tomIsDependencyChangeId(String id) => tomDependencyChangeIdRe.hasMatch(id);
final RegExp tomQualifiedTodoRe = RegExp(tomQualifiedTodoPattern);

/// A name the workspace uses as a folder: a process, a phase, a quest or a
/// run id.
final RegExp tomFolderNameRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

/// A timestamp field: a date `yyyy-MM-dd` or `yyyy-MM-ddTHH:MM[:SS[.f]]` with
/// `Z` or an offset, as `created` and `updated` are written.
final RegExp tomDateOrTimestampRe = RegExp(
  r'^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$',
);

/// What a group todo is in a release (`group_kind`); no value is an ordinary
/// group.
enum TomTodoGroupKind {
  /// The release todo: exactly one per release, with `release` and `product`.
  release('release'),

  /// A release phase todo: a member of exactly one release todo, serving the
  /// phase its `release_phase` names.
  releasePhase('release_phase'),

  /// A product's candidates group, with `product`.
  candidates('candidates'),

  /// A release's change set while the release is planned or in work: the
  /// candidates planning takes into it, with `release` and `product`; it is a
  /// member of its product's candidates group until the release is released.
  changeSet('change_set');

  const TomTodoGroupKind(this.wire);
  final String wire;

  static TomTodoGroupKind fromWire(String value) => values.firstWhere(
    (k) => k.wire == value,
    orElse: () => throw FormatException('Unknown todo group_kind: "$value"'),
  );
}

/// How the unit queued at a todo's level is revisioned (`revisioning_mode`).
enum TomTodoRevisioningMode {
  main('main'),
  releasebranchStrict('releasebranch-strict'),
  releasebranchFree('releasebranch-free');

  const TomTodoRevisioningMode(this.wire);
  final String wire;

  static TomTodoRevisioningMode fromWire(String value) => values.firstWhere(
    (m) => m.wire == value,
    orElse: () =>
        throw FormatException('Unknown todo revisioning_mode: "$value"'),
  );
}

/// Whether a todo's work is reviewed (`review`); [inherit] (`default`) takes
/// the next level's value.
enum TomTodoReview {
  review('review'),
  noReview('no_review'),
  inherit('default');

  const TomTodoReview(this.wire);
  final String wire;

  static TomTodoReview fromWire(String value) => values.firstWhere(
    (r) => r.wire == value,
    orElse: () => throw FormatException('Unknown todo review: "$value"'),
  );
}

/// One move of a process on a todo ([TomTodoProcess.history]): the status
/// (a state-only process) or the position it moved to, when and by whom.
class TomTodoProcessMove {
  TomTodoProcessMove({this.status, Object? position, required this.at, this.by})
    : position = _copy(position) {
    check();
  }

  String? status;

  /// The position as the process engine writes it (a text or a mapping).
  Object? position;

  /// `yyyy-MM-dd` or a timestamp with its zone, verbatim.
  String at;
  String? by;

  static const List<String> fields = ['status', 'position', 'at', 'by'];

  void check() {
    if ((status == null) == (position == null)) {
      throw const FormatException(
        'A process history entry has a status or a position, exactly one',
      );
    }
    if (!tomDateOrTimestampRe.hasMatch(at)) {
      throw FormatException(
        'A process history entry\'s "at" must be a date or a timestamp with its zone: "$at"',
      );
    }
  }

  TomTodoProcessMove copy() =>
      TomTodoProcessMove(status: status, position: position, at: at, by: by);

  Map<String, Object?> toMap() => {
    'status': ?status,
    if (position != null) 'position': _copy(position),
    'at': at,
    'by': ?by,
  };

  static TomTodoProcessMove fromMap(Map<dynamic, dynamic> map) {
    _knownKeys(map, fields, 'processes history');
    final at = map['at'];
    if (at == null) {
      throw const FormatException('A process history entry needs "at"');
    }
    return TomTodoProcessMove(
      status: map['status']?.toString(),
      position: map['position'],
      at: at.toString(),
      by: map['by']?.toString(),
    );
  }
}

/// A process started on a todo (`processes`): the todo is the only place its
/// state is kept. A process with prompts keeps its [position] (the process
/// stack), its [variables] and its lane [run]; a state-only process (a flow
/// facet and no prompts) keeps its [status]. [history] lists its moves,
/// newest last, capped by [addMove].
class TomTodoProcess {
  TomTodoProcess({
    required this.process,
    this.owner,
    this.run,
    Object? position,
    Map<String, String> variables = const {},
    this.status,
    List<TomTodoProcessMove> history = const [],
  }) : position = _copy(position),
       variables = Map.of(variables),
       history = [for (final h in history) h.copy()] {
    check();
  }

  /// The process id (`_ai/processes/<id>/`).
  String process;

  /// The quest whose process it is, when not the todo's own.
  String? owner;

  /// The run (lane) it runs in.
  String? run;

  /// The process stack, as the process engine writes it.
  Object? position;

  /// The process variables (its `runParameters`).
  Map<String, String> variables;

  /// The flow status of a state-only process.
  String? status;

  List<TomTodoProcessMove> history;

  /// The history's length when the flow facet names no `historyLimit`.
  static const int defaultHistoryLimit = 10;

  static const List<String> fields = [
    'process',
    'owner',
    'run',
    'position',
    'variables',
    'status',
    'history',
  ];

  /// Appends [move] and drops the oldest moves beyond [limit].
  void addMove(TomTodoProcessMove move, {int limit = defaultHistoryLimit}) {
    history.add(move.copy());
    if (history.length > limit) {
      history.removeRange(0, history.length - limit);
    }
  }

  void check() {
    if (!tomFolderNameRe.hasMatch(process)) {
      throw FormatException(
        'A "processes" entry\'s "process" must be a process id: "$process"',
      );
    }
    for (final (key, value) in [('owner', owner), ('run', run)]) {
      if (value != null && !tomFolderNameRe.hasMatch(value)) {
        throw FormatException(
          'A "processes" entry\'s "$key" must be a ${key == 'owner' ? 'quest' : 'run'} id: "$value"',
        );
      }
    }
    for (final h in history) {
      h.check();
    }
  }

  TomTodoProcess copy() => TomTodoProcess(
    process: process,
    owner: owner,
    run: run,
    position: position,
    variables: variables,
    status: status,
    history: history,
  );

  Map<String, Object?> toMap() => {
    'process': process,
    'owner': ?owner,
    'run': ?run,
    if (position != null) 'position': _copy(position),
    if (variables.isNotEmpty) 'variables': Map.of(variables),
    'status': ?status,
    if (history.isNotEmpty) 'history': [for (final h in history) h.toMap()],
  };

  static TomTodoProcess fromMap(Map<dynamic, dynamic> map) {
    _knownKeys(map, fields, 'processes');
    final process = map['process'];
    if (process == null) {
      throw const FormatException('A "processes" entry needs "process"');
    }
    final variables = map['variables'];
    if (variables != null && variables is! Map) {
      throw FormatException(
        'A "processes" entry\'s "variables" must be a mapping: $variables',
      );
    }
    return TomTodoProcess(
      process: process.toString(),
      owner: map['owner']?.toString(),
      run: map['run']?.toString(),
      position: map['position'],
      variables: {
        for (final MapEntry(:key, :value)
            in (variables as Map? ?? const {}).entries)
          '$key': '$value',
      },
      status: map['status']?.toString(),
      history: [
        for (final h in (map['history'] as List? ?? const []))
          TomTodoProcessMove.fromMap(h as Map),
      ],
    );
  }
}

/// What an [TomTodoEvent] reacts to.
enum TomTodoEventWhen {
  /// A change of the core status.
  status('status'),

  /// A change of a flow status (optionally of one flow only).
  flow('flow'),

  /// A group got a member.
  memberAdded('member_added');

  const TomTodoEventWhen(this.wire);
  final String wire;

  static TomTodoEventWhen fromWire(String value) => values.firstWhere(
    (w) => w.wire == value,
    orElse: () => throw FormatException('Unknown todo on_event when: "$value"'),
  );
}

/// One action of an [TomTodoEvent]: `on_done`'s actions plus
/// `dependency_update`.
enum TomTodoEventAction {
  unblock('unblock'),
  notify('notify'),

  /// Runs the dependency update for the `PRM` the todo's `source` names.
  dependencyUpdate('dependency_update');

  const TomTodoEventAction(this.wire);
  final String wire;

  static TomTodoEventAction fromWire(String value) => values.firstWhere(
    (a) => a.wire == value,
    orElse: () =>
        throw FormatException('Unknown todo on_event action: "$value"'),
  );
}

/// An event a todo reacts to (`on_event`), raised by the tools and the panel
/// when they write. `on_done` stays the completion event, apart from these.
class TomTodoEvent {
  TomTodoEvent({
    required this.when,
    this.flow,
    this.from,
    this.to,
    List<TomTodoEventAction> action = const [],
    this.quest,
    this.run,
    this.instructions,
    this.actionScalar = false,
  }) : action = List.of(action) {
    check();
  }

  TomTodoEventWhen when;

  /// Whether the file writes a single [action] as a scalar
  /// (`action: notify`, which the schema allows beside a list); one action
  /// is then written back the same way.
  bool actionScalar;

  /// With [TomTodoEventWhen.flow]: only this flow (a process id).
  String? flow;

  /// Only a change from / to this status.
  String? from;
  String? to;

  List<TomTodoEventAction> action;

  /// Where [instructions] are sent as a prompt.
  String? quest;
  String? run;
  String? instructions;

  static const List<String> fields = [
    'when',
    'flow',
    'from',
    'to',
    'action',
    'quest',
    'run',
    'instructions',
  ];

  /// Refuses an event that does nothing (no action, no instructions), a
  /// [flow] on another event than a flow change, and [from] / [to] on
  /// `member_added`.
  void check() {
    if (action.isEmpty && instructions == null) {
      throw const FormatException(
        'An "on_event" entry needs an action or instructions',
      );
    }
    if (flow != null && when != TomTodoEventWhen.flow) {
      throw const FormatException(
        'An "on_event" entry names a "flow" only when it is "flow"',
      );
    }
    if ((from != null || to != null) && when == TomTodoEventWhen.memberAdded) {
      throw const FormatException(
        'An "on_event" entry for "member_added" has no "from" or "to"',
      );
    }
    if (when == TomTodoEventWhen.status) {
      for (final s in [?from, ?to]) {
        TomTodoStatus.fromWire(s);
      }
    }
  }

  TomTodoEvent copy() => TomTodoEvent(
    when: when,
    flow: flow,
    from: from,
    to: to,
    action: action,
    quest: quest,
    run: run,
    instructions: instructions,
    actionScalar: actionScalar,
  );

  Map<String, Object?> toMap() => {
    'when': when.wire,
    'flow': ?flow,
    'from': ?from,
    'to': ?to,
    if (action.length == 1 && actionScalar)
      'action': action.single.wire
    else if (action.isNotEmpty)
      'action': [for (final a in action) a.wire],
    'quest': ?quest,
    'run': ?run,
    'instructions': ?instructions,
  };

  static TomTodoEvent fromMap(Map<dynamic, dynamic> map) {
    _knownKeys(map, fields, 'on_event');
    final when = map['when'];
    if (when == null) {
      throw const FormatException('An "on_event" entry needs "when"');
    }
    final action = map['action'];
    return TomTodoEvent(
      when: TomTodoEventWhen.fromWire(when.toString()),
      flow: map['flow']?.toString(),
      from: map['from']?.toString(),
      to: map['to']?.toString(),
      action: [
        for (final a in (action is List ? action : [?action]))
          TomTodoEventAction.fromWire(a.toString()),
      ],
      quest: map['quest']?.toString(),
      run: map['run']?.toString(),
      instructions: map['instructions']?.toString(),
      actionScalar: action != null && action is! List,
    );
  }
}

/// The form of a [TomTodoSpec] link.
enum TomTodoSpecForm { change, candidate, negotiation, fork, product }

/// A todo's link into the specifications (`spec`), as tom_specs writes it.
/// The known keys are checked; others are kept as written, so a later
/// tom_specs key reads and writes back unchanged.
class TomTodoSpec {
  TomTodoSpec(Map<String, Object?> values)
    : values = _copy(values) as Map<String, Object?> {
    check();
  }

  /// The mapping as written, in its order.
  final Map<String, Object?> values;

  /// The keys this version checks.
  static const List<String> knownFields = [
    'provider',
    'form',
    'interface',
    'neededBy',
    'changeItems',
    'generated',
  ];

  static const List<String> neededByFields = [
    'changeItems',
    'features',
    'stages',
    'byContract',
    'byImplementation',
  ];

  static const List<String> generatedFields = [
    'todo',
    'flow',
    'flowStatus',
    'status',
  ];

  String? get provider => values['provider']?.toString();
  TomTodoSpecForm? get form {
    final f = values['form'];
    return f == null ? null : TomTodoSpecForm.values.byName(f.toString());
  }

  String? get interface => values['interface']?.toString();

  List<String> get changeItems => [
    for (final c in (values['changeItems'] as List? ?? const [])) '$c',
  ];

  void check() {
    final form = values['form'];
    if (form != null &&
        !TomTodoSpecForm.values.any((f) => f.name == form.toString())) {
      throw FormatException(
        'Todo "spec.form" must be one of ${TomTodoSpecForm.values.map((f) => f.name).join(', ')}: "$form"',
      );
    }
    final neededBy = values['neededBy'];
    if (neededBy != null) {
      if (neededBy is! Map) {
        throw FormatException(
          'Todo "spec.neededBy" must be a mapping: $neededBy',
        );
      }
      _knownKeys(neededBy, neededByFields, 'spec.neededBy');
    }
    final changeItems = values['changeItems'];
    if (changeItems != null) {
      if (changeItems is! List) {
        throw FormatException(
          'Todo "spec.changeItems" must be a list: $changeItems',
        );
      }
      for (final c in changeItems) {
        if (!tomChangeItemRe.hasMatch('$c')) {
          throw FormatException(
            'Todo "spec.changeItems" entries read <product>@<version>#<change item id>: "$c"',
          );
        }
      }
    }
    final generated = values['generated'];
    if (generated != null) {
      if (generated is! List || generated.any((g) => g is! Map)) {
        throw FormatException(
          'Todo "spec.generated" must be a list of mappings: $generated',
        );
      }
      for (final g in generated) {
        _knownKeys(g as Map, generatedFields, 'spec.generated');
      }
    }
  }

  TomTodoSpec copy() => TomTodoSpec(values);
  Map<String, Object?> toMap() => _copy(values) as Map<String, Object?>;

  static TomTodoSpec fromMap(Map<dynamic, dynamic> map) =>
      TomTodoSpec({for (final e in map.entries) '${e.key}': e.value});
}

/// Reads the `phases` key: a list of non-empty lists of member ids.
List<List<String>> tomReadPhases(Object? value) {
  if (value == null) return const [];
  if (value is! List || value.any((p) => p is! List || p.isEmpty)) {
    throw FormatException(
      'Todo "phases" must be a list of non-empty lists of member ids: $value',
    );
  }
  return [
    for (final p in value) [for (final m in p as List) '$m'],
  ];
}

Object? _copy(Object? value) => switch (value) {
  Map() => <String, Object?>{
    for (final e in value.entries) '${e.key}': _copy(e.value),
  },
  List() => [for (final v in value) _copy(v)],
  _ => value,
};

void _knownKeys(Map<dynamic, dynamic> map, List<String> fields, String what) {
  for (final key in map.keys) {
    if (!fields.contains(key)) {
      throw FormatException('Unknown todo $what field: "$key"');
    }
  }
}
