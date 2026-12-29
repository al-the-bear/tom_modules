// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A password host the office editor can ask: it supplies the passwords it
/// was given and keeps a typed one (the prompt's *Remember in this document*,
/// since it does not offer after the open).
///
/// ```bash
/// dart run example/main.dart
/// ```
library;

import 'package:tom_office_passwords/tom_office_passwords.dart';

class InMemoryPasswords implements TomOfficePasswords, TomOfficePasswordKeeper {
  final _open = <String, String>{};

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => toModify ? null : _open[document];

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) {}

  @override
  TomOfficePasswordPlace? placeOf(String document) =>
      TomOfficePasswordPlace(headline: document, container: 'this session');

  @override
  bool get offersAfterOpen => false;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async {
    if (!toModify) _open[document] = password;
  }

  @override
  Future<void> neverFor(String document) async {}

  @override
  Future<void> saved(String document) async {}
}

Future<void> main() async {
  final host = InMemoryPasswords();
  final place = host.placeOf('budget.ods')!;
  print('kept in: ${place.container}');
  await host.remember('budget.ods', password: 'secret', toModify: false);
  final known = await host.passwordFor('budget.ods', toModify: false) != null;
  print('budget.ods has a password: $known');
}
