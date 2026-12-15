/// A folder's collaboration file as a sync unit: pull, merge, compare-and-swap
/// push, over either container form.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_sync/tom_core_sync.dart';

import 'package:tom_calendar_model/tom_calendar_model.dart';

import 'annotation.dart';
import 'annotation_merge.dart';
import 'annotation_store.dart';
import 'collaboration.dart';
import 'comment.dart';
import 'container_codec.dart';

/// A folder's collaboration sidecar (D11 §2.1) as a sync unit.
///
/// **The unit is the sidecar file, not the folder.** A folder locator would
/// make every document save in that folder move the sidecar's head, so the two
/// units would fight over one compare-and-swap and the sidecar would pull on
/// every unrelated document save. Addressing the file directly gives it the
/// independent revision the woneprp11 §9 amendment already established for
/// documents — a head is the object sha of a *path*, which is exactly what
/// makes many containers on one branch independent units.
///
/// The merge is [tomMergeAnnotations] — the existing D11 §7.2 per-`(section, kind,
/// id)` three-way, called and not reimplemented, for the same reason a
/// document unit calls its document merge.
///
/// **No `.history/` write on this path** — normative, D11 §2.1. The
/// medium-backed [TomSidecarAnnotationStore.persist] snapshots the replaced
/// file because a plain directory forgets; a synced sidecar is versioned by the
/// backend it syncs to — for the wave-1 GitHub tier the commit *is* the history
/// — and writing a second copy into the same container would put a growing pile
/// of snapshots into every push. The losing version is not dropped: it travels
/// on [TomAnnotationConflict.loser] into the same conflict queue the merge
/// view reads, which is a slot at the granularity of the item that lost, where
/// the whole-file snapshot is not.
///
/// **One writer per collaboration file** (D11 §9 criterion 17). A folder's
/// container is owned either by its store's own writer or by this unit, never
/// both: two writers over one file keep two independent merge ancestors, so
/// each would classify the other's writes against a stale base.
///
/// **Either §4.1 form.** The container's serialization is a
/// [TomCollaborationContainerCodec], so the plaintext and the encrypted
/// sidecar are the same unit with a different codec rather than two units —
/// which is what puts an encrypted folder on the D28 §4 scheduler at all. Its
/// store's internal compare-and-swap was previously the only thing converging
/// it, and a mechanism the scheduler cannot see never **pulls**: a remote
/// annotation arrived only when this device happened to write.
///
/// The locator is **derived from the codec's form**, never passed alongside it.
/// The two can therefore not disagree, which matters because a mismatch fails
/// late and unhelpfully — a YAML reader handed KDBX bytes reports a parse error
/// about a file the user believes is fine.
final class TomCollaborationSyncUnit implements TomSyncUnit {
  /// Attempt budget for a contended push: enough that a genuine two-writer
  /// race converges, few enough that a pathologically busy container surfaces
  /// as an error rather than an infinite loop.
  static const maxAttempts = 3;

  final TomAnnotationStoreBase annotations;

  /// How this folder's container serializes (D11 §2).
  final TomCollaborationContainerCodec container;

  @override
  final String locator;

  @override
  final TomStorage storage;

  @override
  String? head;

  /// The content the container held when we last read or wrote it — the merge
  /// ancestor. Without it every item the other side added would look like one
  /// we deleted.
  TomCollaboration _base = TomCollaboration();

  /// The **bytes** the container held at [_base], or null when it does not
  /// exist yet.
  ///
  /// Kept beside the decoded ancestor, not instead of it, because the two
  /// answer different questions: `_base` is what the merge classifies against,
  /// these are what the next encode writes onto. A form that keeps per-item
  /// history inside the container — the encrypted one does, one KDBX entry per
  /// bucket with its own history — loses all of it if encoded from state alone.
  Uint8List? _currentBytes;

  /// Synchronous, so the scheduler learns of local work in the turn it lands:
  /// a shell repaints in that turn, and a one-microtask lag paints `clean`
  /// over a container that already holds an unpushed write.
  final StreamController<void> _edits = StreamController<void>.broadcast(
    sync: true,
  );
  StreamSubscription<TomAnnotationChange>? _source;

  TomCollaborationSyncUnit({
    required this.annotations,
    required this.storage,
    required String folder,
    TomCollaborationContainerCodec container =
        const TomYamlCollaborationContainerCodec(),
    this.head,
    TomCollaboration? base,
    Uint8List? baseBytes,
  }) : container = container,
       locator = container.form.locatorIn(
         TomAnnotationScope(folder, names: annotations.scope.names),
       ),
       // A store that replayed mutations at its load read the container
       // first, and what it read is the ancestor of what it then applied.
       _base = base ?? annotations.takeReplayBase() ?? TomCollaboration(),
       _currentBytes = baseBytes {
    // No origin filter here, and none is needed: a sidecar change event is
    // *by construction* a human's write. The store emits only from `_touched`,
    // which every mutation goes through and which [pull]'s `adoptMerged`
    // deliberately does not — so the loop's own work never reaches this
    // stream, and the document unit's `merge`/`load` exclusion has no sidecar
    // counterpart to state.
    _source = annotations.changes.listen((_) {
      if (!_edits.isClosed) _edits.add(null);
    });
    // D11 §9 criterion 17: one container, one writer. From here the store
    // keeps its state, its dirty set and its change stream, and stops writing
    // the file — this unit commits it. Claimed by *existing* rather than by a
    // composition root remembering to say so, which is what makes the rule
    // impossible to half-apply.
    annotations.claimContainer(this);
  }

  @override
  Stream<void> get edits => _edits.stream;

  /// Dirty sections are the sidecar's unpushed work — the same signal
  /// [TomAnnotationStore.flush] acts on, read rather than acted on.
  @override
  bool get hasLocalChanges => annotations.hasPendingWrites;

  @override
  Future<List<TomSyncConflict>> pull(String remoteHead) async {
    final theirs = await _read();
    final result = tomMergeAnnotations(
      annotations.state,
      theirs.content,
      base: _base,
    );
    annotations.adoptMerged(result.merged);
    head = remoteHead;
    // The container holds `theirs`; the merged state is derived from it, so it
    // is the ancestor the next merge classifies against — and its bytes are
    // what the next encode writes onto.
    _base = theirs.content;
    _currentBytes = theirs.bytes;
    return result.conflicts;
  }

  @override
  Future<List<TomSyncConflict>> push() async {
    final conflicts = <TomAnnotationConflict>[];

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      // Read before the encode: a mutation made while the commit is in
      // flight is not in these bytes, and has to stay journalled.
      final carried = await annotations.journalledKeys();
      // The sections these bytes carry. A section dirtied while the commit is
      // in flight is not among them and stays dirty for the next cycle.
      final pushed = Set.of(annotations.dirtyAnchors);
      final bytes = await container.encode(
        annotations.state,
        current: _currentBytes,
      );
      try {
        head = await _commit(bytes);
        await annotations.completeJournalled(carried);
        _base = annotations.state.copy();
        // What we just published is what the next encode writes onto.
        _currentBytes = bytes;
        // What was dirty when the bytes were encoded has landed; anything
        // dirtied since has not.
        annotations.dirtyAnchors.removeAll(pushed);
        return List.unmodifiable(conflicts);
      } on TomCasConflictException {
        if (attempt == maxAttempts) {
          throw TomCasExhaustedException(
            locator,
            conflicts: List.unmodifiable(conflicts),
            attempts: attempt,
          );
        }
        await _converge(conflicts);
      }
    }
    throw StateError('unreachable: the retry loop always returns or throws');
  }

  /// Commits one attempt, separating "the container moved" from "the commit
  /// never arrived" — the same three-way split
  /// a document store makes, and for the same reasons: only a CAS loss is
  /// worth retrying, a quota refusal is reproducible from the working copy and
  /// so must not be journaled, and a dead transport must carry its changeset
  /// out so the engine can journal it.
  Future<String> _commit(Uint8List bytes) async {
    final changeset = TomChangeset.singleFile(bytes);
    try {
      return await storage.commit(
        locator,
        changeset,
        expectedHead: head,
        message: '${annotations.scope.names.namespace}: save annotations',
      );
    } on TomCasConflictException {
      rethrow;
    } on TomRateLimitException {
      rethrow;
    } catch (cause) {
      throw TomCommitFailedException(
        locator,
        changeset: changeset,
        baseHead: head,
        // The sidecar carries no save counter — it is one file with no
        // manifest — so the journal records the absence rather than inventing
        // a number that nothing reads back.
        version: 0,
        commitMessage: '${annotations.scope.names.namespace}: save annotations',
        cause: cause,
      );
    }
  }

  /// Writes the merge view's decision for one annotation item back into the
  /// store, so a sidecar conflict is resolved the same way a section conflict
  /// is: by editing the working copy and letting the next cycle publish it.
  ///
  /// [chosen] is one of [TomAnnotationConflict.ours] /
  /// [TomAnnotationConflict.theirs] — or null to accept the deletion. It is
  /// the serialized map rather than a typed annotation because that is what the
  /// conflict record carries (the three kinds share no supertype), and decoding
  /// it here keeps the one place that knows which kind maps to which model in
  /// core rather than in the view.
  ///
  /// Applied through the store's ordinary mutations, never by reaching into
  /// `state`: those are what mark the section dirty and emit the change event,
  /// which is in turn what re-dirties this unit and wakes the loop. A resolution
  /// that bypassed them would be a resolution the remote never hears about.
  Future<void> applyResolution(
    TomAnnotationConflict conflict,
    Map<String, Object?>? chosen,
  ) async {
    final anchor = conflict.anchor;
    final id = conflict.id;
    final bucket = annotations.annotationsFor(anchor);

    switch (conflict.kind) {
      case TomAnnotationKind.comment:
        final present = bucket.comments.any((c) => c.id == id);
        if (chosen == null) {
          if (present) await annotations.removeComment(anchor, id);
          return;
        }
        final value = TomComment.fromMap(chosen);
        await (present
            ? annotations.updateComment(anchor, value)
            : annotations.addComment(anchor, value));
      case TomAnnotationKind.todo:
        final present = bucket.todos.any((t) => t.id == id);
        if (chosen == null) {
          if (present) await annotations.removeTodo(anchor, id);
          return;
        }
        final value = TomAnnotatedTodo.fromMap(chosen);
        await (present
            ? annotations.updateTodo(anchor, value)
            : annotations.addTodo(anchor, value));
      case TomAnnotationKind.appointment:
        final present = bucket.appointments.any((a) => a.id == id);
        if (chosen == null) {
          if (present) await annotations.removeAppointment(anchor, id);
          return;
        }
        final value = CalendarAppointment.fromMap(chosen);
        await (present
            ? annotations.updateAppointment(anchor, value)
            : annotations.addAppointment(anchor, value));
    }
  }

  /// Re-reads the container and folds it in per `(section, kind, id)`.
  Future<void> _converge(List<TomAnnotationConflict> conflicts) async {
    // Same head-before-content ordering as the document store's converge, and
    // for the same reason: read the other way round, a save landing between the
    // two calls leaves us holding old content stamped with the new revision.
    final remoteHead = await storage.headOf(locator);
    final theirs = await _read();
    final result = tomMergeAnnotations(
      annotations.state,
      theirs.content,
      base: _base,
    );
    annotations.adoptMerged(result.merged);
    head = remoteHead;
    _base = theirs.content;
    _currentBytes = theirs.bytes;
    conflicts.addAll(result.conflicts);
  }

  /// The container's current content **and bytes**, or an empty collaboration
  /// when nothing is there yet — a folder with no collaboration file is the
  /// ordinary starting state, not an error.
  ///
  /// Both, because the caller needs both: the content is what the merge
  /// classifies against and the bytes are what the next encode writes onto. A
  /// null `bytes` therefore means "there is nothing to write onto", which is
  /// exactly what [TomCollaborationContainerCodec.encode] documents.
  Future<({TomCollaboration content, Uint8List? bytes})> _read() async {
    try {
      final bytes = await storage.readBytes(locator);
      if (bytes.isEmpty) return (content: TomCollaboration(), bytes: null);
      return (content: await container.decode(bytes), bytes: bytes);
    } on TomContainerNotFoundException {
      return (content: TomCollaboration(), bytes: null);
    }
  }

  @override
  Future<void> dispose() async {
    // Released before the stream teardown, so a store handed back to its own
    // persistence is never one whose unit is still half-alive. Conditional on
    // ownership inside the store: a sync controller's `trackUnit` disposes a
    // unit whose locator is already tracked, and that one never claimed
    // anything.
    annotations.releaseContainer(this);
    unawaited(_source?.cancel());
    _source = null;
    await _edits.close();
  }
}
