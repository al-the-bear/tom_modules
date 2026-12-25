// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The scope `tom_tool_installer_ui` reads its texts and grades under (the
/// workspace guidelines `i18n.md` and `ui_authorization.md`).
///
/// Its words are `lib/resources/tom_tool_installer_ui_en.json`, its
/// protectable elements `lib/resources/tom_tool_installer_ui_auth.json`, both
/// read by an id relative to the package under the scope a widget was
/// constructed in.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomScopeBase, TomTexts;

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_tool_installer_ui`, and the scope a widget reads
/// them under when it cannot know the scope of whoever made it.
final TomScope tomToolInstallerUiScope = TomScopeBase(
  scopeId: 'tom_tool_installer_ui',
  parentScope: TomScope.defaultScope,
);

/// The scope a widget of the package reads its texts and grades under:
/// [scope], the one it was constructed in, when that is a scope the package
/// is mounted under (its id `tom_tool_installer_ui`, at the root or below a
/// host's scope), else [tomToolInstallerUiScope]. A host that constructs the
/// install help outside any scope, and another package's widget that embeds
/// it (built in that widget's scope: `tom_office_editor`'s detection view,
/// Forge's office module), get the package's own at the root.
TomScope tomToolInstallerUiScopeFor(TomScope scope) =>
    scope.id == 'tom_tool_installer_ui' ? scope : tomToolInstallerUiScope;

/// Grades read next to the texts.
extension TomToolInstallerUiGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the scope
  /// these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomToolInstallerLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);
