// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:typed_data';

import '../storage/office_storage.dart';

/// [TomOfficeDeviceFiles] in memory, for tests: [files] maps each path
/// (`/device/<n>/working/<name>`, `/device/<n>/save-<k>/<name>`,
/// `/device/<n>/recovery/<name>`) to its bytes; a fake helper's save writes
/// into it ([write]).
class FakeOfficeDeviceFiles implements TomOfficeDeviceFiles {
  /// The files on the fake device.
  final Map<String, Uint8List> files = {};

  /// When each recovery copy was committed.
  final Map<String, DateTime> _written = {};

  final _documents = <String>[];
  int _saves = 0;

  /// The clock the recovery copies are stamped with.
  DateTime Function() now = DateTime.now;

  String _folder(String document) {
    var i = _documents.indexOf(document);
    if (i < 0) {
      _documents.add(document);
      i = _documents.length - 1;
    }
    return '/device/$i';
  }

  /// Writes [bytes] to [path], as the helper would.
  void write(String path, List<int> bytes) =>
      files[path] = Uint8List.fromList(bytes);

  /// The working copy of [document], or `null`.
  String? workingCopy(String document) => files.keys
      .where((k) => k.startsWith('${_folder(document)}/working/'))
      .firstOrNull;

  @override
  Future<String> writeWorkingCopy(
    String document,
    String name,
    Uint8List bytes,
  ) async {
    files.removeWhere((k, _) => k.startsWith('${_folder(document)}/working/'));
    final path = '${_folder(document)}/working/$name';
    files[path] = Uint8List.fromList(bytes);
    return path;
  }

  @override
  Future<String> saveTarget(String document, String name) async =>
      '${_folder(document)}/save-${++_saves}/$name';

  @override
  Future<Uint8List> readBytes(String path) async =>
      files[path] ?? (throw StateError('no file $path'));

  @override
  Future<void> delete(String path) async => files.remove(path);

  @override
  Future<void> removeWorkingCopy(String document) async {
    final folder = _folder(document);
    files.removeWhere(
      (k, _) =>
          k.startsWith('$folder/working/') || k.startsWith('$folder/save-'),
    );
  }

  @override
  Future<String> recoveryTarget(String document, String name) async {
    final folder = _folder(document);
    files.removeWhere((k, _) => k.startsWith('$folder/recovery.new/'));
    return '$folder/recovery.new/$name';
  }

  @override
  Future<void> commitRecovery(String document) async {
    final folder = _folder(document);
    final staged = files.keys
        .where((k) => k.startsWith('$folder/recovery.new/'))
        .toList();
    if (staged.isEmpty) return;
    files.removeWhere((k, _) => k.startsWith('$folder/recovery/'));
    for (final path in staged) {
      final name = path.substring('$folder/recovery.new/'.length);
      files['$folder/recovery/$name'] = files.remove(path)!;
    }
    _written[document] = now();
  }

  @override
  Future<TomOfficeRecoveryCopy?> recoveryCopy(String document) async {
    final folder = _folder(document);
    final path = files.keys
        .where((k) => k.startsWith('$folder/recovery/'))
        .firstOrNull;
    if (path == null) return null;
    return TomOfficeRecoveryCopy(
      path: path,
      written: _written[document] ?? now(),
    );
  }

  @override
  Future<void> removeRecovery(String document) async {
    final folder = _folder(document);
    files.removeWhere(
      (k, _) =>
          k.startsWith('$folder/recovery/') ||
          k.startsWith('$folder/recovery.new/'),
    );
    _written.remove(document);
  }
}
