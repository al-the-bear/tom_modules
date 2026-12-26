import 'dart:async';
import 'dart:math';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthorization, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

import '../blocks/block_plugin.dart';
import '../blocks/code_block.dart';
import '../blocks/page_break_block.dart';
import '../commands/commands.dart';
import '../commands/controller.dart';
import 'editor_state.dart';
import 'editor_style.dart';

/// A rich-text editor over `appflowy_editor`, editing text its host stores.
///
/// The host keeps the text; the editor holds a copy it reads with [read] and
/// hands every change back through [write]. Five properties are the design.
///
/// **It keeps one history, the host's.** The editor package records every
/// transaction on an `UndoManager` of its own and answers Cmd/Ctrl+Z from it,
/// which beside the host's history would be a second one: it rewinds the
/// editor's copy out of step with what the host stores, and it cannot know
/// what the host grouped with a write. So the editor's state is a
/// [TomRichTextEditorState], which records nothing, and the package's undo
/// and redo shortcuts are replaced by [commandShortcutsFor]'s, which call
/// [onUndo] and [onRedo]. The reversal is then a write the editor did not
/// make, and the reload below shows it; the caret is put back where it can
/// be ([tomRichTextSelectionAfterReload]) and the editor keeps the focus, so
/// typing goes on after an undo. Without [onUndo] the keys are left
/// unhandled and pass to the application around the editor.
///
/// **Every transaction is written through**, not debounced. A debounce buys a
/// tidier history and pays for it with a window in which the editor holds
/// text the host does not: a save landing inside that window writes text
/// missing the last few seconds of typing.
///
/// **It reloads when the stored text changes underneath it.** The editor owns
/// a copy, so a write from anywhere else — the host's undo, a merge, a
/// program — would leave it showing text the host no longer holds. On every
/// rebuild it compares [source] with what it last wrote and reloads when they
/// differ.
///
/// **It ships no formatting tool bar.** A host shows one where it wants —
/// [TomRichTextToolbar] is one — and the editor hands it a
/// [TomRichTextCommandSink] through [onCommandSink] once it has a selection.
/// Keyboard shortcuts are not a tool bar and are left on.
///
/// **It requires a bounded height**: `AppFlowyEditor` stands up an `Overlay`
/// of its own for its floating menus, and an overlay asserts on infinite
/// constraints whatever `shrinkWrap` says.
///
/// Its grade is `editor.richTextView`: `read` shows the text and edits
/// nothing, `none` builds nothing.
class TomRichTextEditor extends TomStatefulWidget {
  TomRichTextEditor({
    super.key,
    required this.identity,
    required this.read,
    required this.source,
    this.write,
    this.readOnly = false,
    this.plugins = const [],
    this.onUndo,
    this.onRedo,
    this.onBlockSelected,
    this.onCommandSink,
    this.initialBlockId,
  });

  /// What the editor edits, by identity: a different value reloads it as
  /// another text.
  final Object identity;

  /// The document of the stored text. A [FormatException] or [StateError]
  /// says it cannot be read; the editor then shows why and edits nothing.
  final Document Function() read;

  /// The stored text now, compared with what the editor last wrote to tell a
  /// write from elsewhere.
  final Object? Function() source;

  /// Stores [Document] and answers whether the stored text changed; null:
  /// nothing is written.
  final bool Function(Document document)? write;

  /// No editing at all. A grade below `full` of `editor.richTextView` makes
  /// the editor read-only too.
  final bool readOnly;

  /// The blocks the host adds.
  final List<TomRichTextBlockPlugin> plugins;

  /// The host's undo and redo, which the editor's undo and redo keys call.
  final FutureOr<void> Function()? onUndo;
  final FutureOr<void> Function()? onRedo;

  /// The id of the block the selection starts in, or null without one —
  /// where a host anchors what refers to a place in the text.
  final ValueChanged<String?>? onBlockSelected;

  /// The editor as a tool bar commands it, handed over once it has a
  /// selection and taken back (null) when it goes away.
  final ValueChanged<TomRichTextCommandSink?>? onCommandSink;

  /// The block the editor opens on, by the id [onBlockSelected] reports: the
  /// selection is put at its start when the text is first loaded, without
  /// taking the keyboard focus — where a host brings back the place a user
  /// left. An id the text does not have is ignored.
  final String? initialBlockId;

  /// The key of the undo shortcut [commandShortcutsFor] binds.
  @visibleForTesting
  static const undoShortcutKey = 'tom.richText.undo';

  /// The key of the redo shortcut [commandShortcutsFor] binds.
  @visibleForTesting
  static const redoShortcutKey = 'tom.richText.redo';

  /// The editor's command shortcuts: the package's standard set with its
  /// undo and redo replaced by two that call [reverse] — with `false` for an
  /// undo and `true` for a redo — and answer with its result. [texts]
  /// words their descriptions.
  ///
  /// Both platform spellings are bound on every platform: Ctrl-Z and Cmd-Z
  /// undo; Ctrl-Shift-Z, Cmd-Shift-Z and Ctrl-Y redo. An editor that answered
  /// one spelling where the application answers both would send the other
  /// past itself to a different handler.
  static List<CommandShortcutEvent> commandShortcutsFor(
    KeyEventResult Function(bool redo) reverse,
    TomTexts texts,
  ) => [
    CommandShortcutEvent(
      key: undoShortcutKey,
      getDescription: () => texts.text('editor.undoMessage.text'),
      command: 'ctrl+z,cmd+z',
      handler: (_) => reverse(false),
    ),
    CommandShortcutEvent(
      key: redoShortcutKey,
      getDescription: () => texts.text('editor.redoMessage.text'),
      command: 'ctrl+shift+z,cmd+shift+z,ctrl+y',
      handler: (_) => reverse(true),
    ),
    for (final event in standardCommandShortcutEvents)
      if (event.key != undoCommand.key && event.key != redoCommand.key) event,
  ];

  /// The menu entries of the editor package that make blocks the editor does
  /// not draw: its image entry makes an `image` block of its own.
  static const _imageKeyword = 'image';

  /// The entries of the "/" menu: the package's own, without its image entry,
  /// and the plugins' while the editor can be edited.
  static List<SelectionMenuItem> menuItemsFor(
    List<TomRichTextBlockPlugin> plugins, {
    required bool editable,
  }) => [
    for (final item in standardSelectionMenuItems)
      if (!item.keywords.contains(_imageKeyword)) item,
    if (editable)
      for (final plugin in plugins) ...plugin.menuItems,
  ];

  @override
  State<TomRichTextEditor> createState() => _TomRichTextEditorState();
}

class _TomRichTextEditorState extends TomState<TomRichTextEditor> {
  late final TomTexts _texts = TomTexts(widget.constructionScope);

  /// The element whose grade governs editing.
  late final String _viewPath = TomCtr.resolvePath(
    'editor.richTextView',
    widget.constructionScope,
  )!;

  late EditorState _editorState;

  /// The command shortcuts, built once: their handlers read the host's
  /// callbacks at the keystroke, so a new callback needs no rebuild.
  late final List<CommandShortcutEvent> _commands =
      TomRichTextEditor.commandShortcutsFor(_reverse, _texts);

  /// The editor as a tool bar commands it; null for a read-only or
  /// unreadable text, which has nothing to format.
  TomRichTextController? _sink;
  bool _registered = false;

  /// Why the text could not be read, or null when it was.
  String? _unreadable;
  StreamSubscription<EditorTransactionValue>? _transactions;

  /// What the editor last wrote, so an incoming source that differs is known
  /// to have come from somewhere else.
  Object? _written;

  /// Set while [_writeBack] runs, because the host's store answers a write
  /// with a rebuild — and reloading from our own write would drop the caret.
  bool _writing = false;

  /// Whether the editor was editable when it last loaded.
  bool _loadedEditable = false;

  bool get _editable =>
      !widget.readOnly &&
      widget.write != null &&
      TomAuthorization.resolveAuth(_viewPath).isInteractive;

  @override
  void initState() {
    super.initState();
    _load();
    _openOn(widget.initialBlockId);
  }

  /// Puts the selection at the start of the block [blockId], when the text
  /// has it.
  void _openOn(String? blockId) {
    if (blockId == null || _unreadable != null) return;
    final node = _nodeWithId(_editorState.document.root, blockId);
    if (node == null) return;
    _editorState.selection = Selection.collapsed(Position(path: node.path));
  }

  static Node? _nodeWithId(Node node, String id) {
    if (node.id == id) return node;
    for (final child in node.children) {
      final found = _nodeWithId(child, id);
      if (found != null) return found;
    }
    return null;
  }

  @override
  void didUpdateWidget(TomRichTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity) {
      _dispose();
      _load();
      return;
    }
    // The editor became editable or stopped being so (the host's `readOnly`,
    // a `write` given or taken): its write-back and its command sink are set
    // up when it loads, so it loads again — with the caret, when the
    // keyboard is in it.
    if (_editable != _loadedEditable) {
      final previous = _editorState.selection;
      final focused =
          previous != null && tomFocusedEditingSurface(within: context) != null;
      _dispose();
      _load();
      if (focused) _restoreAfterReload(previous);
      return;
    }
    if (_writing) return;
    if (const DeepCollectionEquality().equals(widget.source(), _written)) {
      return;
    }
    // Somebody else wrote the text. Reload rather than merge: the editor
    // holds a copy, so the stored text is the authority.
    //
    // Except the caret. An undo pressed inside the editor is such a write,
    // and the reload stands up a new keyboard service with a new focus node:
    // without this the user's own Ctrl-Z would drop the focus and the caret.
    // The selection is kept only when the keyboard really is in this editor
    // — an undo from a tool bar blurred it, and the button keeps the focus.
    final previous = _editorState.selection;
    final focused =
        previous != null && tomFocusedEditingSurface(within: context) != null;
    _dispose();
    _load();
    if (focused) _restoreAfterReload(previous);
  }

  /// Puts the caret back after a reload, where
  /// [tomRichTextSelectionAfterReload] says it can go, and with it the focus.
  ///
  /// After the frame, because the reloaded editor's keyboard service is built
  /// by it, and the service is what turns a `uiEvent` selection into a focus
  /// request and an attached text input.
  void _restoreAfterReload(Selection previous) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _unreadable != null) return;
      final selection = tomRichTextSelectionAfterReload(
        previous,
        _editorState.document,
      );
      if (selection == null) return;
      unawaited(
        _editorState.updateSelectionWithReason(
          selection,
          reason: SelectionUpdateReason.uiEvent,
        ),
      );
    });
  }

  /// Answers an undo or redo key: hands it to the host, or leaves it
  /// unhandled where the host gave none, so that it reaches the application.
  KeyEventResult _reverse(bool redo) {
    final call = redo ? widget.onRedo : widget.onUndo;
    if (call == null) return KeyEventResult.ignored;
    unawaited(Future.sync(call));
    return KeyEventResult.handled;
  }

  void _load() {
    final Document document;
    try {
      document = widget.read();
      _unreadable = null;
    } on Object catch (error) {
      if (error is! StateError && error is! FormatException) rethrow;
      // **Never an editable blank.** Standing up a blank editor over text it
      // cannot read would be a data-loss trap: the first keystroke writes
      // the blank document back and the stored text is gone, with the write
      // looking exactly like an ordinary edit. So the reason is shown and
      // nothing is opened.
      _unreadable = error is StateError
          ? error.message
          : (error as FormatException).message;
      _editorState = EditorState.blank();
      _written = null;
      return;
    }
    _editorState = TomRichTextEditorState(document: document);
    _written = _copy(widget.source());
    _loadedEditable = _editable;
    _editorState.selectionNotifier.addListener(_reportSelection);
    if (_editable) {
      _sink = TomRichTextController(_editorState);
      // **`TransactionTime.after` only.** `transactionStream` emits twice for
      // one transaction — before it is applied and after — and a listener
      // that ignores the time writes back both times. The `before` write
      // stores a document the user has not edited yet (the load's freshly
      // minted block ids, stored for the first time), so one keystroke would
      // cost two writes and two presses of undo.
      _transactions = _editorState.transactionStream
          .where((value) => value.$1 == TransactionTime.after)
          .listen((_) => _writeBack());
    }
  }

  /// A deep copy of what the host stores, so a later change to the stored
  /// value in place is still seen as a change.
  static Object? _copy(Object? value) => switch (value) {
    Map() => {for (final entry in value.entries) entry.key: _copy(entry.value)},
    List() => [for (final item in value) _copy(item)],
    _ => value,
  };

  /// Reports the block the selection starts in.
  ///
  /// The **start** of the selection, not its end: a range spanning three
  /// paragraphs has to name one of them, and the one the user began at is
  /// the one they were pointing at.
  void _reportSelection() {
    final selection = _editorState.selectionNotifier.value;
    // A tool bar commands the editor from its first selection on. Not
    // withdrawn when the selection goes — that is what happens when the tool
    // bar is pointed at.
    final sink = _sink;
    if (selection != null && sink != null && !_registered) {
      _registered = true;
      widget.onCommandSink?.call(sink);
    }
    final report = widget.onBlockSelected;
    if (report == null) return;
    if (selection == null) {
      report(null);
      return;
    }
    report(_editorState.document.nodeAtPath(selection.start.path)?.id);
  }

  void _writeBack() {
    final write = widget.write;
    if (write == null || !_editable) return;
    _writing = true;
    try {
      if (!write(_editorState.document)) return;
      _written = _copy(widget.source());
    } finally {
      _writing = false;
    }
  }

  void _dispose() {
    unawaited(_transactions?.cancel());
    _transactions = null;
    _editorState.selectionNotifier.removeListener(_reportSelection);
    if (_registered) widget.onCommandSink?.call(null);
    _registered = false;
    _sink?.dispose();
    _sink = null;
    _editorState.dispose();
  }

  @override
  void dispose() {
    // Clears the host's selection as the editor goes away, so a closed editor
    // cannot leave an anchor pointing into text nothing is showing.
    widget.onBlockSelected?.call(null);
    _dispose();
    super.dispose();
  }

  /// The character shortcuts: the plugins' entries in the "/" menu, and
  /// Enter inside a code block kept inside it — listed first, because the
  /// package's own Enter would otherwise take every Enter.
  List<CharacterShortcutEvent> _characterShortcuts() => [
    tomInsertNewLineInCodeBlock,
    for (final event in standardCharacterShortcutEvents)
      if (event.character == slashCommand.character)
        customSlashCommand(
          TomRichTextEditor.menuItemsFor(widget.plugins, editable: _editable),
        )
      else
        event,
  ];

  @override
  Widget buildContent(BuildContext context) {
    if (!TomAuthorization.resolveAuth(_viewPath).isVisible) {
      return const SizedBox.shrink();
    }
    final unreadable = _unreadable;
    if (unreadable != null) return _UnreadableText(message: unreadable);
    // Marked as a rich-text editing surface, so a host can tell the keyboard
    // is in a text and hand it the clipboard commands, which the editor's
    // own command events perform against its own selection.
    return TomEditingSurface(
      kind: TomEditingSurfaceKind.richText,
      // Read-only, the text is still selected and copied: the surface
      // performs the reading commands and refuses cut and paste.
      perform: _editable ? _perform : _performReading,
      child: _editor(),
    );
  }

  /// The commands that leave the text as it is, for a read-only editor.
  bool _performReading(TomEditingCommand command) => switch (command) {
    TomEditingCommand.copy || TomEditingCommand.selectAll => _perform(command),
    TomEditingCommand.cut || TomEditingCommand.paste => false,
  };

  bool _perform(TomEditingCommand command) {
    final event = switch (command) {
      TomEditingCommand.cut => cutCommand,
      TomEditingCommand.copy => copyCommand,
      TomEditingCommand.paste => pasteCommand,
      TomEditingCommand.selectAll => selectAllCommand,
    };
    return event.handler(_editorState) == KeyEventResult.handled;
  }

  Widget _editor() {
    final scope = widget.constructionScope;
    // The page margin follows the width: 100 px is a page's margin on a wide
    // desktop and most of a phone's width, so it shrinks continuously to
    // 16 px as the pane narrows, and a resize never jumps.
    return LayoutBuilder(
      builder: (context, constraints) => scope.runInScope(
        () => TomLegacyMaterialHost(
          child: AppFlowyEditor(
            key: ValueKey(widget.identity),
            editorState: _editorState,
            editable: _editable,
            // Every colour and the font come from the theme: the package's
            // own default is black text, invisible on a dark surface.
            editorStyle: tomRichTextEditorStyle(
              Theme.of(context),
              padding: EdgeInsets.symmetric(
                horizontal: tomRichTextEditorMargin(constraints.maxWidth),
              ),
              // The editor paints its own text and does not read MediaQuery,
              // so the user's text scale reaches it only through this field.
              textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
            ),
            characterShortcutEvents: _characterShortcuts(),
            commandShortcutEvents: _commands,
            blockComponentBuilders: {
              ...standardBlockComponentBuilderMap,
              // The todo checkbox and quote bar in the theme's colours.
              ...tomRichTextThemedBlockBuilders(
                Theme.of(context),
                textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
              ),
              // The two blocks the editor package does not draw. Without them
              // a stored one is the package's generic placeholder, and the
              // tool bar has nothing to make.
              tomCodeBlockNodeType: TomCodeBlockComponentBuilder(
                configuration: standardBlockComponentConfiguration,
              ),
              tomPageBreakNodeType: TomPageBreakBlockComponentBuilder(
                configuration: standardBlockComponentConfiguration,
              ),
              for (final plugin in widget.plugins) plugin.type: plugin.builder,
            },
          ),
        ),
      ),
    );
  }
}

/// The editor's horizontal page margin for a text [width] wide.
///
/// 100 px — `EditorStyle.desktop`'s own — from 840 px up, 16 px at 672 px
/// and below, and the line between: the margin gives way before the text
/// column does, and never by a step.
double tomRichTextEditorMargin(double width) {
  if (!width.isFinite) return _wideMargin;
  return ((width - _textColumn) / 2).clamp(_narrowMargin, _wideMargin);
}

const double _wideMargin = 100;
const double _narrowMargin = 16;

/// The text column the margin yields to: below this plus two narrow margins
/// the text is as narrow as the pane, margins and all.
const double _textColumn = 640;

/// Where the caret goes after the editor reloads over [document], given the
/// selection [previous] it had before — or null when the document has no
/// block to put it in.
///
/// The decision, in order:
///
/// - **The block is still there.** A text block keeps the caret at its
///   offset, clamped to the text it now holds; a range stays a range when its
///   end is also still there and in reach, and collapses to its start when it
///   is not. A block without text — a divider, a plugin's block — is selected
///   whole, as the editor selects it.
/// - **The block is gone** — an undo of its insertion, say. The caret goes to
///   the end of the nearest text block before it, which is where the user was
///   typing from; with none before it, to the start of the first block.
Selection? tomRichTextSelectionAfterReload(
  Selection previous,
  Document document,
) {
  final node = document.nodeAtPath(previous.start.path);
  if (node != null) {
    final delta = node.delta;
    if (delta == null) {
      return Selection.single(path: node.path, startOffset: 0, endOffset: 1);
    }
    final start = Position(
      path: node.path,
      offset: min(previous.start.offset, delta.length),
    );
    if (previous.isCollapsed) return Selection.collapsed(start);
    final endDelta = document.nodeAtPath(previous.end.path)?.delta;
    return endDelta != null && previous.end.offset <= endDelta.length
        ? Selection(start: start, end: previous.end)
        : Selection.collapsed(start);
  }
  for (
    var path = _pathBefore(previous.start.path);
    path != null;
    path = _pathBefore(path)
  ) {
    final delta = document.nodeAtPath(path)?.delta;
    if (delta != null) {
      return Selection.collapsed(Position(path: path, offset: delta.length));
    }
  }
  final first = document.root.children.firstOrNull;
  return first == null ? null : Selection.collapsed(Position(path: first.path));
}

/// The path before [path] in a walk back: the previous sibling, else the
/// parent, else null at the first root block.
List<int>? _pathBefore(List<int> path) {
  if (path.isEmpty) return null;
  if (path.last > 0) {
    return [...path.sublist(0, path.length - 1), path.last - 1];
  }
  final parent = path.sublist(0, path.length - 1);
  return parent.isEmpty ? null : parent;
}

/// Text the editor could not read, shown rather than opened.
class _UnreadableText extends TomStatelessWidget {
  _UnreadableText({required this.message});

  final String message;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TomText(
            tomId: 'editor.unreadableText',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          // Why the text could not be read: the reader's own words, data.
          SelectableText(message, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          TomText(
            tomId: 'editor.repairText',
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}
