/// What an editor and a file browser build on the file-system contract of
/// `tom_file_system`: [ForgeFileSession], the editing session of one file;
/// [ForgeFilter] with [ForgeBuiltInPresets], what a file tree shows, their
/// names read from the package's texts ([FileSessionWords]); and
/// [ForgeEnvFile], the `.env` codec; [TomDocumentStorage], where a binary
/// document an editor opens lives (the storage hook), with the binary save
/// rules ([TomBinaryFiles]) over a file system.
///
/// Reaches no `dart:io` and no Flutter, so a browser build links it.
library;

export 'src/binary_files.dart';
export 'src/document_storage.dart';
export 'src/env_file.dart';
export 'src/file_system_binary_files.dart';
export 'src/file_session.dart';
export 'src/file_session_words.dart';
export 'src/filter.dart';
