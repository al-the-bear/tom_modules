// tom_file_editors: the `.env` editor over a tom_file_session session, with
// the host interface every file editor of the package talks to (its name,
// undo and redo, notices, a protected copy of a value).
//
// The host opens the session over its file system, e.g.
// `ForgeFileSession(fileSystem: TomLocalFileSystem(folder), path: '.env')`
// (package tom_file_system), and shows `envEditor(session)` once
// `session.load()` has finished.
import 'package:material_ui/material_ui.dart';
import 'package:tom_file_editors/tom_file_editors.dart';
import 'package:tom_file_session/tom_file_session.dart';

class NotesHost implements TomFileEditorHost {
  NotesHost(this.session, this.clipboard);

  @override
  final ForgeFileSession session;

  /// Copies a secret value so that it clears itself (the application's
  /// protected clipboard).
  final Future<void> Function(String value) clipboard;

  @override
  String get name => session.path.split('/').last;

  @override
  String get filePath =>
      session.fileSystem.root.resolve(session.path).toFilePath();

  @override
  Future<void> undo(BuildContext context) => session.undo();

  @override
  Future<void> redo(BuildContext context) => session.redo();

  @override
  void notice(BuildContext context, String message, {required String kind}) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  @override
  Future<void> copyProtected(String value) => clipboard(value);
}

/// The `.env` editor: values behind one switch, off on every open.
Widget envEditor(ForgeFileSession session) =>
    TomEnvFileEditor(host: NotesHost(session, (value) async {}));
