import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_basics/utilities.dart';
import 'package:yaml/yaml.dart' as yaml;

import 'annotation.dart';
import 'internal.dart';
import 'comment.dart';

/// The D11 §1.1 collaboration content: section-anchored annotations shared by
/// **all documents in a folder**, keyed by the stable section UUID.
///
/// This models the *content* of the folder's one collaboration file
/// (`collaboration.<namespace>.yaml` / `.kdbx`); the container wiring reuses the
/// bundle/KDBX stores, and the GitHub-Issues backend (D11 §6) produces the same
/// shape from a different transport. Buckets are keyed by section UUID
/// **only** — never by document — so a bucket resolves across every document in
/// the folder regardless of that document's own storage format.
///
/// Anchored **todos are items verbatim** (D11 §1.3): the `TomItem` in the
/// todo-file form, its provenance its own, plus the block it points at — a
/// todo is the same item wherever it is stored, which is what lets the item
/// index read every store with one field set.
class TomCollaboration {
  static const String formatVersion = '1';

  /// Annotation buckets keyed by section UUID.
  final Map<String, TomAnchorAnnotations> buckets;

  TomCollaboration({Map<String, TomAnchorAnnotations>? buckets})
    : buckets = buckets ?? {};

  /// The bucket for [anchor], created on first use.
  TomAnchorAnnotations bucketFor(String anchor) =>
      buckets.putIfAbsent(anchor, TomAnchorAnnotations.new);

  /// Drops buckets that hold nothing — the in-memory counterpart of the codec
  /// rule that empty buckets are absent from the serialized form. Called after
  /// a removal so `allAnchors()` does not hand consumers phantom sections.
  void pruneEmpty() => buckets.removeWhere((_, bucket) => bucket.isEmpty);

  /// A deep copy — the merge base and the "ours" side must not alias.
  TomCollaboration copy() => TomCollaboration(
    buckets: {
      for (final entry in buckets.entries) entry.key: entry.value.copy(),
    },
  );
}

/// The three annotation kinds anchored on one section (D11 §1.1).
class TomAnchorAnnotations {
  final List<TomComment> comments;
  final List<TomAnnotatedTodo> todos;
  final List<CalendarAppointment> appointments;

  TomAnchorAnnotations({
    List<TomComment>? comments,
    List<TomAnnotatedTodo>? todos,
    List<CalendarAppointment>? appointments,
  }) : comments = comments ?? [],
       todos = todos ?? [],
       appointments = appointments ?? [];

  bool get isEmpty => comments.isEmpty && todos.isEmpty && appointments.isEmpty;

  bool get isNotEmpty => !isEmpty;

  TomAnchorAnnotations copy() => TomAnchorAnnotations(
    comments: List.of(comments),
    todos: List.of(todos),
    appointments: List.of(appointments),
  );

  /// An unmodifiable view — what [TomAnnotationStore.annotationsFor] hands
  /// out, so a consumer cannot mutate the store's state behind its back and
  /// skip the change event.
  TomAnchorAnnotations get readOnly => TomAnchorAnnotations(
    comments: List.unmodifiable(comments),
    todos: List.unmodifiable(todos),
    appointments: List.unmodifiable(appointments),
  );

  /// The bucket's own map, in the D11 §1.5 order. Reused verbatim by the KDBX
  /// per-bucket entry form (D11 §2.2) and by the GitHub fenced block
  /// (D11 §6.2), which is why it is a bucket method and not inlined in the
  /// codec.
  Map<String, Object?> toMap() => {
    if (comments.isNotEmpty)
      'comments': [for (final c in TomComment.sorted(comments)) c.toMap()],
    if (todos.isNotEmpty)
      'todos': [for (final t in TomAnnotatedTodo.sorted(todos)) t.toMap()],
    if (appointments.isNotEmpty)
      'appointments': [
        for (final a in sortedAppointments(appointments)) a.toMap(),
      ],
  };

  static TomAnchorAnnotations fromMap(Map<dynamic, dynamic> map) {
    final rawComments = map['comments'];
    final rawTodos = map['todos'];
    final rawAppointments = map['appointments'];
    return TomAnchorAnnotations(
      comments: [
        if (rawComments is List)
          for (final item in rawComments)
            TomComment.fromMap(item as Map<dynamic, dynamic>),
      ],
      todos: [
        if (rawTodos is List)
          for (final item in rawTodos)
            TomAnnotatedTodo.fromMap(item as Map<dynamic, dynamic>),
      ],
      appointments: [
        if (rawAppointments is List)
          for (final item in rawAppointments)
            CalendarAppointment.fromMap(item as Map<dynamic, dynamic>),
      ],
    );
  }
}

/// Deterministic YAML codec for the collaboration content (D11 §1.5).
///
/// Sections are sorted by UUID, comments by `(created, id)`, todos by `id`, and
/// appointments by `(start, id)`, so every save yields byte-identical output —
/// the same determinism contract the bundle store relies on for history
/// snapshots.
///
/// Anchored todos are sorted rather than kept in stored order (the opposite of
/// C3 items): a sidecar is appended to by several authors and merged per
/// section, so a canonical order is what makes two hosts' files converge.
/// There is no display order to preserve — the anchor is the section, not a
/// position in a list. Comments sort chronologically because a comment list
/// *is* a thread and reads in that order.
class TomCollaborationCodec {
  const TomCollaborationCodec();

  String encode(TomCollaboration collaboration) {
    final anchors = collaboration.buckets.keys.toList()..sort();
    final anchorsMap = <String, Object?>{};
    for (final id in anchors) {
      final bucket = collaboration.buckets[id]!;
      if (bucket.isEmpty) continue;
      anchorsMap[id] = bucket.toMap();
    }
    return tomEmitYamlDocument({
      'collaboration': {
        'version': TomCollaboration.formatVersion,
        'sections': anchorsMap,
      },
    });
  }

  /// One bucket's YAML fragment — what a KDBX entry holds
  /// (D11 §2.2), and what D11 §6.2's fenced block carries.
  ///
  /// Deliberately **not** `tomEmitCanonicalFragment`: that sorts keys, which would
  /// give `appointments, comments, todos` and break the D11 §1.5 field order.
  /// The order comes from [TomAnchorAnnotations.toMap], so a bucket's bytes
  /// here are the same bytes the plaintext sidecar writes under that section's
  /// key — which is what makes the yaml↔kdbx conversion a re-container rather
  /// than a re-serialization.
  String encodeBucket(TomAnchorAnnotations bucket) =>
      tomEmitYamlDocument(bucket.toMap());

  /// The inverse of [encodeBucket]. An empty or blank fragment is an empty
  /// bucket — a bucket that states nothing and one that is absent must not
  /// decode differently.
  TomAnchorAnnotations decodeBucket(String fragment) {
    if (fragment.trim().isEmpty) return TomAnchorAnnotations();
    final doc = yaml.loadYaml(fragment);
    if (doc == null) return TomAnchorAnnotations();
    if (doc is! Map) {
      throw const FormatException('Collaboration bucket is not a YAML map');
    }
    return TomAnchorAnnotations.fromMap(doc);
  }

  TomCollaboration decode(String text) {
    final doc = yaml.loadYaml(text);
    if (doc is! Map) {
      throw const FormatException('Collaboration file is not a YAML map');
    }
    final root = doc['collaboration'];
    if (root is! Map) {
      throw const FormatException(
        'Collaboration file has no "collaboration" root',
      );
    }
    final anchorsNode = root['sections'];
    final buckets = <String, TomAnchorAnnotations>{};
    if (anchorsNode is Map) {
      for (final entry in anchorsNode.entries) {
        final bucket = entry.value;
        if (bucket is! Map) continue;
        buckets[entry.key.toString()] = TomAnchorAnnotations.fromMap(bucket);
      }
    }
    return TomCollaboration(buckets: buckets);
  }
}
