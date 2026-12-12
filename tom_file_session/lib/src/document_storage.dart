// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:meta/meta.dart';
import 'package:tom_file_system/tom_file_system.dart';

import 'binary_files.dart';
import 'file_system_binary_files.dart';

/// Where a binary document an editor opens lives: the file at [uri] of an
/// application's [fileSystem] (the storage hook the office and PDF editors
/// share). The editor reads the file through the file system and saves it
/// back with the revision it read.
///
/// A native engine that opens a path on this machine (LibreOffice, PDFium
/// on a file) uses [localPath] when the file system has one for the file;
/// for any other file it reads the bytes through the file system.
@immutable
final class TomDocumentStorage {
  /// The file at [uri] of [fileSystem]; [localPath] its path on this
  /// machine, when it has one.
  const TomDocumentStorage({
    required this.fileSystem,
    required this.uri,
    this.localPath,
  });

  /// The storage of [uri] in [fileSystem] with [localPath], or `null` when
  /// [uri] lies outside it. Whether a file has a path on this machine is the
  /// file system's to say (a `TomLocalFileSystem`'s files have one, an
  /// in-memory file system's none, whatever their URIs' scheme):
  /// `tomDocumentStorageOf` (`package:tom_file_session/io.dart`) asks it.
  static TomDocumentStorage? inFileSystem(
    TomFileSystem fileSystem,
    Uri uri, {
    String? localPath,
  }) {
    if (fileSystem.pathOf(uri) == null) return null;
    return TomDocumentStorage(
      fileSystem: fileSystem,
      uri: uri,
      localPath: localPath,
    );
  }

  /// The application's file system.
  final TomFileSystem fileSystem;

  /// The file.
  final Uri uri;

  /// The file's path on this machine, or `null` when the file system has
  /// none: the editor reads and writes the bytes through [fileSystem].
  final String? localPath;

  /// Whether the file has no path on this machine.
  bool get needsWorkingCopy => localPath == null;

  /// The file's path relative to the file system's root.
  String get path =>
      fileSystem.pathOf(uri) ??
      (throw ArgumentError.value(uri, 'uri', 'outside the file system'));

  /// The path the editor's [TomBinaryFiles] take: [localPath], else [path].
  String get filePath => localPath ?? path;

  /// The file's name.
  String get name =>
      uri.pathSegments.isEmpty ? uri.toString() : uri.pathSegments.last;

  /// The id an editor keeps the document's own files under.
  String get documentId => uri.toString();

  /// The save rules for [filePath]: [local] (the host's files on this
  /// machine) for a file with a [localPath], else the file system's
  /// ([TomFileSystemBinaryFiles], a [TomBinaryFileBytes]).
  TomBinaryFiles binaryFiles(TomBinaryFiles local) =>
      localPath != null ? local : TomFileSystemBinaryFiles(fileSystem);

  @override
  bool operator ==(Object other) =>
      other is TomDocumentStorage &&
      identical(other.fileSystem, fileSystem) &&
      other.uri == uri &&
      other.localPath == localPath;

  @override
  int get hashCode => Object.hash(identityHashCode(fileSystem), uri, localPath);

  @override
  String toString() => 'TomDocumentStorage($uri)';
}
