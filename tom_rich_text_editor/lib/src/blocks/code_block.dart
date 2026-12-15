/// The `code` block in the editor: monospaced, literal, **never executed**.
///
/// The editor package ships no code block of its own — its `code` support is
/// a markdown parser and nothing that draws — so one that is stored would be
/// drawn by the package's generic placeholder, and the formatting commands
/// could not make one. This is the component, and it is deliberately plain: a
/// monospaced text body over a tinted box, a language label, and no
/// highlighting and no Run affordance.
///
/// **The language is chosen on the block**, from the menu its label opens,
/// not by a formatting command: `language` is an attribute of one block, and
/// a command acts on a selection. The menu offers a fixed list rather than a
/// text field, because a field inside the editor competes with the editor's
/// own keyboard service for focus and IME input, and because the stored value
/// only ever labels. A stored value outside the list is shown as it is and
/// kept until another is chosen: an unknown value is preserved. The choice is
/// one transaction, so the host stores it as one write, like typing.
library;

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// The node type of a code block.
const String tomCodeBlockNodeType = 'code';

/// The attribute holding a code block's language. `''` is "none".
const String tomCodeBlockLanguageKey = 'language';

/// Code-node attribute on a document made from a Markdown file: the block is
/// source the editor shows but does not edit, and its value — the name of a
/// [TomMarkdownVerbatim] — says which.
const String tomMarkdownVerbatimKey = 'markdown_verbatim';

/// The languages the block's menu offers. `''` is "none"; it is listed so a
/// block can be taken back to plain.
const List<String> tomCodeBlockLanguages = [
  '',
  'dart',
  'yaml',
  'json',
  'markdown',
  'html',
  'css',
  'javascript',
  'typescript',
  'python',
  'shell',
  'sql',
];

/// The `language` a code [node] carries, `''` when none or not a string.
String tomCodeBlockLanguageOf(Node node) {
  final raw = node.attributes[tomCodeBlockLanguageKey];
  return raw is String ? raw : '';
}

/// Enter inside a code block puts a newline **into the block**, where in
/// every other text block it starts a new one — code is lines, and a block
/// per line would be a block per statement.
///
/// Listed before the package's `insertNewLine`, which it defers to for any
/// other block by returning false. Shift+Enter is left to the package, whose
/// handling of it is already "a newline in this block".
final CharacterShortcutEvent tomInsertNewLineInCodeBlock =
    CharacterShortcutEvent(
      key: 'tom.richText.codeBlockNewline',
      character: '\n',
      handler: (editorState) async {
        final selection = editorState.selection?.normalized;
        if (selection == null) return false;
        final node = editorState.getNodeAtPath(selection.start.path);
        if (node == null || node.type != tomCodeBlockNodeType) return false;
        if (!selection.isCollapsed) {
          await editorState.deleteSelection(selection);
        }
        await editorState.insertTextAtCurrentSelection('\n');
        return true;
      },
    );

/// What a verbatim code block of a Markdown document holds: source the
/// editor shows as it was written, named by its label.
enum TomMarkdownVerbatim {
  /// YAML front matter at the start of the file.
  frontMatter,

  /// An HTML comment.
  htmlComment,

  /// Markdown the editor cannot draw.
  markdown;

  /// The kind a node's [tomMarkdownVerbatimKey] names, or null when it names
  /// none.
  static TomMarkdownVerbatim? of(Object? raw) {
    for (final kind in values) {
      if (kind.name == raw) return kind;
    }
    return null;
  }
}

/// Draws [tomCodeBlockNodeType] blocks. Its texts are read under the scope
/// it is constructed in, which the editor sets to this package's.
class TomCodeBlockComponentBuilder extends BlockComponentBuilder {
  TomCodeBlockComponentBuilder({super.configuration})
    : scope = TomScope.current;

  /// The scope the block's texts are read under.
  final TomScope scope;

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    final node = blockComponentContext.node;
    return TomCodeBlockComponentWidget(
      key: node.key,
      node: node,
      scope: scope,
      configuration: configuration,
      showActions: showActions(node),
      actionBuilder: (context, state) =>
          actionBuilder(blockComponentContext, state),
      actionTrailingBuilder: (context, state) =>
          actionTrailingBuilder(blockComponentContext, state),
    );
  }

  @override
  BlockComponentValidate get validate =>
      (node) => node.delta != null;
}

class TomCodeBlockComponentWidget extends BlockComponentStatefulWidget {
  const TomCodeBlockComponentWidget({
    super.key,
    required super.node,
    required this.scope,
    super.showActions,
    super.actionBuilder,
    super.actionTrailingBuilder,
    super.configuration = const BlockComponentConfiguration(),
  });

  /// The scope the block's texts are read under.
  final TomScope scope;

  @override
  State<TomCodeBlockComponentWidget> createState() =>
      _TomCodeBlockComponentWidgetState();
}

class _TomCodeBlockComponentWidgetState
    extends State<TomCodeBlockComponentWidget>
    with
        SelectableMixin,
        DefaultSelectableMixin,
        BlockComponentConfigurable,
        BlockComponentBackgroundColorMixin,
        BlockComponentTextDirectionMixin {
  @override
  final forwardKey = GlobalKey(debugLabel: 'flowy_rich_text');

  @override
  GlobalKey<State<StatefulWidget>> get containerKey => widget.node.key;

  @override
  GlobalKey<State<StatefulWidget>> blockComponentKey = GlobalKey(
    debugLabel: tomCodeBlockNodeType,
  );

  @override
  BlockComponentConfiguration get configuration => widget.configuration;

  @override
  Node get node => widget.node;

  @override
  late final editorState = Provider.of<EditorState>(context, listen: false);

  /// The language, as one transaction: the host stores it as one write.
  Future<void> _setLanguage(String language) => editorState.apply(
    editorState.transaction
      ..updateNode(node, {tomCodeBlockLanguageKey: language}),
  );

  @override
  Widget build(BuildContext context) =>
      widget.scope.runInScope(() => _build(context));

  Widget _build(BuildContext context) {
    final textDirection = calculateTextDirection(
      layoutDirection: Directionality.maybeOf(context),
    );
    final theme = Theme.of(context);
    final language = tomCodeBlockLanguageOf(node);
    final verbatim = node.attributes[tomMarkdownVerbatimKey];

    // Source a Markdown file carries that the editor shows but does not edit:
    // drawn as text the caret passes over but does not stop in.
    if (verbatim is String) {
      final labelStyle = theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      );
      return Container(
        key: blockComponentKey,
        padding: padding,
        child: Container(
          key: const Key('tom-markdown-verbatim'),
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: .5,
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              switch (TomMarkdownVerbatim.of(verbatim)) {
                TomMarkdownVerbatim.frontMatter => TomText(
                  tomId: 'codeBlock.frontMatterText',
                  style: labelStyle,
                ),
                TomMarkdownVerbatim.htmlComment => TomText(
                  tomId: 'codeBlock.htmlCommentText',
                  style: labelStyle,
                ),
                _ => TomText(
                  tomId: 'codeBlock.verbatimMarkdownText',
                  style: labelStyle,
                ),
              },
              const SizedBox(height: 4),
              // appflowy's rich text, so the caret can pass through the
              // block — the editor's arrow keys measure every block they
              // cross — while the editable view never leaves it here
              // (TomMarkdownWysiwyg keeps the selection out).
              AppFlowyRichText(
                key: forwardKey,
                delegate: this,
                node: widget.node,
                editorState: editorState,
                textSpanDecorator: (textSpan) => textSpan.updateTextStyle(
                  textStyleWithTextSpan(textSpan: textSpan).copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                cursorColor: editorState.editorStyle.cursorColor,
                selectionColor: editorState.editorStyle.selectionColor,
                cursorWidth: editorState.editorStyle.cursorWidth,
              ),
            ],
          ),
        ),
      );
    }

    Widget child = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _LanguageMenu(
                language: language,
                enabled: editorState.editable,
                onChosen: _setLanguage,
              ),
            ],
          ),
          AppFlowyRichText(
            key: forwardKey,
            delegate: this,
            node: widget.node,
            editorState: editorState,
            textAlign: textAlign,
            placeholderText: placeholderText,
            textSpanDecorator: (textSpan) => textSpan.updateTextStyle(
              textStyleWithTextSpan(
                textSpan: textSpan,
              ).copyWith(fontFamily: 'monospace'),
            ),
            placeholderTextSpanDecorator: (textSpan) =>
                textSpan.updateTextStyle(
                  placeholderTextStyleWithTextSpan(textSpan: textSpan),
                ),
            textDirection: textDirection,
            cursorColor: editorState.editorStyle.cursorColor,
            selectionColor: editorState.editorStyle.selectionColor,
            cursorWidth: editorState.editorStyle.cursorWidth,
          ),
        ],
      ),
    );

    child = Container(key: blockComponentKey, padding: padding, child: child);

    child = BlockSelectionContainer(
      node: node,
      delegate: this,
      listenable: editorState.selectionNotifier,
      remoteSelection: editorState.remoteSelections,
      blockColor: editorState.editorStyle.selectionColor,
      supportTypes: const [BlockSelectionType.block],
      child: child,
    );

    if (widget.showActions && widget.actionBuilder != null) {
      child = BlockComponentActionWrapper(
        node: node,
        actionBuilder: widget.actionBuilder!,
        actionTrailingBuilder: widget.actionTrailingBuilder,
        child: child,
      );
    }

    return child;
  }
}

/// The block's language label, which opens the fixed list. The language
/// names are data and shown as they are; "none" and "plain" are texts.
class _LanguageMenu extends TomStatelessWidget {
  _LanguageMenu({
    required this.language,
    required this.enabled,
    required this.onChosen,
  });

  final String language;
  final bool enabled;
  final ValueChanged<String> onChosen;

  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    final style = Theme.of(context).textTheme.labelSmall;
    final choices = [
      ...tomCodeBlockLanguages,
      // A stored value outside the list stays choosable, so that choosing
      // "dart" and then changing one's mind can put it back.
      if (!tomCodeBlockLanguages.contains(language)) language,
    ];
    return TomPopupMenuButton<String>(
      key: const Key('tom-code-block-language'),
      tomId: 'codeBlock.languageSelect',
      enabled: enabled,
      padding: EdgeInsets.zero,
      onSelected: onChosen,
      // The menu is built when it opens, outside the scope: it is entered
      // again so "none" reads its text.
      itemBuilder: (context) => scope.runInScope(
        () => [
          for (final choice in choices)
            if (choice.isEmpty)
              TomCheckedPopupMenuItem(
                key: const Key('tom-code-block-language-none'),
                tomId: 'codeBlock.noLanguageMenuItem',
                value: choice,
                checked: language.isEmpty,
                child: TomText(tomId: 'codeBlock.noLanguageMenuItem'),
              )
            else
              CheckedPopupMenuItem(
                key: Key('tom-code-block-language-$choice'),
                value: choice,
                checked: choice == language,
                child: Text(choice),
              ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: language.isEmpty
            ? TomText(
                key: const Key('tom-code-block-language-label'),
                tomId: 'codeBlock.plainText',
                style: style?.copyWith(fontStyle: FontStyle.italic),
              )
            : Text(
                language,
                key: const Key('tom-code-block-language-label'),
                style: style?.copyWith(fontStyle: FontStyle.italic),
              ),
      ),
    );
  }
}
