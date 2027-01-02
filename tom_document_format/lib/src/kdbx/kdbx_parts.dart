import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_basics/utilities.dart';
import 'package:uuid/uuid.dart';
import 'package:yaml/yaml.dart' as yaml;

import '../bundle_manifest.dart';
import '../document_parts.dart';
import '../errors.dart';
import '../fragment_codec.dart';
import '../ids.dart';

/// The KDBX layout of a document (D1 §6): one entry per section in the root
/// group, the document's own keys in the meta custom data, and reserved
/// entries for document-scoped data.
abstract final class TomKdbxDocumentLayout {
  /// The part kind of an entry (D1 §6.2).
  static final keyType = KdbxKey('webwork.type');

  /// The fragment of an item entry (D1 §6.2).
  static final keyContent = KdbxKey('webwork.content');

  /// The id of a section whose id is not a UUID (D1 §2.3); absent otherwise.
  static final keyId = KdbxKey('webwork.id');

  /// `webwork.type` of every item part.
  static const partKindItem = 'item';

  /// `webwork.type` of a password item, whose fields are native entry fields
  /// and which carries no fragment (P7).
  static const partKindPassword = 'password';

  /// Meta custom data: the root section's id.
  static const keyRootEntry = 'webwork.rootEntry';

  /// Meta custom data: the format version.
  static const keyFormatVersion = 'webwork.formatVersion';

  /// Meta custom data: the document version.
  static const keyVersion = 'webwork.version';

  /// Meta custom data: the unresolved-conflict list (D1 §8.4).
  static const keyConflicts = 'webwork.conflicts';

  /// The reserved asset-store entry (D1 §6.6, D21).
  static const assetsEntryUuid = '00000000-0000-4000-8000-000000000021';

  /// `webwork.type` of the reserved asset-store entry.
  static const assetsEntryType = 'assets';

  /// The reserved preferences entry (D1 §6.7).
  static const preferencesEntryUuid = '00000000-0000-4000-8000-000000000032';

  /// The reserved preferences entry's Title.
  static const preferencesEntryTitle = 'Webwork Preferences';

  /// `webwork.type` of the reserved preferences entry.
  static const preferencesEntryType = 'preferences';

  /// The reserved office-passwords entry.
  static const officePasswordsEntryUuid =
      '00000000-0000-4000-8000-000000000033';

  /// The reserved office-passwords entry's Title.
  static const officePasswordsEntryTitle = 'Webwork Office Passwords';

  /// `webwork.type` of the reserved office-passwords entry.
  static const officePasswordsEntryType = 'officePasswords';

  /// The UUIDv5 namespace of D1 §2.3's entry UUID for a non-UUID id.
  static const idNamespace = '3c1e8a47-6d2b-5f90-9e4a-7b1c0d2e3f45';

  /// The entry UUID of section [id] (D1 §2.3): the id when it is a UUID, else
  /// UUIDv5([idNamespace], id) over the id's UTF-8 bytes.
  static String entryUuidOf(String id) => tomDocumentIsUuid(id)
      ? tomDocumentCanonicalId(id)
      : const Uuid().v5(idNamespace, id);

  /// The section id [entry] holds: its `webwork.id`, else its UUID.
  static String sectionIdOf(KdbxEntry entry) =>
      entry.getString(keyId)?.getText() ?? tomCanonicalFromKdbxUuid(entry.uuid);

  /// Writes an item part into [entry]: Title the section's `title`, Tags its
  /// `categories`, `webwork.type` item, `webwork.id` for a non-UUID id,
  /// `webwork.content` the fragment, the Times its `created` / `updated`.
  /// An entry that already holds [fragment] under the same Title is not
  /// touched, so no history snapshot is pushed for it.
  ///
  /// [record] is the fragment's mapping.
  static void writeItemEntry(
    KdbxEntry entry, {
    required String id,
    required String fragment,
    required Map<String, Object?> record,
  }) {
    final title = record['title'] as String? ?? '';
    if (entry.getString(keyContent)?.getText() == fragment &&
        entry.getString(KdbxKeyCommon.TITLE)?.getText() == title) {
      return;
    }
    final categories = record['categories'];
    entry.setString(KdbxKeyCommon.TITLE, PlainValue(title));
    entry.tags.set(categories is List ? categories.join(';') : '');
    entry.setString(keyType, PlainValue(partKindItem));
    entry.setString(keyId, tomDocumentIsUuid(id) ? null : PlainValue(id));
    entry.setString(keyContent, PlainValue(fragment));
    final created = _time(record['created']);
    final updated = _time(record['updated']);
    if (created != null) entry.times.creationTime.set(created);
    if (updated != null) entry.times.lastModificationTime.set(updated);
  }

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}

/// The encrypted form of a document (`.webwork.kdbx`, D1 §6) at the level of
/// parts: the **item** entries of the root group are the parts.
///
/// Everything else in the file is kept as it is: password entries (whose
/// fields are protected entry fields, P7), the reserved entries (assets,
/// preferences, office passwords), entries of other applications, and the
/// meta custom data other than the document's own keys. A write pushes the
/// changed entries' previous state into their KDBX history (`setString`
/// goes through the entry's `modify()`), moves an item entry whose section
/// is gone to the recycle bin, and prunes each entry's history to
/// [historyDepth] versions (the asset entry's is append-only, D1 §6.6).
class TomKdbxDocumentFormat {
  const TomKdbxDocumentFormat({
    this.historyDepth = tomHistoryDepth,
    this.codec = const TomFragmentCodec(),
  });

  final int historyDepth;
  final TomFragmentCodec codec;

  /// The parts of [file].
  TomDocumentParts read(
    KdbxFile file, {
    void Function(String formatVersion)? checkFormatVersion,
  }) {
    final meta = file.body.meta.customData;
    final formatVersion = meta[TomKdbxDocumentLayout.keyFormatVersion];
    if (formatVersion != null) checkFormatVersion?.call(formatVersion);
    final root = meta[TomKdbxDocumentLayout.keyRootEntry];
    if (root == null) {
      throw const TomDocumentFormatException(
        'the KDBX file names no root section (webwork.rootEntry)',
      );
    }
    final fragments = <String, String>{};
    for (final entry in file.body.rootGroup.entries) {
      if (!_isItem(entry)) continue;
      final id = TomKdbxDocumentLayout.sectionIdOf(entry);
      final fragment = entry
          .getString(TomKdbxDocumentLayout.keyContent)
          ?.getText();
      if (fragment == null) {
        throw TomDocumentFormatException(
          'the entry has no webwork.content string field',
          sectionId: id,
        );
      }
      fragments[id] = fragment;
    }
    return TomDocumentParts(
      rootId: tomDocumentCanonicalId(root),
      fragments: fragments,
      version: int.tryParse(meta[TomKdbxDocumentLayout.keyVersion] ?? '') ?? 0,
      formatVersion: formatVersion ?? tomDocumentFormatVersion,
    );
  }

  /// A new KDBX file holding [parts], under [credentials].
  KdbxFile create(
    TomDocumentParts parts,
    Credentials credentials, {
    String name = 'webwork',
    KdbxFormat? format,
  }) {
    final file = (format ?? KdbxFormat()).create(credentials, name);
    write(file, parts);
    return file;
  }

  /// Writes [parts] into [file] in place and answers the version stored.
  int write(
    KdbxFile file,
    TomDocumentParts parts, {
    void Function(String formatVersion)? checkFormatVersion,
  }) {
    final meta = file.body.meta.customData;
    final stored = meta[TomKdbxDocumentLayout.keyFormatVersion];
    if (stored != null) checkFormatVersion?.call(stored);
    final records = TomKdbxRecordStore(file);
    final existing = <String, KdbxEntry>{
      for (final entry in records.group.entries)
        if (_isItem(entry)) TomKdbxDocumentLayout.sectionIdOf(entry): entry,
    };
    for (final MapEntry(key: id, value: fragment) in parts.fragments.entries) {
      final entry =
          existing.remove(id) ??
          records.restoreOrCreate(TomKdbxDocumentLayout.entryUuidOf(id));
      TomKdbxDocumentLayout.writeItemEntry(
        entry,
        id: id,
        fragment: fragment,
        record: parts.recordOf(id, codec: codec),
      );
      records.markLive(entry);
    }
    for (final stale in existing.values) {
      records.delete(stale);
    }
    final version =
        (int.tryParse(meta[TomKdbxDocumentLayout.keyVersion] ?? '') ??
            parts.version) +
        1;
    meta[TomKdbxDocumentLayout.keyRootEntry] = parts.rootId;
    meta[TomKdbxDocumentLayout.keyFormatVersion] = tomDocumentFormatVersion;
    meta[TomKdbxDocumentLayout.keyVersion] = version.toString();
    _pruneHistory(records, parts);
    return version;
  }

  /// Prunes the history and keeps the D1 §8.4 conflict records pointing at the
  /// versions they name: a record of a section that is gone is dropped, the
  /// version a record names is kept, and its index re-pointed where the
  /// prune moved it.
  void _pruneHistory(TomKdbxRecordStore records, TomDocumentParts parts) {
    final meta = records.meta;
    final conflicts = <Map<String, Object?>>[
      for (final raw in _conflicts(meta[TomKdbxDocumentLayout.keyConflicts]))
        if (parts.fragments.containsKey(raw['item'])) raw,
    ];
    final moved =
        TomKdbxHistoryStore(
          records,
          isRecord: (entry) =>
              entry.getString(TomKdbxDocumentLayout.keyType) != null,
          appendOnly: const {TomKdbxDocumentLayout.assetsEntryUuid},
        ).prune(
          depth: historyDepth,
          protected: {
            for (final record in conflicts)
              TomKdbxDocumentLayout.entryUuidOf(record['item']! as String):
                  '${record['loser']}',
          },
        );
    if (conflicts.isEmpty) {
      meta.remove(TomKdbxDocumentLayout.keyConflicts);
      return;
    }
    meta[TomKdbxDocumentLayout.keyConflicts] = tomEmitCanonicalFragment([
      for (final record in conflicts)
        {
          'item': record['item'],
          'loser':
              int.tryParse(
                moved[TomKdbxDocumentLayout.entryUuidOf(
                      record['item']! as String,
                    )] ??
                    '',
              ) ??
              record['loser'],
        },
    ]);
  }

  /// The conflict records of the meta key's text: each `{item, loser}`.
  static List<Map<String, Object?>> _conflicts(String? text) {
    if (text == null || text.trim().isEmpty) return const [];
    final Object? plain;
    try {
      plain = tomYamlToPlain(yaml.loadYaml(text));
    } on yaml.YamlException {
      throw const TomDocumentFormatException(
        'webwork.conflicts is not well-formed YAML',
      );
    }
    if (plain is! List) return const [];
    return [
      for (final raw in plain)
        if (raw is Map && raw['item'] is String)
          {
            'item': tomDocumentCanonicalId(raw['item'] as String),
            'loser': raw['loser'],
          },
    ];
  }

  static bool _isItem(KdbxEntry entry) =>
      entry.getString(TomKdbxDocumentLayout.keyType)?.getText() ==
      TomKdbxDocumentLayout.partKindItem;
}
