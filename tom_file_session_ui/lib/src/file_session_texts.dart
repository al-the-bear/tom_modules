/// Where `tom_file_session_ui`'s words and grades are read (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// The frame is a widget library other packages' editors embed (the text,
/// `.env`, Markdown, YAML and todo-file editors, in Tom Forge and Webwork), so
/// it reads its words at the root under the package's name, whatever scope
/// the editor that shows it was constructed in; every host mounts the package
/// there.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The package's scope at the root.
final TomScope tomFileSessionUiScope = TomScopeBase(
  scopeId: 'tom_file_session_ui',
  parentScope: TomScope.defaultScope,
);

/// The package's texts.
TomTexts get tomFileSessionUiTexts => TomTexts(tomFileSessionUiScope);

/// Words and grades read outside a widget's text components.
extension TomFileSessionUiWords on TomTexts {
  /// The text of [id] (with its key), or its full path while no text
  /// resources are installed: a frame may be built before a host installs
  /// its texts (a suite that shows an editor as it is), and must not fail
  /// then. A host that installs its texts first reads the words.
  String word(String id, {Map<String, Object?> params = const {}}) =>
      TomTextResourceProvider.isAppResourceProviderInstalled
      ? text(id, params: params)
      : path(id);

  /// The grade of the element [id] (an authorization path relative to the
  /// package).
  TomAuthState grade(String id) => TomAuthorization.resolveAuth(path(id));
}
