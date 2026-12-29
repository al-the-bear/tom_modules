// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:meta/meta.dart';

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
