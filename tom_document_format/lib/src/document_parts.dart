import 'bundle_manifest.dart';
import 'errors.dart';
import 'fragment_codec.dart';
import 'ids.dart';

/// A document at the level of its **parts** (D1 §2): the root section's id
/// and one fragment per section, keyed by section id, with the document's
/// version. What the container holds besides — assets, preferences, warnings,
/// conflict records, history, entries of other applications — is kept by the
/// container's reader and writer, not carried here.
///
/// A part is the fragment's text as the container holds it, so a part that
/// is not changed is written back byte for byte.
class TomDocumentParts {
  TomDocumentParts({
    required this.rootId,
    required Map<String, String> fragments,
    this.version = 0,
    this.formatVersion = tomDocumentFormatVersion,
  }) : fragments = Map.unmodifiable(fragments) {
    if (!this.fragments.containsKey(rootId)) {
      throw TomDocumentFormatException(
        'root $rootId is not a key of sections — a document\'s root must be '
        'one of its sections',
      );
    }
  }

  /// The root section's id, canonical.
  final String rootId;

  /// Section id (canonical) → its fragment's text.
  final Map<String, String> fragments;

  /// The document's version as the container last stored it (D1 §5.1); a
  /// writer stores the next one.
  final int version;

  /// The format version the container declared.
  final String formatVersion;

  /// The fragment of section [id] as a plain mapping.
  Map<String, Object?> recordOf(
    String id, {
    TomFragmentCodec codec = const TomFragmentCodec(),
  }) {
    final text = fragments[tomDocumentCanonicalId(id)];
    if (text == null) {
      throw TomDocumentFormatException('no section $id', sectionId: id);
    }
    try {
      return codec.decodeMap(text);
    } on TomDocumentBlockScalarTabException {
      rethrow;
    } on TomDocumentFormatException catch (e) {
      throw TomDocumentFormatException(e.message, sectionId: id);
    }
  }

  /// These parts with [records] written over theirs (each canonical,
  /// [TomFragmentCodec.canonicalRecord]) and [removed] gone.
  TomDocumentParts withRecords(
    Iterable<Map<String, Object?>> records, {
    Iterable<String> removed = const [],
    TomFragmentCodec codec = const TomFragmentCodec(),
  }) {
    final next = {...fragments};
    for (final id in removed) {
      next.remove(tomDocumentCanonicalId(id));
    }
    for (final record in records) {
      final id = record['id'];
      if (id is! String || id.isEmpty) {
        throw const TomDocumentFormatException(
          'a record has no string "id" field',
        );
      }
      next[tomDocumentCanonicalId(id)] = codec.emit(
        codec.canonicalRecord(record),
      );
    }
    return TomDocumentParts(
      rootId: rootId,
      fragments: next,
      version: version,
      formatVersion: formatVersion,
    );
  }
}

/// A **single-section document** (D4 §2.1; the file of a content editor's
/// kind): its root is a container whose one child slot names a section of
/// the same document, and that section is no container. The section's
/// `body_type` names the kind.
///
/// Forge's adapters open the file of a kind through it; Webwork reads the
/// same files as whole documents.
class TomSingleSectionDocument {
  TomSingleSectionDocument._(this.parts, this.root, this.section);

  /// The document's parts.
  final TomDocumentParts parts;

  /// The root's record.
  final Map<String, Object?> root;

  /// The section's record.
  final Map<String, Object?> section;

  /// The single section of [parts], or null when the document is not a
  /// single-section document.
  static TomSingleSectionDocument? of(
    TomDocumentParts parts, {
    TomFragmentCodec codec = const TomFragmentCodec(),
  }) {
    final root = parts.recordOf(parts.rootId, codec: codec);
    if (root['body_type'] != null) return null;
    final children = root['children'];
    if (children is! List || children.length != 1) return null;
    final slot = children.single;
    final ref = slot is Map ? slot[r'$ref'] : null;
    if (ref is! String || !ref.startsWith('#')) return null;
    final id = tomDocumentCanonicalId(ref.substring(1));
    if (!parts.fragments.containsKey(id)) return null;
    final section = parts.recordOf(id, codec: codec);
    if (section['body_type'] == null) return null;
    return TomSingleSectionDocument._(parts, root, section);
  }

  /// A new single-section document: a root container [rootId] headed
  /// [title] holding section [sectionId] of [bodyType], headed [title] too,
  /// with [body] and [children] (its light items and reference slots) when
  /// given. Both are stamped [now] (UTC, default now).
  static TomSingleSectionDocument create({
    required String rootId,
    required String sectionId,
    required String title,
    required String bodyType,
    Object? body,
    List<Object?> children = const [],
    DateTime? now,
    TomFragmentCodec codec = const TomFragmentCodec(),
  }) {
    final stamp = tomDocumentStamp(now);
    final root = <String, Object?>{
      'id': tomDocumentCanonicalId(rootId),
      'item_types': <Object?>[],
      'title': title,
      'created': stamp,
      'updated': stamp,
      'children': [
        {r'$ref': '#${tomDocumentCanonicalId(sectionId)}'},
      ],
    };
    final section = <String, Object?>{
      'id': tomDocumentCanonicalId(sectionId),
      'item_types': <Object?>[],
      'title': title,
      'created': stamp,
      'updated': stamp,
      'body_type': bodyType,
      'body': ?body,
      if (children.isNotEmpty) 'children': children,
    };
    final parts = TomDocumentParts(
      rootId: root['id']! as String,
      fragments: {
        for (final record in [root, section])
          record['id']! as String: codec.emit(codec.canonicalRecord(record)),
      },
    );
    return of(parts, codec: codec)!;
  }

  /// The document's title: the root's headline.
  String get title => root['title'] as String? ?? '';

  /// The section's id.
  String get sectionId => section['id']! as String;

  /// The section's body type.
  String get bodyType => section['body_type']! as String;

  /// The section's body: a mapping for a vendor type, a string for a text
  /// type, null when there is none.
  Object? get body => section['body'];

  /// The section's `children`: reference slots (`{$ref: ...}`) and the
  /// light items at home in it (D1 §3.7), each an item's flat mapping.
  List<Object?> get children => switch (section['children']) {
    final List<Object?> list => List.unmodifiable(list),
    _ => const [],
  };

  /// This document with the section's body replaced by [body] (null: none),
  /// its `children` by [children] when given (empty: none), and its
  /// `updated` stamped [now].
  TomSingleSectionDocument withBody(
    Object? body, {
    List<Object?>? children,
    DateTime? now,
    TomFragmentCodec codec = const TomFragmentCodec(),
  }) {
    final record = {...section, 'updated': tomDocumentStamp(now)};
    if (body == null) {
      record.remove('body');
    } else {
      record['body'] = body;
    }
    if (children != null) {
      if (children.isEmpty) {
        record.remove('children');
      } else {
        record['children'] = children;
      }
    }
    return of(parts.withRecords([record], codec: codec), codec: codec)!;
  }
}

/// The time stamp a writer puts into `created` / `updated`: UTC to the
/// second, as the todo model writes a date-time.
String tomDocumentStamp(DateTime? now) {
  final t = (now ?? DateTime.now()).toUtc();
  final s = DateTime.utc(
    t.year,
    t.month,
    t.day,
    t.hour,
    t.minute,
    t.second,
  ).toIso8601String();
  // `2026-12-29T10:00:00.000Z` → `2026-12-29T10:00:00Z`.
  return '${s.substring(0, 19)}Z';
}
