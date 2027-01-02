/// The D11 §2.1 sidecar annotation backend: one `collaboration.<namespace>.yaml`
/// per folder, shared by every document in it.
library;

import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:meta/meta.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'annotation.dart';
import 'collaboration.dart';
import 'annotation_merge.dart';
import 'annotation_store.dart';
import 'collaboration_container.dart';

/// `TomAnnotationStore` over the folder's plaintext collaboration file.
///
/// The folder is reached through [TomBundleMedium] — the same keyed file
/// abstraction the bundle store and the GitHub document storage already use —
/// so a sidecar works unchanged over a real directory, an in-memory folder, or
/// a remote one, and needs no filesystem knowledge of its own.
final class TomSidecarAnnotationStore extends TomAnnotationStoreBase {
  static const _codec = TomCollaborationCodec();

  final TomBundleMedium medium;

  @override
  final TomAnnotationScope scope;

  /// Clock for `.history/` stamps; injectable so a test can assert the exact
  /// snapshot path rather than glob for it.
  final DateTime Function() clock;

  /// The content as last read from (or written to) the file — the **merge
  /// ancestor**. Without it a concurrent edit by another process could only be
  /// detected, not merged: every item the other process added would look like
  /// one we deleted.
  TomCollaboration _base = TomCollaboration();
  String? _baseText;

  /// How many save snapshots `.history/collaboration/` keeps (D11 §2.1).
  final int historyDepth;

  /// Whether the file as this store first replaced it is in history already.
  ///
  /// History keeps the file as it stood **before a session's edits**, and
  /// every version somebody else wrote. It does not keep a copy per edit: a
  /// panel flushes on every annotation, and the file is copied whole, so a
  /// copy per write is a copy of the folder's annotations per comment.
  bool _sessionSnapshotted = false;

  /// Conflicts auto-resolved by the last [flush] (D11 §7.2). Surfaced rather
  /// than logged: the shell renders them in the section-scoped three-way merge
  /// view, and a silent auto-resolution is exactly the data loss the merge
  /// exists to prevent.
  final List<TomAnnotationConflict> conflicts = [];

  TomSidecarAnnotationStore({
    required this.medium,
    required this.scope,
    DateTime Function()? clock,
    this.historyDepth = tomHistoryDepth,
    super.pendingJournal,
  }) : clock = clock ?? (() => DateTime.now().toUtc());

  /// Whether this folder already holds a plaintext sidecar.
  Future<bool> get exists => medium.exists(scope.names.yaml);

  @override
  @protected
  Future<void> loadAll() async {
    final text = await exists
        ? await medium.readString(scope.names.yaml)
        : null;
    _baseText = text;
    _base = text == null ? TomCollaboration() : _codec.decode(text);
    state.buckets
      ..clear()
      ..addAll(_base.copy().buckets);
  }

  /// Writes the whole file. [sections] is ignored: the sidecar is one document
  /// with no addressable parts, so a partial write is not a thing it can do.
  ///
  /// Before writing it re-reads the file. If another process changed it since
  /// we loaded, the two versions are merged per `(section, kind, id)` rather
  /// than overwritten — the concurrency guarantee of D11 §7.2, and the reason
  /// [_base] is kept at all.
  @override
  @protected
  Future<void> persist(Set<String> anchors) async {
    conflicts.clear();
    final onDisk = await exists
        ? await medium.readString(scope.names.yaml)
        : null;

    final foreign = onDisk != _baseText;
    if (foreign) {
      final theirs = onDisk == null
          ? TomCollaboration()
          : _codec.decode(onDisk);
      final result = tomMergeAnnotations(state, theirs, base: _base);
      conflicts.addAll(result.conflicts);
      state.buckets
        ..clear()
        ..addAll(result.merged.buckets);
    }

    final text = _codec.encode(state);
    // What is replaced is kept when it is not in history yet: the file as
    // this session found it, and any version another writer left since.
    // What this store wrote itself a moment ago is neither.
    if (onDisk != null && onDisk != text && (foreign || !_sessionSnapshotted)) {
      await _snapshotHistory(onDisk);
      _sessionSnapshotted = true;
      await _pruneHistory();
    }
    await medium.writeString(scope.names.yaml, text);
    _baseText = text;
    _base = state.copy();
  }

  /// D11 §5 retirement: snapshot the file into `.history/collaboration/`, then
  /// delete it.
  ///
  /// Deleting rather than emptying, because D11 §4.1 discovery asks whether the
  /// file *exists*: an emptied sidecar would still claim the folder, and a
  /// folder that claims two backends is the one state D11 §5 forbids.
  /// Snapshotting first is what makes the deletion safe — the content lands in
  /// exactly the place the sidecar's own version history already lives, so
  /// recovering a mis-targeted migration is reading a file, not restoring a
  /// backup.
  ///
  /// Retiring a folder that has no sidecar is a no-op, not an error: that is
  /// the state retirement is trying to reach.
  @override
  @protected
  Future<void> retireSource() async {
    if (!await exists) return;
    await _snapshotHistory(
      await medium.readString(scope.names.yaml),
      retired: true,
    );
    await medium.delete(scope.names.yaml);
    _baseText = null;
    _base = TomCollaboration();
  }

  Future<void> _snapshotHistory(String previous, {bool retired = false}) async {
    final stamp = tomHistoryStamp(clock());
    final suffix =
        '${retired ? TomCollaborationNames.retiredMarker : ''}${scope.names.yamlExtension}';
    var path = '${TomCollaborationNames.historyDir}/$stamp$suffix';
    var counter = 1;
    while (await medium.exists(path)) {
      path =
          '${TomCollaborationNames.historyDir}/'
          '${stamp}_$counter$suffix';
      counter++;
    }
    await medium.writeString(path, previous);
  }

  /// D11 §2.1's retention: the newest [historyDepth] save snapshots are kept.
  ///
  /// A retirement snapshot is never removed, and neither is a file of the
  /// other container form, which is a retirement snapshot too. The stamp is
  /// `YYYYMMDD'T'HHmmssSSS`, so the order of the names is the order of the
  /// saves.
  Future<void> _pruneHistory() async {
    if (historyDepth < 0) return;
    final saves = [
      for (final path in await medium.listFiles())
        if (path.startsWith('${TomCollaborationNames.historyDir}/') &&
            path.endsWith(scope.names.yamlExtension) &&
            !path.endsWith(
              '${TomCollaborationNames.retiredMarker}${scope.names.yamlExtension}',
            ))
          path,
    ]..sort();
    final surplus = saves.length - historyDepth;
    for (final path in saves.take(surplus < 0 ? 0 : surplus)) {
      await medium.delete(path);
    }
  }

  /// Prior versions of the sidecar, oldest first — the whole-file history
  /// D11 §2.1 specifies.
  Future<List<String>> historyFiles() async =>
      (await medium.listFiles())
          .where((f) => f.startsWith('${TomCollaborationNames.historyDir}/'))
          .toList()
        ..sort();
}
