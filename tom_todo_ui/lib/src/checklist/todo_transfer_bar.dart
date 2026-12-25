/// The selection actions above a todo list — select, cut, copy, paste — as
/// the checklist and a todo file's host draw them.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// The selection actions: a toggle for selecting rows, the count while
/// selecting, and cut, copy and paste. A null callback greys its button out.
class TomTodoTransferBar extends TomStatelessWidget {
  TomTodoTransferBar({
    super.key,
    required this.selecting,
    required this.selectedCount,
    required this.onToggleSelecting,
    required this.onCut,
    required this.onCopy,
    required this.onPaste,
  });

  final bool selecting;
  final int selectedCount;
  final VoidCallback onToggleSelecting;
  final VoidCallback? onCut;
  final VoidCallback? onCopy;
  final VoidCallback? onPaste;

  /// Small buttons: the bar sits in a list's header beside its own controls,
  /// and has to fit a phone's width.
  static const _dense = BoxConstraints.tightFor(width: 30, height: 30);

  @override
  Widget buildContent(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (selecting)
        TomIconButton(
          key: const Key('tom-todo-select-mode'),
          tomId: 'transfers.stopSelectingIconButton',
          constraints: _dense,
          padding: EdgeInsets.zero,
          isSelected: true,
          icon: const Icon(Icons.checklist, size: 18),
          onPressed: onToggleSelecting,
        )
      else
        TomIconButton(
          key: const Key('tom-todo-select-mode'),
          tomId: 'transfers.selectIconButton',
          constraints: _dense,
          padding: EdgeInsets.zero,
          isSelected: false,
          icon: const Icon(Icons.checklist, size: 18),
          onPressed: onToggleSelecting,
        ),
      if (selecting)
        TomText(
          tomId: 'transfers.selectedCountText',
          params: {'count': selectedCount},
          style: Theme.of(context).textTheme.labelSmall,
        ),
      TomIconButton(
        key: const Key('tom-todo-cut'),
        tomId: 'transfers.cutIconButton',
        constraints: _dense,
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.content_cut, size: 18),
        onPressed: onCut,
      ),
      TomIconButton(
        key: const Key('tom-todo-copy'),
        tomId: 'transfers.copyIconButton',
        constraints: _dense,
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.content_copy, size: 18),
        onPressed: onCopy,
      ),
      TomIconButton(
        key: const Key('tom-todo-paste'),
        tomId: 'transfers.pasteIconButton',
        constraints: _dense,
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.content_paste, size: 18),
        onPressed: onPaste,
      ),
    ],
  );
}
