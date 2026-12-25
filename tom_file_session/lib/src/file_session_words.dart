/// The words of `tom_file_session` (the workspace guideline `i18n.md`).
///
/// The package is pure Dart and words what it hands a user — the built-in
/// filter presets' names — from `lib/resources/tom_file_session_en.json`,
/// read with Tom Core's [TomTexts] under the package's top-level scope,
/// where every application mounts it ([fileSessionScope]). A caller that
/// has its own texts passes them.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomScopeBase, TomTextResourceProvider, TomTexts;

/// The package's name: the scope its texts are mounted and read under.
const fileSessionPackage = 'tom_file_session';

/// The package's top-level scope, directly under the root.
final TomScope fileSessionScope = TomScopeBase(
  scopeId: fileSessionPackage,
  parentScope: TomScope.defaultScope,
);

/// Reads the package's texts.
///
/// From the texts given; else from the application's, under
/// [fileSessionScope]; else — no text resources installed, a tool run by
/// hand — the id under the package (`tom_file_session.filterPresets...`),
/// so what is missing is still named.
class FileSessionWords {
  /// Words read from [texts] when given.
  FileSessionWords([this._texts]);

  final TomTexts? _texts;

  /// The text of [id] rendered with [params].
  String text(String id, {Map<String, Object?>? params}) {
    final texts = _texts;
    if (texts != null) return texts.text(id, params: params);
    if (!TomTextResourceProvider.isAppResourceProviderInstalled) {
      return '$fileSessionPackage.$id';
    }
    return TomTexts(fileSessionScope).text(id, params: params);
  }
}
