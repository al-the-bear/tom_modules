// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The password host interfaces, implemented without the editor:
///
/// - OPW-1: a place is a value (equal by headline and container);
/// - OPW-2: a host that keeps passwords implements both interfaces, plain
///   Dart, and answers as the editor asks it.
library;

import 'package:test/test.dart';
import 'package:tom_office_passwords/tom_office_passwords.dart';

class _Keeper implements TomOfficePasswords, TomOfficePasswordKeeper {
  final kept = <String, String>{};
  final never = <String>{};
  final saves = <String>[];

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => toModify ? null : kept[document];

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) {
    if (!fitted) kept.remove(document);
  }

  @override
  TomOfficePasswordPlace? placeOf(String document) => never.contains(document)
      ? null
      : TomOfficePasswordPlace(headline: document, container: 'Vault');

  @override
  bool get offersAfterOpen => true;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async => kept[document] = password;

  @override
  Future<void> neverFor(String document) async => never.add(document);

  @override
  Future<void> saved(String document) async => saves.add(document);
}

void main() {
  test('OPW-1: a place is equal by headline and container [1229]', () {
    const a = TomOfficePasswordPlace(headline: 'budget.ods', container: 'V');
    const b = TomOfficePasswordPlace(headline: 'budget.ods', container: 'V');
    const c = TomOfficePasswordPlace(headline: 'budget.ods', container: 'W');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(c));
  });

  test('OPW-2: a keeper implements both interfaces without the editor '
      '[1229]', () async {
    final keeper = _Keeper();
    expect(await keeper.passwordFor('a.ods', toModify: false), isNull);
    expect(keeper.placeOf('a.ods')!.container, 'Vault');
    expect(keeper.offersAfterOpen, isTrue);
    await keeper.remember('a.ods', password: 'pw', toModify: false);
    expect(await keeper.passwordFor('a.ods', toModify: false), 'pw');
    keeper.passwordFitted('a.ods', toModify: false, fitted: false);
    expect(await keeper.passwordFor('a.ods', toModify: false), isNull);
    await keeper.neverFor('a.ods');
    expect(keeper.placeOf('a.ods'), isNull);
    await keeper.saved('a.ods');
    expect(keeper.saves, ['a.ods']);
  });
}
