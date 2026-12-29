// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';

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
/// `TomDocumentStorage.documentId`, or a local file's URI): the working copy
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

/// A host that can keep a protected file's password where the file belongs
/// (Webwork: the encrypted document an office file section is part of;
/// webwork 07_woneb17). When the controller's `passwords` is also one, the
/// password prompt names [placeOf] and offers to remember the password the
/// user types, and a remembered password that no longer fits asks again and
/// offers to replace it.
///
/// A keeper that [offersAfterOpen] (a password manager, such as the Tom
/// Secrets Manager) is offered the password the way a browser offers it:
/// the prompt has no checkbox, and once the document opened with a password
/// the user typed, a bar asks to save it there — *Save* ([remember]),
/// *Never for this file* ([neverFor]), *Not now*.
abstract interface class TomOfficePasswordKeeper {
  /// Where [document] is kept, for the prompt, or `null`: a password for it
  /// cannot be kept (the prompt offers nothing).
  TomOfficePasswordPlace? placeOf(String document);

  /// Keeps [password] for [document] — the password to modify when
  /// [toModify], else the password to open — once it opened the document.
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  });

  /// Whether a typed password is offered after the document opened (a bar
  /// with *Save*, *Never for this file* and *Not now*) instead of with a
  /// checkbox in the prompt. A keeper that keeps passwords in the document
  /// the file belongs to answers false.
  ///
  /// The editor reads it right after [placeOf] answered a place, with
  /// nothing in between, so a host made of several keepers answers for the
  /// keeper that named that place (`ForgeOfficePasswordHosts`).
  bool get offersAfterOpen;

  /// The user answered *Never for this file* to the offer after the open:
  /// the keeper no longer offers to keep [document]'s password ([placeOf]
  /// answers `null` for it from now on, or the keeper otherwise stops
  /// offering).
  Future<void> neverFor(String document);

  /// A save of [document] by the editor has been written (the original
  /// replaced): a keeper that names a file by its content can re-key what it
  /// keeps for it.
  Future<void> saved(String document);
}

/// Where a protected file is kept, as the password prompt names it.
@immutable
final class TomOfficePasswordPlace {
  /// A place from its parts.
  const TomOfficePasswordPlace({
    required this.headline,
    required this.container,
  });

  /// The headline of what holds the file (a document's section).
  final String headline;

  /// The name of the document that keeps the file and its password.
  final String container;

  @override
  bool operator ==(Object other) =>
      other is TomOfficePasswordPlace &&
      other.headline == headline &&
      other.container == container;

  @override
  int get hashCode => Object.hash(headline, container);
}

/// A password the user typed that opened the document (one of
/// [TomOfficeEditorController.typedPasswords]), for a host that offers to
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
