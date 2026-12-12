// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_file_system/io.dart' show TomLocalFileSystem;
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;

import '../document_storage.dart';

/// The storage of [uri] in [fileSystem], or `null` when [uri] lies outside
/// it: with its path on this machine when [fileSystem] is a
/// [TomLocalFileSystem] (a native engine opens the file itself), else
/// without (the editor reads and writes the bytes through [fileSystem]).
TomDocumentStorage? tomDocumentStorageOf(TomFileSystem fileSystem, Uri uri) =>
    TomDocumentStorage.inFileSystem(
      fileSystem,
      uri,
      localPath:
          fileSystem is TomLocalFileSystem && fileSystem.pathOf(uri) != null
          ? fileSystem.localPathOf(uri)
          : null,
    );
