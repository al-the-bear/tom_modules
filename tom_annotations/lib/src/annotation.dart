/// The anchored todo and the vocabulary every annotation backend shares
/// (D11 §1.3, §3).
///
/// A collaboration todo is the item verbatim: its provenance (`author`,
/// `edited_by`, `created`, `updated`) is the item's own, so it is the same
/// `TomItem` wherever it is stored, and only the block it points at is the
/// annotation's.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

import 'collaboration_container.dart';
import 'internal.dart';

/// Canonical annotation timestamp form: UTC, second precision.
///
/// Identical to the D9 appointment time form on purpose — a collaboration file
/// holds both, and two timestamp spellings in one document would be a
/// round-trip hazard for no gain.
String tomEncodeAnnotationTime(DateTime value) {
  final u = value.toUtc();
  String p2(int v) => v.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}-${p2(u.month)}-${p2(u.day)}'
      'T${p2(u.hour)}:${p2(u.minute)}:${p2(u.second)}Z';
}

final RegExp _instantRe = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$');

/// Parses a stored annotation timestamp, rejecting any other spelling.
///
/// Strict rather than lenient: a timestamp this module did not write means the
/// file was produced by something that does not share this contract, and
/// accepting it silently would let a non-canonical value survive a save and
/// break the byte-identical determinism the codec promises.
DateTime tomDecodeAnnotationTime(Object value, String field) {
  final text = value.toString();
  if (!_instantRe.hasMatch(text)) {
    throw FormatException(
      'Annotation "$field" must be "yyyy-MM-ddTHH:mm:ssZ": "$text"',
    );
  }
  return DateTime.parse(text);
}

/// Truncates to the second, so a value handed in from `DateTime.now()`
/// round-trips through [tomEncodeAnnotationTime] unchanged.
DateTime tomCanonicalAnnotationTime(DateTime value) {
  final u = value.toUtc();
  return DateTime.utc(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// A todo anchored on a section (D11 §1.3): the item exactly as
/// `tom_todo_model` holds it, plus the block it points at.
///
/// The item carries its own provenance — `author` (who raised it), `edited_by`
/// (who edited it last), `created` and `updated` — so a collaboration todo is
/// the same `TomItem` a todo file or a document holds, and the item index
/// reads it without an adapter. Only [blockId] is the annotation's: which
/// block of the section the todo is about (D2 §4.1), as a comment and an
/// appointment carry it too.
///
/// D11 §1.3 makes `created` and `author` required: the constructor refuses an
/// item without them, and it keeps `created` and `updated` to the second in
/// UTC, so a stamp taken from `DateTime.now()` writes and reads back
/// unchanged.
class TomAnnotatedTodo {
  TomAnnotatedTodo({required TomItem item, this.blockId})
    : item = _canonical(item);

  /// The todo, its provenance included.
  final TomItem item;

  /// Block-level anchor (D2 §4.1); null = section-level. Opaque to the store.
  final String? blockId;

  static TomItem _canonical(TomItem item) {
    final created = item.created;
    if (created == null || item.author == null) {
      throw ArgumentError.value(
        item.id,
        'item',
        'A collaboration todo needs "created" and "author" (D11 §1.3)',
      );
    }
    final copy = item.copy()..created = tomCanonicalAnnotationTime(created);
    final updated = item.updated;
    if (updated != null) copy.updated = tomCanonicalAnnotationTime(updated);
    return copy;
  }

  /// The item's id — the annotation's identity and its update/remove key.
  String get id => item.id;

  /// The timestamp merge compares on (D11 §7.2): the item's `updated`, or its
  /// `created` when it was never edited.
  DateTime get mergeStamp => item.updated ?? item.created!;

  /// The same anchor holding [replacement]. Its `author` and `created` are
  /// taken from this todo: who raised a todo and when do not change on an
  /// edit (D11 §8.1 rule 7).
  TomAnnotatedTodo withItem(TomItem replacement) => TomAnnotatedTodo(
    item: replacement.copy()
      ..author = item.author
      ..created = item.created,
    blockId: blockId,
  );

  /// The same todo marked as edited at [at] by [editor]: the item's
  /// `updated` and `edited_by`. A null [editor] clears `edited_by` rather
  /// than keeping it — keeping it would credit this edit to whoever made the
  /// last one, a wrong name rather than a missing one.
  TomAnnotatedTodo editedAt(DateTime at, {required String? editor}) =>
      TomAnnotatedTodo(
        item: item.copy()
          ..updated = at
          ..editedBy = editor,
        blockId: blockId,
      );

  /// The same todo anchored at [blockId] — null for section level.
  TomAnnotatedTodo anchoredAt(String? blockId) =>
      TomAnnotatedTodo(item: item, blockId: blockId);

  /// The item in the todo-file form (`TomItem.toMap`), then `blockId`.
  Map<String, Object?> toMap() => {
    ...item.toMap(),
    if (blockId != null) 'blockId': blockId,
  };

  /// Reads an entry [toMap] wrote. A key `TomItem.fromMap` does not know is a
  /// format error, as it is in a todo file; so is an item without `created`
  /// or `author`.
  static TomAnnotatedTodo fromMap(Map<dynamic, dynamic> map) {
    final blockId = map['blockId'];
    if (blockId != null && blockId is! String) {
      throw FormatException(
        'Collaboration todo has a non-string "blockId": $map',
      );
    }
    final item = TomItem.fromMap({
      for (final entry in map.entries)
        if (entry.key != 'blockId') entry.key: entry.value,
    });
    if (item.created == null || item.author == null) {
      throw FormatException(
        'Collaboration todo "${item.id}" needs "created" and "author": $map',
      );
    }
    return TomAnnotatedTodo(item: item, blockId: blockId as String?);
  }

  /// D11 §1.5 order within a bucket: **`id` alone**. A sidecar todo has no
  /// thread and no file-level display order — its ordering is decided by the
  /// index or the board that presents it (D8 §3.3) — so `id` is the whole
  /// requirement, being total, stable and already unique.
  static List<TomAnnotatedTodo> sorted(Iterable<TomAnnotatedTodo> todos) {
    final list = List.of(todos);
    list.sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  @override
  bool operator ==(Object other) =>
      other is TomAnnotatedTodo &&
      other.item == item &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(item, blockId);

  @override
  String toString() => 'TomAnnotatedTodo(${item.id} by ${item.author})';
}

/// The three annotation kinds a bucket holds (D11 §1.1).
enum TomAnnotationKind { comment, todo, appointment }

/// What happened to one annotation.
enum TomAnnotationChangeKind { added, updated, removed }

/// One annotation mutation, as `TomAnnotationStore.changes` reports it.
///
/// It carries identity, never content: a consumer that wants the new value
/// reads it back through `annotationsFor`, which keeps one source of truth for
/// the current state and stops an event from going stale in a queue.
class TomAnnotationChange {
  final String anchor;
  final TomAnnotationKind kind;
  final TomAnnotationChangeKind change;

  /// The annotation's id within its bucket.
  final String id;

  const TomAnnotationChange({
    required this.anchor,
    required this.kind,
    required this.change,
    required this.id,
  });

  @override
  bool operator ==(Object other) =>
      other is TomAnnotationChange &&
      other.anchor == anchor &&
      other.kind == kind &&
      other.change == change &&
      other.id == id;

  @override
  int get hashCode => Object.hash(anchor, kind, change, id);

  @override
  String toString() =>
      'TomAnnotationChange(${change.name} ${kind.name} $id on $anchor)';
}

/// The folder (or repository path) one annotation store serves.
///
/// Deliberately **does not name the backend**: D11 §5 makes the choice a
/// property of the storage location, and a consumer that could read it off the
/// scope would eventually branch on it.
class TomAnnotationScope {
  /// The folder locator — a local directory path, or a `github:` or `git:`
  /// locator naming the repository folder the documents live in.
  final String folder;

  /// The names the folder's collaboration files, journals and issues are
  /// written under — the host's, never the module's.
  final TomCollaborationNames names;

  const TomAnnotationScope(this.folder, {required this.names});

  /// The scope serving the file at [documentLocator] (D11 §4.1).
  ///
  /// One rule covers all four container shapes, because in every one of them
  /// the *document* is the last path segment: a `.webwork.kdbx` / `.webwork.zip`
  /// file, and equally a `.webwork/` bundle **directory** — the directory is not
  /// the folder the store serves, it *is* the document, and its siblings live
  /// beside it.
  ///
  /// A trailing separator is therefore stripped before the segment is dropped;
  /// otherwise `…/handbook.webwork/` would scope to itself and a bundle would
  /// never share a store with the plain files next to it.
  ///
  /// A `git:` locator is cut inside its repository path, never inside its URL:
  /// a document at the root of `git:<url>::doc` is in the folder `git:<url>::`.
  ///
  /// A Windows path (`C:\…`, `C:/…`, `\\server\share\…`) is cut at its last
  /// `\` or `/`, both being separators there; every other locator at its last
  /// `/` alone. Cut at `/` only, a Windows document had no separator, and every
  /// folder on the machine shared the one scope `.`.
  factory TomAnnotationScope.forDocument(
    String documentLocator, {
    required TomCollaborationNames names,
  }) {
    final windows = _windowsPath.hasMatch(documentLocator);
    bool separatorAt(String s, int i) =>
        s[i] == '/' || (windows && s[i] == r'\');
    var locator = documentLocator;
    while (locator.length > 1 &&
        separatorAt(locator, locator.length - 1) &&
        !(windows && locator.length == 3 && locator[1] == ':')) {
      locator = locator.substring(0, locator.length - 1);
    }
    final git = gitLocatorParts(locator);
    if (git != null) {
      final cut = git.path.lastIndexOf('/');
      return TomAnnotationScope(
        '${git.repository}::${cut < 0 ? '' : git.path.substring(0, cut)}',
        names: names,
      );
    }
    var cut = locator.lastIndexOf('/');
    if (windows) {
      final backslash = locator.lastIndexOf(r'\');
      if (backslash > cut) cut = backslash;
    }
    // No separator at all: a bare filename in the working directory, whose
    // folder is that directory. '.' keeps it a valid key rather than ''.
    if (cut < 0) return TomAnnotationScope('.', names: names);
    // A root-relative document keeps the root itself as its folder.
    if (cut == 0)
      return TomAnnotationScope(locator.substring(0, 1), names: names);
    // A document at a drive's root keeps the drive root (`C:\`), not `C:`,
    // which names the drive's current directory.
    if (windows && cut == 2 && locator[1] == ':') {
      return TomAnnotationScope(locator.substring(0, 3), names: names);
    }
    return TomAnnotationScope(locator.substring(0, cut), names: names);
  }

  /// A Windows path: a drive letter and a separator, or a UNC `\\` prefix.
  static final _windowsPath = RegExp(r'^([A-Za-z]:[\\/]|\\\\)');

  @override
  bool operator ==(Object other) =>
      other is TomAnnotationScope &&
      other.folder == folder &&
      other.names == names;

  @override
  int get hashCode => Object.hash(folder, names);

  @override
  String toString() => 'TomAnnotationScope($folder)';
}
