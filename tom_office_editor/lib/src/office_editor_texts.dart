// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Where `tom_office_editor`'s words and grades are read (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// Its words are `lib/resources/tom_office_editor_en.json`, its protectable
/// elements `lib/resources/tom_office_editor_auth.json`, both read by an id
/// relative to the package under the scope a widget or the controller was
/// constructed in. A host constructs them in the scope it mounts the package
/// under ([TomOfficeEditorTexts.inPackageScope]); one constructed outside
/// such a scope (its id is not `tom_office_editor`) reads the package's own
/// scope at the root ([tomOfficeEditorScope]), where every host mounts the
/// package under its name.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomScopeBase, TomTexts;

/// The package's scope at the root: where a host mounts the texts and
/// declarations of `tom_office_editor`.
final TomScope tomOfficeEditorScope = TomScopeBase(
  scopeId: 'tom_office_editor',
  parentScope: TomScope.defaultScope,
);

/// The scope a part of the package reads its texts and grades under: [scope],
/// the one it was constructed in, when that is a scope the package is mounted
/// under (its id `tom_office_editor`, at the root or below a host's scope),
/// else [tomOfficeEditorScope]. A host that constructs the editor outside any
/// scope, or in a scope of its own, gets the package's own at the root.
TomScope tomOfficeEditorScopeFor(TomScope scope) =>
    scope.id == 'tom_office_editor' ? scope : tomOfficeEditorScope;

/// The scope `tom_office_editor` is mounted under.
abstract final class TomOfficeEditorTexts {
  /// Runs [body] in the scope `tom_office_editor` is mounted under below the
  /// current one (`<current>.tom_office_editor`): a host constructs the
  /// package's widgets and its controller here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_office_editor', body);

  /// Runs [body] in the scope `tom_office_editor` at the root, whatever scope
  /// is current: another package's widget that shows one of this package's
  /// constructs it here.
  static T atRoot<T>(T Function() body) =>
      tomOfficeEditorScope.runInScope(body);
}

/// Grades read next to the texts.
extension TomOfficeEditorGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the scope
  /// these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomOfficeLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);

/// A text the controller hands out: an id of the package's texts with its
/// parameters, resolved where it is shown, or a runtime text nothing looks
/// up ([TomOfficeText.literal]: LibreOffice's own message).
@immutable
final class TomOfficeText {
  /// The text [id] (relative to the package, with its key) with [params].
  const TomOfficeText(this.id, {this.params = const {}}) : literal = null;

  /// A runtime text, shown as it is.
  const TomOfficeText.literal(String this.literal) : id = '', params = const {};

  /// The text's id and key, e.g. `errors.openFailedMessage.text`; empty for a
  /// literal.
  final String id;

  /// Its parameters (`${name}`).
  final Map<String, Object?> params;

  /// The runtime text, or `null`.
  final String? literal;

  /// The text in the words of [texts].
  String resolve(TomTexts texts) => literal ?? texts.text(id, params: params);

  @override
  String toString() => literal ?? '$id $params';
}
