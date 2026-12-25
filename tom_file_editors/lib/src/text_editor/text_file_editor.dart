/// Any text file in a tab — the source editor and nothing more.
///
/// The text editor's job is to change bytes faithfully: the encoding and the
/// line endings the file had are written back, so the header says
/// what they are, and a file over the session's size limit opens read-only with the
/// reason. No highlighting is invented for an extension the editor does not
/// know: a host that knows one passes its highlighter.
///
/// An application that hosts the editor in a shell of its own reaches what
/// it needs through the editor's arguments: the selection the user leaves
/// ([TomTextFileEditor.onSelectionChanged]), selections it asks for
/// ([TomTextFileEditor.selectionRequest]), and the history keys routed
/// through its own key map ([TomTextFileEditor.handleHistoryKeys]), the find
/// key left to its own find ([TomTextFileEditor.handleFindKey]), a typing
/// burst that also ends after a pause ([TomTextFileEditor.typingPause]), and
/// a file the user may only read ([TomTextFileEditor.readOnly]).
///
/// Its words are `tom_file_editors`' texts (`lib/resources/`), read under the
/// scope the editor is constructed in; its grade is the element
/// `editor.textFileEditor` there: `none` draws nothing, below `full` the file
/// opens read-only (finding, selecting and copying keep working).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_text_highlight/tom_text_highlight.dart';

import '../file_editor/editor_grades.dart';
import '../file_editor/file_editor_host.dart';
import '../file_editor/session_listenable.dart';
import '../file_editor/text_source.dart';

/// The line endings [text] uses, as the header names them, in the words of
/// [texts] (default: the scope current now).
String tomLineEndingsOf(String text, [TomTexts? texts]) {
  final words = texts ?? TomTexts();
  final crlf = '\r\n'.allMatches(text).length;
  final lf = '\n'.allMatches(text).length - crlf;
  if (crlf == 0 && lf == 0) return words.text('format.noLineBreaksText.label');
  if (crlf == 0) return words.text('format.lfText.label');
  if (lf == 0) return words.text('format.crlfText.label');
  return words.text('format.mixedText.label');
}

/// The encoding as the header names it, in the words of [texts] (default:
/// the scope current now).
String tomEncodingLabel(TomTextEncoding encoding, [TomTexts? texts]) {
  final words = texts ?? TomTexts();
  return switch (encoding) {
    TomTextEncoding.utf8 => words.text('format.utf8Text.label'),
    TomTextEncoding.utf8Bom => words.text('format.utf8BomText.label'),
    TomTextEncoding.utf16le => words.text('format.utf16leText.label'),
    TomTextEncoding.utf16be => words.text('format.utf16beText.label'),
    TomTextEncoding.latin1 => words.text('format.latin1Text.label'),
  };
}

/// A text file's editor, inside its file tab.
class TomTextFileEditor extends TomStatefulWidget {
  TomTextFileEditor({
    super.key,
    required this.host,
    this.highlighter,
    this.onSelectionChanged,
    this.selectionRequest,
    this.handleHistoryKeys = true,
    this.handleFindKey = true,
    this.showReadOnlyReason = true,
    this.typingPause,
    this.readOnly = false,
  });

  final TomFileEditorHost host;

  /// The file kind's highlighting; none for plain text.
  final SyntaxHighlighter? highlighter;

  /// The selection the user left, after every change of it or of the text
  /// ([TomTextSource.onSelectionChanged]).
  final ValueChanged<TextSelection>? onSelectionChanged;

  /// Selections the application asks the source to show
  /// ([TomTextSource.selectionRequest]).
  final ValueListenable<TextSelection?>? selectionRequest;

  /// Whether the source answers the undo and redo keys itself through the
  /// host (the default); false for an application that routes them through
  /// its own key map ([TomTextSource.handleHistoryKeys]).
  final bool handleHistoryKeys;

  /// Whether the find key opens the source's own find bar (the default);
  /// false for an application with a find of its own on that key
  /// ([TomTextSource.handleFindKey]). The header's find button opens the
  /// source's either way.
  final bool handleFindKey;

  /// How long typing may pause before the burst in progress ends; null (the
  /// default): only a caret move or leaving the source ends it. An
  /// application whose other editors end a burst after a pause passes theirs,
  /// so typing, pausing and typing again is two history entries everywhere.
  final Duration? typingPause;

  /// Whether the header names why the file is read-only (the default);
  /// false for an application whose frame says it already.
  final bool showReadOnlyReason;

  /// Whether the host lets the user only read the file (his authorization,
  /// say), whatever the session allows: the source takes no edit while it is
  /// true; selecting, copying, finding and scrolling keep working. The header
  /// names no reason for it: the host says why. False (the default): the
  /// session decides ([ForgeFileSession.readOnlyReason]). A grade below
  /// `full` of `editor.textFileEditor` makes the file read-only too, and the
  /// header then says the user may not change it.
  final bool readOnly;

  @override
  State<TomTextFileEditor> createState() => _TextFileEditorState();
}

class _TextFileEditorState extends TomState<TomTextFileEditor> {
  final GlobalKey<TomTextSourceState> _source = GlobalKey();

  /// The texts outside widgets (the history label, the format names), read
  /// under the scope the editor was constructed in.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// Ends the typing burst once [TomTextFileEditor.typingPause] has passed
  /// without typing.
  Timer? _pause;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  void _typed(ForgeFileSession session, String text) {
    session.edit(
      text,
      texts.text(
        'history.editFileMessage.text',
        params: {'name': widget.host.name},
      ),
      group: 'typing',
    );
    final pause = widget.typingPause;
    if (pause == null) return;
    _pause?.cancel();
    _pause = Timer(pause, session.endGesture);
  }

  @override
  Widget buildContent(BuildContext context) => ListenableBuilder(
    listenable: TomFileSessionListenable(widget.host.session),
    builder: (context, _) =>
        widget.constructionScope.runInScope(() => _build(context)),
  );

  Widget _build(BuildContext context) {
    final grade = texts.grade('editor.textFileEditor');
    if (!grade.isVisible) return const SizedBox.shrink();
    final ForgeFileSession session = widget.host.session;
    final theme = Theme.of(context);
    final notPermittedText = texts.text('common.notPermittedText.label');
    final findGrade = texts.grade('text.findIconButton');
    final readOnly =
        session.readOnlyReason ??
        (grade.isInteractive ? null : notPermittedText);
    return Column(
      key: const Key('tom-text-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          child: Row(
            children: [
              TomText(
                key: const Key('tom-text-format'),
                tomId: 'text.formatText',
                params: {
                  'encoding': tomEncodingLabel(session.encoding, texts),
                  'lineEndings': tomLineEndingsOf(session.text, texts),
                },
                style: theme.textTheme.labelSmall,
              ),
              if (readOnly != null && widget.showReadOnlyReason) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    readOnly,
                    style: theme.textTheme.labelSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ] else
                const Spacer(),
              TomIconButton(
                key: const Key('tom-text-find'),
                tomId: 'text.findIconButton',
                tooltip: findGrade.isInteractive ? null : notPermittedText,
                onPressed: findGrade.isInteractive
                    ? () => _source.currentState?.openSearch()
                    : null,
                icon: const Icon(Icons.search, size: 18),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: TomTextSource(
            key: _source,
            text: session.text,
            readOnly: readOnly != null || widget.readOnly,
            // A file the user may only read keeps no undo either.
            onUndo: grade.isInteractive
                ? () => unawaited(widget.host.undo(context))
                : null,
            onRedo: grade.isInteractive
                ? () => unawaited(widget.host.redo(context))
                : null,
            onChanged: (text) => _typed(session, text),
            onSelectionMoved: session.endGesture,
            onFocusLost: session.endGesture,
            onSelectionChanged: widget.onSelectionChanged,
            selectionRequest: widget.selectionRequest,
            handleHistoryKeys: widget.handleHistoryKeys,
            handleFindKey: widget.handleFindKey,
            highlighter: widget.highlighter,
          ),
        ),
      ],
    );
  }
}
