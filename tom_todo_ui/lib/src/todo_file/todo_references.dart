/// Reference entries (pointers) of a todo file, resolved to their records.
///
/// A pointer `{id, ref: <quest>/<id>}` stands for a todo or group of another
/// quest; its record stays in the quest that filed it. The readers show the
/// record through `tom_todo_model`'s [TomTodoResolver], over the todo files
/// a host reads on demand ([TomTodoReferenceSource]): only the quests the
/// pointers name are read. A pointer is never edited as a todo of the file
/// that holds it.
library;

import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// Where the readers read other quests' todo files from, to resolve the
/// pointers of a file: the quests folder (`_ai/quests/`), as one host has
/// it.
abstract interface class TomTodoReferenceSource {
  /// The `*.todo.yaml` file names of [quest]'s folder (siblings included);
  /// empty when the quest has none or is unknown.
  Future<List<String>> todoFileNames(String quest);

  /// The text of [fileName] in [quest]'s folder, or null when it cannot be
  /// read.
  Future<String?> readTodoFile(String quest, String fileName);

  /// Opens the record [id] of [quest] in its own file, where the host can;
  /// null when it cannot (the readers then say where the record lives).
  void Function(String quest, String id)? get openRecord;
}

/// The pointers of one todo file, resolved: per pointer id its
/// [TomTodoResolution] (the record, or the findings that say why there is
/// none).
class TomTodoReferences {
  const TomTodoReferences(this.quest, this.resolutions);

  /// No pointers resolved: every pointer is shown unresolved.
  static const empty = TomTodoReferences(null, {});

  /// The quest the file belongs to, or null when it names none.
  final String? quest;

  final Map<String, TomTodoResolution> resolutions;

  /// The resolution of pointer [id], or null when it was not resolved.
  TomTodoResolution? of(String id) => resolutions[id];

  /// The pointers of [text] (a todo file named [fileName]) resolved through
  /// [source]: the file's quest (its `quest:` key, else its name's, else
  /// [fallbackQuest]) and the quests its pointers name are read, the file
  /// itself as [text] stands (unsaved edits included). A file without
  /// pointers reads nothing.
  static Future<TomTodoReferences> resolve(
    TomTodoReferenceSource source, {
    required String text,
    required String fileName,
    String? fallbackQuest,
  }) async {
    final TomTodoFile file;
    try {
      file = TomTodoFile.parse(text);
    } on TomTodoFileFormatException {
      return empty;
    }
    final pointers = [
      for (final item in file.items)
        if (item.isPointer) item,
    ];
    final quest =
        file.quest ?? TomTodoFileName.parse(fileName)?.quest ?? fallbackQuest;
    if (pointers.isEmpty || quest == null) {
      return TomTodoReferences(quest, const {});
    }
    final resolver = await _resolverFor(
      source,
      {
        quest,
        for (final p in pointers) TomTodoResolver.qualify(p.ref!, quest).$1,
      },
      // The file as it stands: a pointer just added is resolved too.
      overrides: {
        quest: {fileName: text},
      },
    );
    return TomTodoReferences(quest, {
      for (final p in pointers) p.id: resolver.resolve(quest, p.id),
    });
  }

  /// The pointers [pointers] (each with the quest of the file that holds
  /// it) resolved through [source], keyed `<quest>/<id>` — what a reader
  /// over many files (the aggregate) asks.
  static Future<Map<String, TomTodoResolution>> resolveAll(
    TomTodoReferenceSource source,
    List<(String quest, TomItem pointer)> pointers,
  ) async {
    if (pointers.isEmpty) return const {};
    final resolver = await _resolverFor(source, {
      for (final (quest, p) in pointers) ...[
        quest,
        TomTodoResolver.qualify(p.ref!, quest).$1,
      ],
    });
    return {
      for (final (quest, p) in pointers)
        '$quest/${p.id}': resolver.resolve(quest, p.id),
    };
  }

  /// A resolver over the todo files of [quests], read through [source], with
  /// [overrides] (quest → file name → text) standing for what is read.
  static Future<TomTodoResolver> _resolverFor(
    TomTodoReferenceSource source,
    Set<String> quests, {
    Map<String, Map<String, String>> overrides = const {},
  }) async {
    final files = <String, Map<String, String>>{};
    for (final q in quests) {
      final texts = files[q] = <String, String>{};
      for (final name in await source.todoFileNames(q)) {
        final read = await source.readTodoFile(q, name);
        if (read != null) texts[name] = read;
      }
      texts.addAll(overrides[q] ?? const {});
    }
    return TomTodoResolver(TomTodoMemorySource(files));
  }
}

/// The quests folder of a workspace (`_ai/quests/`) in a [TomFileSystem]:
/// each quest's todo files are `<questsFolder>/<quest>/*.todo.yaml`. A record
/// is opened through [open] with the path of the file that holds it (live
/// files first, then the archived and deleted siblings) — what the hosts of
/// the readers give.
class TomTodoQuestsFolderSource implements TomTodoReferenceSource {
  TomTodoQuestsFolderSource({
    required this.fileSystem,
    required this.questsFolder,
    this.open,
  });

  final TomFileSystem fileSystem;

  /// The quests folder, as [TomFileSystem.uriOf] takes a path.
  final String questsFolder;

  /// Opens todo `id` of the file at `path` (a path of [fileSystem]); null
  /// when the host cannot open it.
  final void Function(String path, String id)? open;

  /// The quests folder a todo file at [path] lies in
  /// (`…/_ai/quests/<quest>/<file>` → `…/_ai/quests`), or null when it lies
  /// in none.
  static String? questsFolderOf(String path) {
    const marker = '_ai/quests/';
    final at = path.lastIndexOf(marker);
    if (at < 0) return null;
    final rest = path.substring(at + marker.length);
    if (!rest.contains('/')) return null;
    return path.substring(0, at + marker.length - 1);
  }

  String _path(String quest, [String? fileName]) => fileName == null
      ? '$questsFolder/$quest'
      : '$questsFolder/$quest/$fileName';

  @override
  Future<List<String>> todoFileNames(String quest) async {
    try {
      return [
        for (final e in await fileSystem.list(fileSystem.uriOf(_path(quest))))
          if (!e.isDirectory && e.name.endsWith('.todo.yaml')) e.name,
      ];
    } on Object {
      return const [];
    }
  }

  @override
  Future<String?> readTodoFile(String quest, String fileName) async {
    try {
      return await fileSystem.readText(
        fileSystem.uriOf(_path(quest, fileName)),
      );
    } on Object {
      return null;
    }
  }

  @override
  void Function(String quest, String id)? get openRecord {
    final open = this.open;
    if (open == null) return null;
    return (quest, id) async {
      final path = await recordFile(quest, id);
      if (path != null) open(path, id);
    };
  }

  /// The path of the file of [quest] that holds todo [id]: live files
  /// first, then the archived and deleted siblings; null when none does.
  Future<String?> recordFile(String quest, String id) async {
    int rank(String name) => switch (TomTodoFileName.parse(name)?.sibling) {
      TomTodoFileSibling.archived => 1,
      TomTodoFileSibling.deleted => 2,
      _ => 0,
    };
    final names = await todoFileNames(quest)
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    for (final name in names) {
      final text = await readTodoFile(quest, name);
      if (text == null) continue;
      try {
        if (TomTodoFile.parse(text).entryFor(id) != null) {
          return _path(quest, name);
        }
      } on TomTodoFileFormatException {
        // A file that is not a todo file holds no record.
      }
    }
    return null;
  }
}

/// A process's position as one line: each level of its stack as
/// `<process> › <phase> #<n> › <step> #<n> › <substep> #<n>`, the levels
/// joined by ` ⟩ `; a position the engine wrote as text as it stands.
String tomTodoProcessPosition(Object? position) {
  if (position == null) return '';
  if (position is! Map) return '$position';
  final levels = position['levels'];
  if (levels is! List) return '$position';
  String level(Object? l) {
    if (l is! Map) return '$l';
    String part(String key) {
      final name = l[key];
      if (name == null) return '';
      final n = l['${key}Iteration'];
      return n == null ? '$name' : '$name #$n';
    }

    return [
      '${l['process'] ?? ''}',
      part('phase'),
      part('step'),
      part('substep'),
    ].where((s) => s.isNotEmpty).join(' › ');
  }

  return levels.map(level).join(' ⟩ ');
}
