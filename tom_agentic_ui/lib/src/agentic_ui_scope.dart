/// The scope `tom_agentic_ui` reads its texts and grades under (the
/// workspace guidelines `i18n.md` and `ui_authorization.md`).
///
/// Its words are `lib/resources/tom_agentic_ui_en.json`, its protectable
/// elements `lib/resources/tom_agentic_ui_auth.json`, both read by an id
/// relative to the package under the scope a view or controller was
/// constructed in.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomScopeBase, TomTexts;

/// The package's scope at the root: where an application mounts the texts
/// and declarations of `tom_agentic_ui`, and the scope a view or controller
/// constructs itself in when it cannot know the scope of whoever made it.
final TomScope tomAgenticUiScope = TomScopeBase(
  scopeId: 'tom_agentic_ui',
  parentScope: TomScope.defaultScope,
);

/// The scope a view or controller of the package reads its texts and grades
/// under: [scope], the one it was constructed in, when that is a scope the
/// package is mounted under (its id `tom_agentic_ui`, at the root or below a
/// host's scope), else [tomAgenticUiScope]. A host that constructs it outside
/// any scope, and another package's widget that embeds one of its views
/// (built in that widget's scope), get the package's own at the root.
TomScope tomAgenticUiScopeFor(TomScope scope) =>
    scope.id == 'tom_agentic_ui' ? scope : tomAgenticUiScope;

/// Grades read next to the texts.
extension TomAgenticUiGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the scope
  /// these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomAgenticLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);
