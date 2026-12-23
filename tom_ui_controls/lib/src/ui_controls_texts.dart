/// Where `tom_ui_controls`' words and grades are read (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// The controls are a widget library other packages' widgets embed (the
/// Markdown editor's search panel, the YAML editor's rows, Tom Forge's views),
/// so they read their words at the root under the package's name, whatever
/// scope the widget that shows them was constructed in; every host mounts the
/// package there.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The package's scope at the root.
final TomScope tomUiControlsScope = TomScopeBase(
  scopeId: 'tom_ui_controls',
  parentScope: TomScope.defaultScope,
);

/// The package's texts.
TomTexts get tomUiControlsTexts => TomTexts(tomUiControlsScope);

/// Words and grades of the controls.
extension TomUiControlsWords on TomTexts {
  /// The text of [id] (with its key), or its full path while no text
  /// resources are installed: a control may be built before a host installs
  /// its texts (a suite that shows a widget as it is), and must not fail
  /// then. A host that installs its texts first reads the words.
  String word(String id, {Map<String, Object?> params = const {}}) =>
      TomTextResourceProvider.isAppResourceProviderInstalled
      ? text(id, params: params)
      : path(id);

  /// The grade of the element [id] (an authorization path relative to the
  /// package).
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}
