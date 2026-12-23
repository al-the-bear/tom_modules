/// Where `tom_file_editors`' words and grades are read.
///
/// Its components capture the scope they are constructed in and read their
/// words there (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`). A host constructs them in the scope it mounts the
/// package under ([TomFileEditorTexts.inPackageScope]); a component of
/// another package that embeds one (the YAML editor's source view, a quest
/// view's rendered log, the todo-file editor's source) constructs it with
/// [TomFileEditorTexts.atRoot], where every host mounts the package under
/// its name.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The scope `tom_file_editors` is mounted under.
abstract final class TomFileEditorTexts {
  /// Runs [body] in the scope `tom_file_editors` is mounted under below the
  /// current one (`<current>.tom_file_editors`): a host or an embedding
  /// component constructs the package's components here.
  static T inPackageScope<T>(T Function() body) =>
      TomScope.withScope('tom_file_editors', body);

  /// Runs [body] in the scope `tom_file_editors` at the root, whatever scope
  /// is current: a Tom widget builds in the scope it was constructed in, so
  /// a component embedded in another package's widget would otherwise land
  /// below that package's scope, where nothing mounts these words.
  static T atRoot<T>(T Function() body) => TomScope.defaultScope.runInScope(
    () => TomScope.withScope('tom_file_editors', body),
  );
}
