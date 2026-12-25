// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../pdf_texts.dart';

/// Asks for a note's text; `null` when cancelled. [initial] is the text of a
/// note being edited. The dialog reads its words and grades under [scope]
/// (the editor's or its controller's).
Future<String?> showPdfNoteDialog(
  BuildContext context, {
  required TomScope scope,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => scope.runInScope(() => _NoteDialog(initial: initial)),
);

class _NoteDialog extends TomStatefulWidget {
  _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends TomState<_NoteDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final notPermitted = texts.text('common.notPermittedText.label');
    final fieldGrade = texts.grade('note.noteField');
    final okGrade = texts.grade('note.okButton');
    final content = SizedBox(
      width: 360,
      child: fieldGrade.isVisible
          ? TextField(
              key: const ValueKey('pdf-note-text'),
              controller: _text,
              autofocus: true,
              readOnly: !fieldGrade.isInteractive,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            )
          : const SizedBox.shrink(),
    );
    final actions = [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      tomPdfLockedTip(
        okGrade.isInteractive ? null : notPermitted,
        TomFilledButton(
          key: const ValueKey('pdf-note-ok'),
          tomId: 'note.okButton',
          onPressed: okGrade.isInteractive
              ? () => Navigator.pop(context, _text.text)
              : null,
        ),
      ),
    ];
    return widget.initial.isEmpty
        ? TomAlertDialog(
            tomId: 'note.newNoteDialog',
            content: content,
            actions: actions,
          )
        : TomAlertDialog(
            tomId: 'note.editNoteDialog',
            content: content,
            actions: actions,
          );
  }
}
