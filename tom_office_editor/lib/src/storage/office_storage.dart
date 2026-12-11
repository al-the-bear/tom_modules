// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';
import 'package:tom_file_system/tom_file_system.dart';

/// Where the editor's document lives: the file at [uri] of an application's
/// [fileSystem] (the storage hook). The editor reads and saves it through
/// the file system, with the revision it read.
///
/// LibreOffice opens a path on this machine. A file system that has one for
/// the file says so in [localPath] (a local file system: no copy is made);
/// for any other the editor keeps a device-local working copy in its
/// [TomOfficeDeviceFiles] and writes each save back through the file system.
@immutable
final class TomOfficeStorage {
  /// The file at [uri] of [fileSystem]; [localPath] its path on this
  /// machine, when it has one.
  const TomOfficeStorage({
    required this.fileSystem,
    required this.uri,
    this.localPath,
  });

  /// The application's file system.
  final TomFileSystem fileSystem;

  /// The file.
  final Uri uri;

  /// The file's path on this machine, or `null` when the file system has
  /// none: the editor then works on a working copy.
  final String? localPath;

  /// Whether the editor needs a working copy.
  bool get needsWorkingCopy => localPath == null;

  /// The file's path relative to the file system's root.
  String get path =>
      fileSystem.pathOf(uri) ??
      (throw ArgumentError.value(uri, 'uri', 'outside the file system'));

  /// The file's name.
  String get name =>
      uri.pathSegments.isEmpty ? uri.toString() : uri.pathSegments.last;

  /// The id the editor's device files keep the document under.
  String get documentId => uri.toString();
}

/// A recovery copy the editor found for a document.
@immutable
final class TomOfficeRecoveryCopy {
  /// A copy at [path], written at [written].
  const TomOfficeRecoveryCopy({required this.path, required this.written});

  /// Its path on this machine.
  final String path;

  /// When it was written.
  final DateTime written;
}

/// The editor's files on this machine, kept per document (its
/// [TomOfficeStorage.documentId], or a local file's URI): the working copy
/// of a file that has no local path, the files the helper saves into before
/// they are written back, and the recovery copy of unsaved changes.
///
/// `TomOfficeDeviceFolder` (`package:tom_office_editor/io.dart`) keeps them
/// in a folder; tests give their own.
abstract interface class TomOfficeDeviceFiles {
  /// Writes [bytes] as the working copy of [document] (file name [name])
  /// and answers its path.
  Future<String> writeWorkingCopy(
    String document,
    String name,
    Uint8List bytes,
  );

  /// A path, free and with the file name [name], the helper writes a save
  /// of [document] to before it is written back.
  Future<String> saveTarget(String document, String name);

  /// The bytes of the file at [path] (a working copy or a save target).
  Future<Uint8List> readBytes(String path);

  /// Deletes the file at [path], when it exists.
  Future<void> delete(String path);

  /// Deletes [document]'s working copy and save targets (the recovery copy
  /// stays).
  Future<void> removeWorkingCopy(String document);

  /// The path the helper writes the next recovery copy of [document] to;
  /// [commitRecovery] makes it the recovery copy, so a write cut short
  /// never replaces the last good one.
  Future<String> recoveryTarget(String document, String name);

  /// Makes the file written to [recoveryTarget] [document]'s recovery copy.
  Future<void> commitRecovery(String document);

  /// [document]'s recovery copy, or `null` when it has none.
  Future<TomOfficeRecoveryCopy?> recoveryCopy(String document);

  /// Deletes [document]'s recovery copy.
  Future<void> removeRecovery(String document);
}

/// What the host knows of a protected file's password: it may supply one
/// and is told whether it fitted (an application that remembers passwords).
abstract interface class TomOfficePasswords {
  /// The password the host has for [document] — the password to modify
  /// when [toModify], else the password to open — or `null`: the editor
  /// asks the user.
  Future<String?> passwordFor(String document, {required bool toModify});

  /// Whether the password [passwordFor] supplied opened the document.
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  });
}

/// The password the user typed that opened the document
/// ([TomOfficeEditorController.typedPassword]), for a host that offers to
/// remember it.
@immutable
final class TomOfficeTypedPassword {
  /// A typed password.
  const TomOfficeTypedPassword({
    required this.password,
    required this.toModify,
  });

  /// The password.
  final String password;

  /// Whether it is the password to modify.
  final bool toModify;

  @override
  String toString() =>
      'TomOfficeTypedPassword(<redacted>, toModify: $toModify)';
}
