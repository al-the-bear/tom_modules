/// The grades of the editors' elements, asked under the scope their texts
/// are read in (the workspace guideline `ui_authorization.md` § 4).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomTexts;

/// Grades read next to the texts.
extension TomFileEditorGrades on TomTexts {
  /// The grade of the element [id] (relative to the package) under the
  /// scope these texts are read in.
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}

/// [child] under [tooltip] when there is one.
Widget tomLockedTip(String? tooltip, Widget child) =>
    tooltip == null ? child : Tooltip(message: tooltip, child: child);
