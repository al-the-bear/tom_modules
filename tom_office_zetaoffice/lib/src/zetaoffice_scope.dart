// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Where `tom_office_zetaoffice` reads its words and grades (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// Its words are `lib/resources/tom_office_zetaoffice_en.json`, its
/// protectable elements `lib/resources/tom_office_zetaoffice_auth.json`,
/// both read by an id relative to the package under the scope the view or
/// the controller was constructed in: the scope a host mounts the package
/// under (its id `tom_office_zetaoffice`), else the package's own scope at
/// the root ([tomOfficeZetaOfficeScope]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomScopeBase, TomTexts;

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_office_zetaoffice`, and the scope the view and
/// the controller read in when they were constructed elsewhere.
final TomScope tomOfficeZetaOfficeScope = TomScopeBase(
  scopeId: 'tom_office_zetaoffice',
  parentScope: TomScope.defaultScope,
);

/// The scope a part of the package reads its texts and grades under:
/// [scope], the one it was constructed in, when that is a scope the package
/// is mounted under (its id `tom_office_zetaoffice`, at the root or below a
/// host's scope), else [tomOfficeZetaOfficeScope].
TomScope tomOfficeZetaOfficeScopeFor(TomScope scope) =>
    scope.id == 'tom_office_zetaoffice' ? scope : tomOfficeZetaOfficeScope;

/// The scopes a host constructs the package's view and controller in.
abstract final class TomOfficeZetaOfficeTexts {
  /// Runs [body] in the scope `tom_office_zetaoffice` below the current one
  /// (`<current>.tom_office_zetaoffice`): a host that mounts the package
  /// under its own scope constructs the view and the controller here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_office_zetaoffice', body);

  /// Runs [body] in the scope `tom_office_zetaoffice` at the root, whatever
  /// scope is current: where every host mounts the package under its name.
  static T atRoot<T>(T Function() body) =>
      tomOfficeZetaOfficeScope.runInScope(body);
}

/// Grades read next to the texts.
extension TomOfficeZetaOfficeGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the scope
  /// these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomZetaLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);
