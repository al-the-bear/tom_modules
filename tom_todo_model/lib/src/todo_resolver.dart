/// The resolver: reference entries (pointers) to their records, a group's
/// members across quests, the derived release membership and the rules that
/// span todos and files.
///
/// It reads the todo files directly through a [TomTodoSource] — no window,
/// no tool: every quest's files are in the one `_ai` clone. A record is
/// looked up in its quest's live files first, then the `-archived` and the
/// `-deleted` siblings.
library;

import 'item.dart';
import 'todo.dart';
import 'todo_file.dart';
import 'todo_file_name.dart';
import 'todo_release.dart';

/// Where the resolver reads the todo files: the quests, each quest's todo
/// file names and their text. The application does the reading.
abstract interface class TomTodoSource {
  /// The quest ids.
  List<String> quests();

  /// The `*.todo.yaml` file names of [quest] (siblings included).
  List<String> todoFileNames(String quest);

  /// The text of [fileName] in [quest], or null when it cannot be read.
  String? readTodoFile(String quest, String fileName);
}

/// A [TomTodoSource] over texts held in memory: quest → file name → text.
class TomTodoMemorySource implements TomTodoSource {
  TomTodoMemorySource(this.files);

  final Map<String, Map<String, String>> files;

  @override
  List<String> quests() => files.keys.toList();

  @override
  List<String> todoFileNames(String quest) =>
      files[quest]?.keys.toList() ?? const [];

  @override
  String? readTodoFile(String quest, String fileName) =>
      files[quest]?[fileName];
}

/// What the resolver reports.
enum TomTodoFindingCode {
  /// A pointer, a member or a dependency names no todo.
  refMissing,

  /// A pointer's record is in a `-deleted` file.
  refDeleted,

  /// A pointer names an id that was renamed; the rename stub was followed.
  refStale,

  /// A pointer names another pointer.
  refToRef,

  /// Groups and pointers lead back to a group already on the chain.
  refCycle,

  /// An entry the model refuses, or a file that cannot be read.
  invalidEntry,

  /// A release todo is a member of a group.
  releaseInGroup,

  /// Two release todos serve one release.
  releaseDuplicate,

  /// A release phase todo is not a member of exactly one release todo, or is
  /// a member of another group too.
  releasePhaseMembership,

  /// A group belongs to more than one release todo.
  groupInTwoReleases,

  /// A member depends on a member of the same or a later phase.
  phaseDependency,
}

/// One finding: its [code], the todo it is about (`<quest>/<id>`), a message
/// and, for chains, the todos followed in order.
class TomTodoFinding {
  const TomTodoFinding(
    this.code,
    this.todo,
    this.message, {
    this.chain = const [],
  });

  final TomTodoFindingCode code;
  final String todo;
  final String message;
  final List<String> chain;

  @override
  String toString() => '${code.name} $todo: $message';
}

/// A todo entry where it was found: quest, file, sibling.
class TomTodoLocated {
  const TomTodoLocated({
    required this.quest,
    required this.fileName,
    required this.sibling,
    required this.item,
  });

  final String quest;
  final String fileName;
  final TomTodoFileSibling sibling;
  final TomItem item;

  /// `<quest>/<id>`.
  String get ref => '$quest/${item.id}';

  @override
  String toString() => ref;
}

/// What [TomTodoResolver.resolve] answers: the [entry] asked for, the
/// [record] it stands for (the entry itself unless it is a pointer or a
/// rename stub), the todos followed ([chain]) and the [findings].
class TomTodoResolution {
  TomTodoResolution(
    this.asked,
    this.entry,
    this.record,
    this.chain,
    this.findings,
  );

  /// `<quest>/<id>` as asked.
  final String asked;
  final TomTodoLocated? entry;
  final TomTodoLocated? record;
  final List<String> chain;
  final List<TomTodoFinding> findings;

  bool get isResolved => record != null;
  bool get isDeleted => record?.sibling == TomTodoFileSibling.deleted;
}

/// A resolved todo with its resolved members (empty for a single todo).
class TomTodoMember {
  TomTodoMember(this.resolution, this.members);

  final TomTodoResolution resolution;
  final List<TomTodoMember> members;

  /// Every member below, depth first.
  Iterable<TomTodoMember> get all sync* {
    for (final m in members) {
      yield m;
      yield* m.all;
    }
  }
}

/// A group's members, resolved recursively, with every finding met on the
/// way (pointers, stubs, cycles).
class TomTodoTree {
  TomTodoTree(this.root, this.findings);

  final TomTodoMember root;
  final List<TomTodoFinding> findings;
}

/// Reads the todo files through a [TomTodoSource] and resolves pointers,
/// members and release membership. The files are read once per quest; make
/// a new resolver to read them again.
class TomTodoResolver {
  TomTodoResolver(this.source);

  final TomTodoSource source;

  final Map<String, _QuestIndex> _quests = {};
  Map<String, List<TomTodoLocated>>? _releaseIndex;

  static final RegExp _stubTitle = RegExp(r'^(\S+): renamed to (\S+)$');

  _QuestIndex _index(String quest) => _quests.putIfAbsent(quest, () {
    final index = _QuestIndex();
    for (final name in source.todoFileNames(quest)) {
      final parsed = TomTodoFileName.parse(name);
      if (parsed == null || parsed.family == TomTodoFileFamily.session) {
        continue;
      }
      final text = source.readTodoFile(quest, name);
      if (text == null) {
        index.errors.add(
          TomTodoFinding(
            TomTodoFindingCode.invalidEntry,
            '$quest/$name',
            'cannot be read',
          ),
        );
        continue;
      }
      final TomTodoFile file;
      try {
        file = TomTodoFile.parse(text);
      } on TomTodoFileFormatException catch (e) {
        index.errors.add(
          TomTodoFinding(
            TomTodoFindingCode.invalidEntry,
            '$quest/$name',
            e.message,
          ),
        );
        continue;
      }
      for (final entry in file.entries) {
        final item = entry.item;
        if (item == null) {
          index.errors.add(
            TomTodoFinding(
              TomTodoFindingCode.invalidEntry,
              '$quest/${entry.raw['id'] ?? '#${entry.index}'}',
              '$name: ${entry.error}',
            ),
          );
          continue;
        }
        final located = TomTodoLocated(
          quest: quest,
          fileName: name,
          sibling: parsed.sibling,
          item: item,
        );
        final current = index.byId[item.id];
        if (current == null || parsed.sibling.index < current.sibling.index) {
          index.byId[item.id] = located;
        }
      }
    }
    return index;
  });

  /// The entry [id] of [quest]: live first, then archived, then deleted.
  TomTodoLocated? find(String quest, String id) => _index(quest).byId[id];

  /// The live entries of [quest] (pointers included).
  List<TomTodoLocated> liveEntries(String quest) => [
    for (final e in _index(quest).byId.values)
      if (e.sibling == TomTodoFileSibling.live) e,
  ];

  /// [member] as `<quest>/<id>`: a bare id is in [quest].
  static (String, String) qualify(String member, String quest) {
    final slash = member.indexOf('/');
    return slash < 0
        ? (quest, member)
        : (member.substring(0, slash), member.substring(slash + 1));
  }

  /// Resolves `<quest>/<id>` to its record: a pointer to the record it names,
  /// a rename stub to the new id (`refStale`). A pointer to a pointer
  /// (`refToRef`) resolves to nothing; a record in a `-deleted` file
  /// resolves, reported `refDeleted`.
  TomTodoResolution resolve(String quest, String id) {
    final asked = '$quest/$id';
    final chain = [asked];
    final findings = <TomTodoFinding>[];
    final entry = find(quest, id);
    if (entry == null) {
      findings.add(
        TomTodoFinding(TomTodoFindingCode.refMissing, asked, 'no such todo'),
      );
      return TomTodoResolution(asked, null, null, chain, findings);
    }
    var current = entry;
    if (entry.item.isPointer) {
      final (tq, tid) = qualify(entry.item.ref!, quest);
      chain.add('$tq/$tid');
      final target = find(tq, tid);
      if (target == null) {
        findings.add(
          TomTodoFinding(
            TomTodoFindingCode.refMissing,
            asked,
            'the record ${entry.item.ref} does not exist',
            chain: List.of(chain),
          ),
        );
        return TomTodoResolution(asked, entry, null, chain, findings);
      }
      if (target.item.isPointer) {
        findings.add(
          TomTodoFinding(
            TomTodoFindingCode.refToRef,
            asked,
            'points to ${target.ref}, itself a pointer to ${target.item.ref}: a pointer names a record',
            chain: [...chain, target.item.ref!],
          ),
        );
        return TomTodoResolution(asked, entry, null, chain, findings);
      }
      current = target;
    }
    final seen = <String>{current.ref};
    while (current.sibling == TomTodoFileSibling.deleted) {
      final next = _stubTarget(current);
      if (next == null) break;
      final ref = '${current.quest}/$next';
      chain.add(ref);
      if (!seen.add(ref)) {
        findings.add(
          TomTodoFinding(
            TomTodoFindingCode.refCycle,
            asked,
            'rename stubs lead in a circle: ${chain.join(' → ')}',
            chain: List.of(chain),
          ),
        );
        return TomTodoResolution(asked, entry, null, chain, findings);
      }
      findings.add(
        TomTodoFinding(
          TomTodoFindingCode.refStale,
          asked,
          '${current.ref} was renamed to $next',
          chain: List.of(chain),
        ),
      );
      final target = find(current.quest, next);
      if (target == null) {
        findings.add(
          TomTodoFinding(
            TomTodoFindingCode.refMissing,
            asked,
            'the renamed todo $ref does not exist',
            chain: List.of(chain),
          ),
        );
        return TomTodoResolution(asked, entry, null, chain, findings);
      }
      current = target;
    }
    if (current.sibling == TomTodoFileSibling.deleted) {
      findings.add(
        TomTodoFinding(
          TomTodoFindingCode.refDeleted,
          asked,
          '${current.ref} is deleted (${current.fileName})',
          chain: List.of(chain),
        ),
      );
    }
    return TomTodoResolution(asked, entry, current, chain, findings);
  }

  /// The new id a rename stub names, or null when [located] is no stub.
  static String? _stubTarget(TomTodoLocated located) {
    final item = located.item;
    if (item.status != TomTodoStatus.cancelled) return null;
    final m = _stubTitle.firstMatch(item.headline);
    return m != null && m.group(1) == item.id ? m.group(2) : null;
  }

  /// [quest]/[id] with its members, resolved recursively: a group's members
  /// from its record's `comprised_of`, any of them possibly a pointer or a
  /// group. A member leading back to a group on the chain is reported
  /// `refCycle`, naming the chain, and not expanded again.
  TomTodoTree members(String quest, String id) {
    final findings = <TomTodoFinding>[];
    TomTodoMember expand(TomTodoResolution res, List<String> stack) {
      findings.addAll(res.findings);
      final record = res.record;
      if (record == null || !record.item.hasMembers) {
        return TomTodoMember(res, const []);
      }
      if (stack.contains(record.ref)) {
        final chain = [...stack.sublist(stack.indexOf(record.ref)), record.ref];
        findings.add(
          TomTodoFinding(
            TomTodoFindingCode.refCycle,
            record.ref,
            'groups and pointers lead back: ${chain.join(' → ')}',
            chain: chain,
          ),
        );
        return TomTodoMember(res, const []);
      }
      final next = [...stack, record.ref];
      return TomTodoMember(res, [
        for (final m in record.item.comprisedOf)
          expand(_resolveRef(qualify(m, record.quest)), next),
      ]);
    }

    return TomTodoTree(expand(resolve(quest, id), const []), findings);
  }

  TomTodoResolution _resolveRef((String, String) ref) =>
      resolve(ref.$1, ref.$2);

  /// The release todos [quest]/[id] belongs to — derived, never stored: a
  /// member of a release todo belongs to it, and so does a member of one of
  /// its release phase todos. Answered for the record a pointer names.
  List<TomTodoLocated> releasesOf(String quest, String id) {
    final record = resolve(quest, id).record;
    if (record == null) return const [];
    return List.of(_releases()[record.ref] ?? const []);
  }

  Map<String, List<TomTodoLocated>> _releases() {
    if (_releaseIndex != null) return _releaseIndex!;
    final index = <String, List<TomTodoLocated>>{};
    void add(String member, TomTodoLocated release) {
      final list = index.putIfAbsent(member, () => []);
      if (!list.any((r) => r.ref == release.ref)) list.add(release);
    }

    for (final quest in source.quests()) {
      for (final release in liveEntries(quest)) {
        if (release.item.workflow?.groupKind != TomTodoGroupKind.release) {
          continue;
        }
        for (final m in release.item.comprisedOf) {
          final r = _resolveRef(qualify(m, release.quest)).record;
          if (r == null) continue;
          add(r.ref, release);
          if (r.item.workflow?.groupKind != TomTodoGroupKind.releasePhase) {
            continue;
          }
          for (final pm in r.item.comprisedOf) {
            final pr = _resolveRef(qualify(pm, r.quest)).record;
            if (pr != null) add(pr.ref, release);
          }
        }
      }
    }
    return _releaseIndex = index;
  }

  /// The rules that span todos and files, over [quests] (default: every
  /// quest of the source):
  ///
  /// - entries the model refuses (`invalidEntry`);
  /// - every live pointer resolves to a live or archived record
  ///   (`refMissing`, `refDeleted`, `refStale`, `refToRef`);
  /// - no cycle through groups and pointers (`refCycle`);
  /// - a release todo is a member of no group (`releaseInGroup`), and a
  ///   release has exactly one (`releaseDuplicate`);
  /// - a release phase todo is a member of exactly one release todo and of
  ///   no other group (`releasePhaseMembership`);
  /// - a group belongs to at most one release todo, directly or through a
  ///   release phase todo (`groupInTwoReleases`);
  /// - in a group with `phases`, a member depends only on members of
  ///   earlier phases (`phaseDependency`).
  List<TomTodoFinding> check({Iterable<String>? quests}) {
    final scope = (quests ?? source.quests()).toList();
    final findings = <TomTodoFinding>[];
    final cycles = <String>{};
    final groupsOf = <String, List<TomTodoLocated>>{};
    final releases = <String, List<TomTodoLocated>>{};

    for (final quest in scope) {
      findings.addAll(_index(quest).errors);
      for (final e in liveEntries(quest)) {
        if (e.item.isPointer) {
          findings.addAll(resolve(quest, e.item.id).findings);
          continue;
        }
        final wf = e.item.workflow;
        if (wf?.groupKind == TomTodoGroupKind.release && wf?.release != null) {
          releases.putIfAbsent(wf!.release!, () => []).add(e);
        }
        if (!e.item.hasMembers) continue;
        for (final f in members(quest, e.item.id).findings) {
          if (f.code == TomTodoFindingCode.refCycle &&
              cycles.add(([...f.chain]..sort()).join(','))) {
            findings.add(f);
          }
        }
        for (final m in e.item.comprisedOf) {
          final r = _resolveRef(qualify(m, quest)).record;
          if (r != null) groupsOf.putIfAbsent(r.ref, () => []).add(e);
        }
        _checkPhases(e, findings);
      }
    }

    for (final MapEntry(key: release, value: todos) in releases.entries) {
      if (todos.length > 1) {
        for (final t in todos) {
          findings.add(
            TomTodoFinding(
              TomTodoFindingCode.releaseDuplicate,
              t.ref,
              'the release $release has ${todos.length} release todos: ${todos.join(', ')}',
            ),
          );
        }
      }
    }

    for (final quest in scope) {
      for (final e in liveEntries(quest)) {
        if (e.item.isPointer) continue;
        final kind = e.item.workflow?.groupKind;
        final holders = groupsOf[e.ref] ?? const [];
        if (kind == TomTodoGroupKind.release && holders.isNotEmpty) {
          findings.add(
            TomTodoFinding(
              TomTodoFindingCode.releaseInGroup,
              e.ref,
              'a release todo is a member of no group; it is in ${holders.join(', ')}',
            ),
          );
        }
        if (kind == TomTodoGroupKind.releasePhase &&
            (holders.length != 1 ||
                holders.single.item.workflow?.groupKind !=
                    TomTodoGroupKind.release)) {
          findings.add(
            TomTodoFinding(
              TomTodoFindingCode.releasePhaseMembership,
              e.ref,
              'a release phase todo is a member of exactly one release todo and of no other group; it is in ${holders.isEmpty ? 'none' : holders.join(', ')}',
            ),
          );
        }
        if (e.item.hasMembers) {
          final of = releasesOf(quest, e.item.id);
          if (of.length > 1) {
            findings.add(
              TomTodoFinding(
                TomTodoFindingCode.groupInTwoReleases,
                e.ref,
                'a group belongs to at most one release todo; it belongs to ${of.join(', ')}',
              ),
            );
          }
        }
      }
    }
    return findings;
  }

  void _checkPhases(TomTodoLocated group, List<TomTodoFinding> findings) {
    final phases = group.item.workflow?.phases ?? const [];
    if (phases.isEmpty) return;
    final phaseOf = <String, int>{};
    final recordOf = <String, TomTodoLocated>{};
    for (var k = 0; k < phases.length; k++) {
      for (final m in phases[k]) {
        final r = _resolveRef(qualify(m, group.quest)).record;
        if (r == null) continue;
        phaseOf[r.ref] = k;
        recordOf[m] = r;
      }
    }
    for (var k = 0; k < phases.length; k++) {
      for (final m in phases[k]) {
        final r = recordOf[m];
        if (r == null) continue;
        for (final d in r.item.dependencies) {
          final dr = _resolveRef(qualify(d, r.quest)).record;
          final dk = dr == null ? null : phaseOf[dr.ref];
          if (dk != null && dk >= k) {
            findings.add(
              TomTodoFinding(
                TomTodoFindingCode.phaseDependency,
                group.ref,
                '${r.ref} (phase ${k + 1}) depends on ${dr!.ref} (phase ${dk + 1}): a dependency points only to members of earlier phases',
              ),
            );
          }
        }
      }
    }
  }
}

class _QuestIndex {
  final Map<String, TomTodoLocated> byId = {};
  final List<TomTodoFinding> errors = [];
}
