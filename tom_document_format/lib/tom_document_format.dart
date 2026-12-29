/// The Tom document format (Webwork's D1 format 2.0) at the level of parts:
/// a section's fragment as a plain map with its canonical emission, the
/// bundle manifest, part file names, and documents — single-section ones
/// above all — read and written as a folder bundle or a ZIP archive. The
/// KDBX form is behind `kdbx.dart`.
///
/// Platform-neutral: no `dart:io`, no browser library. A folder on disk is
/// reached through a directory medium (`package:tom_core_storage/io.dart`).
library;

export 'src/body_types.dart';
export 'src/bundle_manifest.dart';
export 'src/bundle_parts.dart';
export 'src/document_files.dart';
export 'src/document_parts.dart';
export 'src/errors.dart';
export 'src/file_system_medium.dart';
export 'src/fragment_codec.dart';
export 'src/ids.dart';
export 'src/item_fields.dart';
