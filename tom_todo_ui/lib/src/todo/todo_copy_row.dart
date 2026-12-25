/// One todo as a row whose edits come back as **copies**.
///
/// A checklist row edits a todo in a list its host stores; a todo kept on its
/// own — an annotation with its own envelope, say — has to be handed back for
/// its store to write. This row never changes what it was given: each edit is
/// applied to a copy and reported, so the store learns of it before anything
/// changed, and its own change tracking sees the write.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'todo_agent.dart';
import 'todo_details.dart';
import 'todo_row.dart';

/// [item] as a [TomTodoRow] reporting edited copies through [onChanged].
///
/// An emptied title is not a delete: the todo stays as it was, deletion being
/// an explicit act its host offers.
///
/// The row and the details editor read their words and grades under the
/// scope it is constructed in (the package's own, [tomTodoUiScope], when that
/// is none).
class TomTodoCopyRow extends TomStatefulWidget {
  TomTodoCopyRow({
    super.key,
    required this.item,
    required this.onChanged,
    this.readOnly = false,
    this.author,
    this.candidates,
    this.agentOffers,
  });

  final TomItem item;

  /// An edited copy of [item].
  final ValueChanged<TomItem> onChanged;

  final bool readOnly;

  /// Who the edits are made as; null when unknown.
  final String? author;

  /// The todos a dependency may name, for the details editor.
  final List<TomTodoCandidate> Function()? candidates;

  /// The roles and guideline choices the details editor's *Agent* section
  /// offers, asked for when the editor opens; null offers nothing (both are
  /// typed).
  final Future<TomTodoAgentOffers?> Function()? agentOffers;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomTodoCopyRow> createState() => _TomTodoCopyRowState();
}

class _TomTodoCopyRowState extends TomState<TomTodoCopyRow> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item.headline,
  );
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TomTodoCopyRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the todo when the change came from elsewhere (a merge, a pull,
    // an undo) without stomping on typing.
    if (_title.text != widget.item.headline && !_focus.hasFocus) {
      _title.text = widget.item.headline;
    }
  }

  /// Reports the todo with [edit] applied, leaving the original untouched.
  void _report(void Function(TomItem draft) edit) {
    final draft = widget.item.copy();
    edit(draft);
    widget.onChanged(draft);
  }

  @override
  Widget buildContent(BuildContext context) {
    final item = widget.item;
    return TomTodoRow(
      item: item,
      readOnly: widget.readOnly,
      controller: _title,
      focusNode: _focus,
      onToggleDone: () => _report(
        (d) => d.changeStatus(
          item.isDone ? TomTodoStatus.notStarted : TomTodoStatus.completed,
          on: DateTime.now(),
          by: widget.author,
        ),
      ),
      onCommitTitle: (text) {
        final trimmed = text.trim();
        if (trimmed.isEmpty || trimmed == item.headline) return;
        _report((d) => d.headline = trimmed);
      },
      // The facets are edited in the details editor; what it returns is
      // reported like every other edit, as one copy.
      onDetails: widget.readOnly
          ? null
          : () async {
              final edited = await showTomTodoDetails(
                context,
                todo: item,
                scope: widget.constructionScope,
                candidates: widget.candidates?.call() ?? const [],
                author: widget.author,
                agentOffers: widget.agentOffers?.call(),
              );
              if (edited == null) return;
              _report((d) => tomCopyTodoDetails(edited, d));
            },
    );
  }
}
