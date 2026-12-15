import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/foundation.dart';

import '../blocks/code_block.dart';
import '../blocks/page_break_block.dart';
import 'commands.dart';

/// An editor as a tool bar sees it: the [TomRichTextCommandSink] over its
/// [EditorState].
///
/// Every command becomes a transaction on the [EditorState], and the editor
/// hands every transaction to its host as it hands over typing. So a control
/// in a tool bar changes the text the way typing does: one write.
///
/// **It remembers the selection.** Using a control means pointing at it, and
/// the editor drops its selection when it loses focus. The last selection the
/// editor had is what a command acts on, and is put back before it runs.
class TomRichTextController extends ChangeNotifier
    implements TomRichTextCommandSink {
  TomRichTextController(this.editorState) {
    _remembered = editorState.selection;
    editorState.selectionNotifier.addListener(_onSelection);
  }

  final EditorState editorState;
  Selection? _remembered;

  void _onSelection() {
    final selection = editorState.selection;
    if (selection != null) _remembered = selection;
    notifyListeners();
  }

  Selection? get _selection => editorState.selection ?? _remembered;

  static final _blockTypes = {
    ParagraphBlockKeys.type: TomRichTextBlock.paragraph,
    HeadingBlockKeys.type: TomRichTextBlock.heading,
    QuoteBlockKeys.type: TomRichTextBlock.quote,
    BulletedListBlockKeys.type: TomRichTextBlock.bulletedList,
    NumberedListBlockKeys.type: TomRichTextBlock.numberedList,
    TodoListBlockKeys.type: TomRichTextBlock.todoList,
    tomCodeBlockNodeType: TomRichTextBlock.code,
  };

  @override
  TomRichTextState get state {
    final selection = _selection?.normalized;
    if (selection == null) return TomRichTextState.none;
    final nodes = editorState.getNodesInSelection(selection);
    final first = editorState.getNodeAtPath(selection.start.path);
    final block = first == null ? null : _blockTypes[first.type];
    return TomRichTextState(
      hasRange: !selection.isCollapsed,
      block: block,
      headingLevel: block == TomRichTextBlock.heading
          ? first!.attributes[HeadingBlockKeys.level] as int?
          : null,
      marks: {
        if (!selection.isCollapsed)
          for (final mark in TomRichTextMark.values)
            if (nodes.allSatisfyInSelection(
              selection,
              (delta) =>
                  delta.isNotEmpty &&
                  delta.everyAttributes(
                    (attributes) => attributes[mark.attribute] == true,
                  ),
            ))
              mark,
      },
    );
  }

  /// Every command of the set. A block the selection starts in that carries no
  /// text — a divider, an embed — takes none of the text commands, and that is
  /// answered per selection by the editor doing nothing, not here.
  @override
  bool supports(TomRichTextCommand command) => true;

  @override
  Future<void> apply(TomRichTextCommand command) async {
    final selection = _selection;
    if (selection == null) return;
    if (editorState.selection == null) {
      await editorState.updateSelectionWithReason(
        selection,
        reason: SelectionUpdateReason.uiEvent,
      );
    }
    switch (command) {
      case TomToggleMark(:final mark):
        await editorState.toggleAttribute(mark.attribute, selection: selection);
      case TomSetLink(:final href):
        await editorState.formatDelta(selection, {
          AppFlowyRichTextKeys.href: href,
        });
      case TomSetTextColor(:final color):
        await editorState.formatDelta(selection, {
          AppFlowyRichTextKeys.textColor: color,
        });
      case TomSetBackgroundColor(:final color):
        await editorState.formatDelta(selection, {
          AppFlowyRichTextKeys.backgroundColor: color,
        });
      case TomSetBlock(:final block, :final level):
        await _setBlock(selection, block, level);
      case TomIndent():
        indentCommand.execute(editorState);
      case TomOutdent():
        outdentCommand.execute(editorState);
      case TomInsertDivider():
        await _insertAfter(selection, dividerNode());
      case TomInsertPageBreak():
        await _insertAfter(selection, tomPageBreakNode());
    }
    notifyListeners();
  }

  /// Puts [node] after the block the selection ends in, keeping the
  /// selection where it was.
  Future<void> _insertAfter(Selection selection, Node node) {
    final transaction = editorState.transaction
      ..insertNode(selection.normalized.end.path.next, node)
      ..afterSelection = selection;
    return editorState.apply(transaction);
  }

  Future<void> _setBlock(
    Selection selection,
    TomRichTextBlock block,
    int level,
  ) {
    final type = _blockTypes.entries
        .firstWhere((entry) => entry.value == block)
        .key;
    return editorState.formatNode(
      selection,
      (node) => node.copyWith(
        type: type,
        attributes: {
          // The text is the block's; what kind of block it is, is what
          // changes. A block with no text keeps none.
          blockComponentDelta: (node.delta ?? Delta()).toJson(),
          blockComponentBackgroundColor:
              node.attributes[blockComponentBackgroundColor],
          blockComponentTextDirection:
              node.attributes[blockComponentTextDirection],
          if (block == TomRichTextBlock.heading) HeadingBlockKeys.level: level,
          if (block == TomRichTextBlock.todoList)
            TodoListBlockKeys.checked:
                node.attributes[TodoListBlockKeys.checked] ?? false,
          // A block that was a code block keeps its language; one that was
          // not starts plain. The language is chosen on the block.
          if (block == TomRichTextBlock.code)
            tomCodeBlockLanguageKey: tomCodeBlockLanguageOf(node),
        },
      ),
    );
  }

  @override
  void dispose() {
    editorState.selectionNotifier.removeListener(_onSelection);
    super.dispose();
  }
}
