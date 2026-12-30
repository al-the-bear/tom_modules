// tom_file_session_ui: a plain text editor bound to a tom_file_session
// session. The controller keeps the one history; the session reads the file
// and saves the text back byte-preserving. The frame above the editor shows
// the file's state: loading, unreadable, refused, read-only, deleted or
// changed on disk (with Keep mine / Take theirs).
//
// The host opens the session over its file system, e.g.
// `ForgeFileSession(fileSystem: TomLocalFileSystem(folder), path: 'notes.txt')`
// (package tom_file_system), calls `session.load()` and shows
// `NotesEditor(session: session)`.
import 'package:material_ui/material_ui.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_session_ui/tom_file_session_ui.dart';

class NotesEditor extends StatefulWidget {
  const NotesEditor({super.key, required this.session});

  final ForgeFileSession session;

  @override
  State<NotesEditor> createState() => _NotesEditorState();
}

class _NotesEditorState extends State<NotesEditor> {
  final _controller = TextEditingController();
  String _saved = '';
  late final ForgeSessionFile _file = ForgeSessionFile(
    session: widget.session,
    textOf: () => _controller.text,
    // Content from outside (the file as read, their text taken): shown and
    // saved, the editor's history cleared.
    adopt: (text) {
      _controller.text = text;
      _saved = text;
    },
    markSaved: () => _saved = _controller.text,
  );

  @override
  void dispose() {
    _file.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_file.canSave || _controller.text == _saved) return;
    // A file changed on disk is not written over: the frame offers the
    // choice instead.
    await _file.save();
  }

  @override
  Widget build(BuildContext context) => ForgeSessionFileFrame(
    file: _file,
    child: Column(
      children: [
        TextButton(onPressed: _save, child: const Text('Save')),
        Expanded(child: TextField(controller: _controller, maxLines: null)),
      ],
    ),
  );
}
