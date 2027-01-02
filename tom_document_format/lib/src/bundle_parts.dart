import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_sync/tom_core_sync.dart';

import 'bundle_manifest.dart';
import 'document_parts.dart';
import 'errors.dart';
import 'fragment_codec.dart';
import 'ids.dart';

/// The plaintext forms of a document (D1 §5): a **folder bundle**
/// (`.webwork`) over any [TomBundleMedium] — a directory medium, a remote
/// container — and the same bundle as a **ZIP archive** (`.webwork.zip`).
///
/// It reads and writes [TomDocumentParts]. A write goes into what the
/// container already holds: a part whose fragment and file name are
/// unchanged is not written; a changed or removed part's old version is
/// retained in `.history/<id>/<stamp>.webwork.yaml` first (D1 §5.5), the
/// history pruned to [historyDepth] versions per section; and what the
/// manifest says besides the sections — assets, preferences, warnings,
/// conflict records — and the files it names are kept.
class TomBundleDocumentFormat {
  const TomBundleDocumentFormat({
    this.historyDepth = tomHistoryDepth,
    this.codec = const TomFragmentCodec(),
  });

  /// How many prior versions of a section a write keeps (D1 §8.2).
  final int historyDepth;

  final TomFragmentCodec codec;

  /// The parts of the bundle in [medium].
  ///
  /// [checkFormatVersion] runs on the declared format version before the
  /// rest of the manifest is judged (a reader refuses a newer major there).
  /// A bundle without a manifest, a root that is not a section, a section
  /// whose file is missing, and a fragment whose `id` is not its section's
  /// are [TomDocumentFormatException]s.
  Future<TomDocumentParts> read(
    TomBundleMedium medium, {
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    final manifest = await readManifest(
      medium,
      checkFormatVersion: checkFormatVersion,
    );
    if (manifest == null) {
      throw const TomDocumentFormatException(
        'the bundle has no ${TomBundleManifest.fileName} manifest',
      );
    }
    final fragments = <String, String>{};
    for (final MapEntry(key: id, value: file) in manifest.sections.entries) {
      if (!await medium.exists(file)) {
        throw TomDocumentFormatException(
          'the part $file is missing',
          sectionId: id,
        );
      }
      final text = await medium.readString(file);
      final stated = codec.decodeMap(text)['id'];
      if (stated is! String || tomDocumentCanonicalId(stated) != id) {
        throw TomDocumentFormatException(
          'the part $file holds section $stated, the manifest maps it to $id',
          sectionId: id,
        );
      }
      fragments[id] = text;
    }
    return TomDocumentParts(
      rootId: manifest.root,
      fragments: fragments,
      version: manifest.version,
      formatVersion: manifest.formatVersion,
    );
  }

  /// The manifest in [medium], or null when it holds none.
  Future<TomBundleManifest?> readManifest(
    TomBundleMedium medium, {
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    if (!await medium.exists(TomBundleManifest.fileName)) return null;
    return TomBundleManifest.parse(
      await medium.readString(TomBundleManifest.fileName),
      checkFormatVersion: checkFormatVersion,
    );
  }

  /// Writes [parts] into [medium] and answers the version stored: the
  /// manifest's next one, or `parts.version + 1` for a new bundle.
  ///
  /// Two sections whose headlines give the same file name are refused before
  /// anything is written.
  Future<int> write(
    TomBundleMedium medium,
    TomDocumentParts parts, {
    DateTime? now,
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    final old = await readManifest(
      medium,
      checkFormatVersion: checkFormatVersion,
    );
    final names = _fileNames(parts);
    final history = TomMediumHistoryStore(
      medium: medium,
      stamp: tomHistoryStamp((now ?? DateTime.now()).toUtc()),
      directory: TomBundleManifest.historyDirName,
      extension: TomBundleManifest.partExtension,
      exclude: _assetHistory,
    );
    final oldFiles = old?.sections ?? const <String, String>{};
    for (final MapEntry(key: id, value: fragment) in parts.fragments.entries) {
      final name = names[id]!;
      final oldFile = oldFiles[id];
      if (oldFile != null && await medium.exists(oldFile)) {
        final oldContent = await medium.readString(oldFile);
        if (oldContent == fragment && oldFile == name) continue;
        await history.retain(id, oldContent);
        await medium.delete(oldFile);
      }
      await medium.writeString(name, fragment);
    }
    for (final MapEntry(key: id, value: file) in oldFiles.entries) {
      if (names.containsKey(id) || !await medium.exists(file)) continue;
      await history.retain(id, await medium.readString(file));
      await medium.delete(file);
    }
    await history.prune(depth: historyDepth);
    final version = (old?.version ?? parts.version) + 1;
    await medium.writeString(
      TomBundleManifest.fileName,
      TomBundleManifest(
        version: version,
        root: parts.rootId,
        sections: names,
        assets: old?.assets ?? const {},
        preferences: old?.preferences ?? const {},
        warnings: old?.warnings ?? const [],
        conflicts: [
          for (final record in old?.conflicts ?? const <Map<String, String>>[])
            if (names.containsKey(record['item'])) record,
        ],
      ).emit(),
    );
    return version;
  }

  /// The parts of a `.webwork.zip` archive.
  Future<TomDocumentParts> readZip(
    Uint8List bytes, {
    void Function(String formatVersion)? checkFormatVersion,
  }) => read(
    TomMemoryBundleMedium.fromZip(bytes),
    checkFormatVersion: checkFormatVersion,
  );

  /// [parts] written into the archive [existing] (null: a new one), as the
  /// archive's new bytes.
  Future<Uint8List> writeZip(
    Uint8List? existing,
    TomDocumentParts parts, {
    DateTime? now,
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    final medium = existing == null
        ? TomMemoryBundleMedium()
        : TomMemoryBundleMedium.fromZip(existing);
    await write(
      medium,
      parts,
      now: now,
      checkFormatVersion: checkFormatVersion,
    );
    return medium.toZip();
  }

  /// Each section's file name (D1 §5.2), from its `title`.
  Map<String, String> _fileNames(TomDocumentParts parts) {
    final names = <String, String>{};
    final owners = <String, String>{};
    for (final id in parts.fragments.keys) {
      final title = parts.recordOf(id, codec: codec)['title'];
      final name = tomDocumentPartFileName(id, title is String ? title : '');
      final owner = owners[name];
      if (owner != null) {
        throw TomDocumentFormatException(
          'sections $owner and $id would both be written to $name',
          sectionId: id,
        );
      }
      owners[name] = id;
      names[id] = name;
    }
    return names;
  }

  /// The asset layout's append-only history (D21 §3.3), never pruned.
  static bool _assetHistory(String path) =>
      path.startsWith('${TomBundleManifest.historyDirName}/.assets/');
}
