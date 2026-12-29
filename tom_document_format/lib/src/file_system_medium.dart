import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_file_system/tom_file_system.dart';

/// A [TomBundleMedium] over a folder of an application's file system: the
/// files of a `.webwork` folder bundle, read and written through
/// [TomFileSystem] (atomic writes), whatever holds the folder — a local disk,
/// the memory file system of a test, a remote tree.
class TomFileSystemBundleMedium extends TomBundleMedium {
  TomFileSystemBundleMedium(this.fileSystem, Uri folder)
    : folder = folder.path.endsWith('/')
          ? folder
          : folder.replace(path: '${folder.path}/');

  final TomFileSystem fileSystem;

  /// The bundle's folder, its path ending in `/`.
  final Uri folder;

  Uri _uriOf(String path) => folder.resolve(path);

  @override
  Future<bool> exists(String path) => fileSystem.exists(_uriOf(path));

  @override
  Future<Uint8List> readBytes(String path) async =>
      (await fileSystem.read(_uriOf(path))).bytes;

  @override
  Future<void> writeBytes(String path, Uint8List bytes) async {
    final uri = _uriOf(path);
    final parent = uri.resolve('.');
    if (!await fileSystem.exists(parent)) {
      await fileSystem.create(parent, directory: true);
    }
    await fileSystem.write(uri, bytes);
  }

  @override
  Future<void> delete(String path) async {
    final uri = _uriOf(path);
    if (await fileSystem.exists(uri)) await fileSystem.delete(uri);
  }

  @override
  Future<List<String>> listFiles() async {
    final files = <String>[];
    Future<void> walk(Uri directory, String prefix) async {
      if (!await fileSystem.exists(directory)) return;
      for (final entry in await fileSystem.list(directory)) {
        final path = '$prefix${entry.name}';
        if (entry.kind == TomFileEntryKind.directory) {
          await walk(directory.resolve('${entry.name}/'), '$path/');
        } else if (entry.kind == TomFileEntryKind.file) {
          files.add(path);
        }
      }
    }

    await walk(folder, '');
    return files..sort();
  }
}
