// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:tom_file_system/io.dart';

import '../storage/office_storage.dart';

/// [TomOfficeDeviceFiles] in a folder on this machine: one sub-folder per
/// document, named by a hash of its id, holding
///
/// - `document.txt`: the document's id (a folder whose record names another
///   document is not used);
/// - `working/<name>`: the working copy;
/// - `save-<n>/<name>`: the files the helper saves into;
/// - `recovery/<name>`: the recovery copy, written as `recovery.new/<name>`
///   first and moved into place by [commitRecovery].
///
/// [root] is the application's folder for it (its data folder, or a folder
/// under the system's temporary folder: [TomOfficeDeviceFolder.temporary]).
class TomOfficeDeviceFolder implements TomOfficeDeviceFiles {
  /// The editor's files under [root].
  TomOfficeDeviceFolder(this.root);

  /// A folder under the system's temporary folder.
  factory TomOfficeDeviceFolder.temporary() => TomOfficeDeviceFolder(
    p.join(Directory.systemTemp.path, 'tom_office_editor'),
  );

  /// The folder.
  final String root;

  /// The folder of [document]: `<root>/<hash>`, its id recorded in it;
  /// made when [create], else `null` when there is none.
  Directory? _find(String document, {bool create = false}) {
    var key = documentKey(document);
    // A hash collision (never expected): the next free key.
    for (var n = 1; ; n++) {
      final dir = Directory(p.join(root, key));
      final record = File(p.join(dir.path, 'document.txt'));
      if (!record.existsSync()) {
        if (!create) return null;
        dir.createSync(recursive: true);
        record.writeAsStringSync(document);
        return dir;
      }
      if (record.readAsStringSync() == document) return dir;
      key = '${documentKey(document)}-$n';
    }
  }

  Directory _folder(String document) => _find(document, create: true)!;

  /// The folder name of [document]: FNV-1a over its UTF-8 bytes, twice with
  /// different offsets, as 16 hex digits.
  static String documentKey(String document) {
    final bytes = utf8.encode(document);
    String fnv(int offset) {
      var h = offset;
      for (final b in bytes) {
        h = ((h ^ b) * 0x01000193) & 0xffffffff;
      }
      return h.toRadixString(16).padLeft(8, '0');
    }

    return '${fnv(0x811c9dc5)}${fnv(0x050c5d1f)}';
  }

  @override
  Future<String> writeWorkingCopy(
    String document,
    String name,
    Uint8List bytes,
  ) async {
    final dir = Directory(p.join(_folder(document).path, 'working'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<String> saveTarget(String document, String name) async {
    final folder = _folder(document);
    for (var n = 1; ; n++) {
      final dir = Directory(p.join(folder.path, 'save-$n'));
      if (dir.existsSync()) continue;
      dir.createSync(recursive: true);
      return p.join(dir.path, name);
    }
  }

  @override
  Future<Uint8List> readBytes(String path) => File(path).readAsBytes();

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
    // A save target's own folder goes with it.
    final dir = file.parent;
    if (p.basename(dir.path).startsWith('save-') &&
        dir.existsSync() &&
        dir.listSync().isEmpty) {
      dir.deleteSync();
    }
  }

  @override
  Future<void> removeWorkingCopy(String document) async {
    final folder = _find(document);
    if (folder == null) return;
    for (final entry in folder.listSync()) {
      final name = p.basename(entry.path);
      if (entry is Directory &&
          (name == 'working' || name.startsWith('save-'))) {
        entry.deleteSync(recursive: true);
      }
    }
    _removeIfEmpty(folder);
  }

  @override
  Future<String> recoveryTarget(String document, String name) async {
    final dir = Directory(p.join(_folder(document).path, 'recovery.new'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    return p.join(dir.path, name);
  }

  @override
  Future<void> commitRecovery(String document) async {
    final folder = _find(document);
    if (folder == null) return;
    final staged = Directory(p.join(folder.path, 'recovery.new'));
    if (!staged.existsSync()) return;
    final current = Directory(p.join(folder.path, 'recovery'));
    if (current.existsSync()) current.deleteSync(recursive: true);
    staged.renameSync(current.path);
  }

  @override
  Future<TomOfficeRecoveryCopy?> recoveryCopy(String document) async {
    final folder = _find(document);
    if (folder == null) return null;
    final dir = Directory(p.join(folder.path, 'recovery'));
    if (!dir.existsSync()) return null;
    for (final entry in dir.listSync()) {
      // LibreOffice's lock file of an open recovery copy is not the copy.
      if (entry is! File || p.basename(entry.path).startsWith('.~lock.')) {
        continue;
      }
      return TomOfficeRecoveryCopy(
        path: entry.path,
        written: entry.lastModifiedSync(),
      );
    }
    return null;
  }

  @override
  Future<void> removeRecovery(String document) async {
    final folder = _find(document);
    if (folder == null) return;
    for (final name in const ['recovery', 'recovery.new']) {
      final dir = Directory(p.join(folder.path, name));
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
    _removeIfEmpty(folder);
  }

  /// Removes [folder] once it holds nothing but its record.
  void _removeIfEmpty(Directory folder) {
    final rest = folder
        .listSync()
        .where((e) => p.basename(e.path) != 'document.txt')
        .toList();
    if (rest.isEmpty) folder.deleteSync(recursive: true);
  }
}

/// The storage of [uri] in [fileSystem]: with its local path when
/// [fileSystem] is a `TomLocalFileSystem` (no working copy), else without.
TomOfficeStorage tomOfficeStorageOf(TomFileSystem fileSystem, Uri uri) =>
    TomOfficeStorage(
      fileSystem: fileSystem,
      uri: uri,
      localPath:
          fileSystem is TomLocalFileSystem && fileSystem.pathOf(uri) != null
          ? fileSystem.localPathOf(uri)
          : null,
    );
