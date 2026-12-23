/// The schema a YAML file names, found and compiled once.
///
/// A file names its schema in a `# yaml-language-server: $schema=` comment,
/// resolved against the file's own folder. The todo editor and the YAML
/// editor both validate against it, on every edit, so the compiled schema is
/// kept per path and source text.
///
/// Why a named schema was not applied is said in `tom_file_editors`' words
/// (`schema.*`), read under the scope the cache is constructed in.
library;

import 'dart:convert';

import 'package:json_schema/json_schema.dart';
import 'package:path/path.dart' as p;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

/// Reads a schema file by absolute path; null when it is not there.
typedef TomSchemaReader = Future<String?> Function(String absolutePath);

/// What looking for a file's schema found.
class TomSchemaResolution {
  const TomSchemaResolution({this.schema, this.path, this.note});

  /// The compiled schema, or null when none applies.
  final JsonSchema? schema;

  /// The schema's absolute path, when it was found.
  final String? path;

  /// Why the named schema was not applied, when it was not.
  final String? note;
}

/// Finds and compiles schemas, once per path and text.
class TomSchemaCache {
  /// [texts]: the words its notes are said in; default the texts of the
  /// scope current when it is constructed.
  TomSchemaCache({required this.read, TomTexts? texts})
    : texts = texts ?? TomTexts();

  final TomSchemaReader read;

  /// The words the notes are said in.
  final TomTexts texts;
  final Map<String, (String, JsonSchema)> _compiled = {};

  /// The schema [ref] names for the file at [filePath]. [instead] says what
  /// applies when it cannot be used ("the todo model's rules were"), in the
  /// caller's words; it is passed into the note as the parameter `instead`.
  Future<TomSchemaResolution> resolve(
    String? ref,
    String filePath, {
    required String instead,
  }) async {
    if (ref == null) return const TomSchemaResolution();
    if (Uri.tryParse(ref)?.hasScheme ?? false) {
      return TomSchemaResolution(
        note: texts.text(
          'schema.remoteSchemaMessage.text',
          params: {'ref': ref, 'instead': instead},
        ),
      );
    }
    final path = p.normalize(p.join(p.dirname(filePath), ref));
    final source = await read(path);
    if (source == null) {
      return TomSchemaResolution(
        note: texts.text(
          'schema.missingSchemaMessage.text',
          params: {'path': path, 'instead': instead},
        ),
      );
    }
    try {
      final cached = _compiled[path];
      if (cached != null && cached.$1 == source) {
        return TomSchemaResolution(schema: cached.$2, path: path);
      }
      final schema = JsonSchema.create(jsonDecode(source));
      _compiled[path] = (source, schema);
      return TomSchemaResolution(schema: schema, path: path);
    } on Object catch (e) {
      return TomSchemaResolution(
        note: texts.text(
          'schema.unreadableSchemaMessage.text',
          params: {'path': path, 'error': e, 'instead': instead},
        ),
      );
    }
  }
}

/// YAML values as the JSON a schema validates: maps keyed by strings.
Object? tomJsonOf(Object? value) => switch (value) {
  Map() => {for (final e in value.entries) '${e.key}': tomJsonOf(e.value)},
  List() => [for (final v in value) tomJsonOf(v)],
  _ => value,
};
