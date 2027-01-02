import 'package:tom_basics/utilities.dart';
import 'package:yaml/yaml.dart' as yaml;

import 'errors.dart';
import 'ids.dart';

/// The format version this package reads and writes (D1 §10).
const String tomDocumentFormatVersion = '2.0';

/// A bundle's manifest `webwork.yaml` (D1 §5.1) as plain data: the format
/// and document versions, the root section, the section id → part file map,
/// and the optional asset, preference, warning and conflict entries, each as
/// the file holds it.
///
/// Its text is canonical: [emit] writes `sections` sorted by id and leaves an
/// empty optional entry out, so two writers of the same manifest write the
/// same bytes.
class TomBundleManifest {
  const TomBundleManifest({
    this.formatVersion = tomDocumentFormatVersion,
    required this.version,
    required this.root,
    required this.sections,
    this.assets = const {},
    this.preferences = const {},
    this.warnings = const [],
    this.conflicts = const [],
  });

  /// The manifest's file name in a bundle.
  static const fileName = 'webwork.yaml';

  /// The folder of prior section versions in a bundle (D1 §5.4).
  static const historyDirName = '.history';

  /// The extension of a section's part file and of its history snapshots.
  static const partExtension = '.webwork.yaml';

  final String formatVersion;
  final int version;

  /// The root section's id, canonical.
  final String root;

  /// Section id (canonical) → part file name.
  final Map<String, String> sections;

  /// Asset id → its metadata (D21 §3).
  final Map<String, Map<String, Object?>> assets;

  /// The document's preferences (D1 §5.7) as the file holds them; empty when
  /// there are none.
  final Map<String, Object?> preferences;

  /// Standing warnings (a stripped password section, W13).
  final List<String> warnings;

  /// Stored conflict records (D2 §8.3), each `{item, loser}`.
  final List<Map<String, String>> conflicts;

  /// The manifest in [text].
  ///
  /// The order of the refusals is the format's: not YAML, no `webwork`
  /// mapping, no root; then [checkFormatVersion] runs on the stored version
  /// (a reader refuses a newer major before it judges the rest), then a field
  /// of the wrong shape. Every refusal is a [TomDocumentFormatException].
  /// Section ids are canonical (D1 §2.3).
  static TomBundleManifest parse(
    String text, {
    void Function(String formatVersion)? checkFormatVersion,
  }) {
    final Object? raw;
    try {
      raw = tomYamlToPlain(yaml.loadYaml(text));
    } on yaml.YamlException catch (e) {
      throw TomDocumentFormatException(
        '$fileName is not well-formed YAML: ${e.message}',
      );
    }
    final body = raw is Map ? raw['webwork'] : null;
    if (body is! Map<String, Object?>) {
      throw const TomDocumentFormatException(
        '$fileName has no "webwork" mapping',
      );
    }
    final root = body['root'];
    if (root is! String) {
      throw const TomDocumentFormatException('$fileName names no root section');
    }
    final formatVersion = body['formatVersion'].toString();
    checkFormatVersion?.call(formatVersion);
    try {
      return TomBundleManifest(
        formatVersion: formatVersion,
        version: body['version'] as int,
        root: tomDocumentCanonicalId(root),
        sections: ((body['sections'] as Map<String, Object?>?) ?? {}).map(
          (k, v) => MapEntry(tomDocumentCanonicalId(k), v as String),
        ),
        assets: ((body['assets'] as Map<String, Object?>?) ?? {}).map(
          (k, v) => MapEntry(k, (v as Map).cast<String, Object?>()),
        ),
        preferences: body['preferences'] == null
            ? const {}
            : (body['preferences'] as Map).cast<String, Object?>(),
        warnings: [...((body['warnings'] as List?) ?? const []).cast<String>()],
        conflicts: [
          for (final raw in (body['conflicts'] as List?) ?? const [])
            {
              'item': tomDocumentCanonicalId((raw as Map)['item'] as String),
              'loser': raw['loser'] as String,
            },
        ],
      );
    } on TypeError catch (e) {
      throw TomDocumentFormatException(
        '$fileName has a field of the wrong shape ($e)',
      );
    }
  }

  /// The manifest's text.
  String emit() => tomEmitYamlDocument({
    'webwork': {
      'formatVersion': formatVersion,
      'version': version,
      'root': root,
      'sections': {
        for (final id in sections.keys.toList()..sort()) id: sections[id],
      },
      if (assets.isNotEmpty) 'assets': assets,
      // D1 §5.7: an empty mapping is an absent key, so a document that never
      // touches preferences stays byte-identical to one written before the
      // key existed.
      if (preferences.isNotEmpty) 'preferences': preferences,
      if (warnings.isNotEmpty) 'warnings': warnings,
      if (conflicts.isNotEmpty) 'conflicts': conflicts,
    },
  });
}
