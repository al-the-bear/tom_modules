/// The rich-text editor over a plain host that keeps its blocks in memory —
/// no application package: every transaction written through, a write from
/// elsewhere reloaded, the host's undo, the block reported, a plugin's block
/// drawn and its menu entry offered, the grades, and text that cannot be
/// read shown rather than opened.
library;

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';

/// What a host stores: the blocks, and what it was asked to do.
class Store {
  Store(String text)
    : blocks = [
        {
          'type': 'paragraph',
          'id': 'p1',
          'data': {
            'delta': [
              {'insert': text},
            ],
          },
        },
      ];

  List<Object?> blocks;
  int writes = 0;
  int undos = 0;
  final selected = <String?>[];
  TomRichTextCommandSink? sink;

  static const codec = TomRichTextCodec();

  bool write(Document document) {
    final next = codec.blocksFromDocument(document);
    if (const DeepCollectionEquality().equals(next, blocks)) return false;
    blocks = next;
    writes++;
    return true;
  }

  /// The text of the first block.
  String get text => (((blocks.first as Map)['data'] as Map)['delta'] as List)
      .map((op) => (op as Map)['insert'])
      .join();
}

/// A block a host adds: a box with a fixed label, no text.
class BoxBuilder extends BlockComponentBuilder {
  BoxBuilder() : super(configuration: const BlockComponentConfiguration());

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) =>
      _Box(
        node: blockComponentContext.node,
        key: blockComponentContext.node.key,
      );
}

class _Box extends BlockComponentStatelessWidget {
  const _Box({super.key, required super.node})
    : super(configuration: const BlockComponentConfiguration());

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 20, child: Text('host box'));
}

final boxPlugin = TomRichTextBlockPlugin(
  type: 'host_box',
  builder: BoxBuilder(),
  menuItems: [
    SelectionMenuItem(
      getName: () => 'Host box',
      icon: (_, _, _) => const Icon(Icons.square),
      keywords: ['box'],
      handler: (_, _, _) {},
    ),
  ],
);

class Host extends StatefulWidget {
  const Host({
    super.key,
    required this.store,
    this.readOnly = false,
    this.unreadable = false,
    this.scope = 'tom_rich_text_editor',
    this.initialBlockId,
  });

  final Store store;
  final String? initialBlockId;
  final bool readOnly;
  final bool unreadable;
  final String scope;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  /// Rebuilds the host, as a store answering a write from elsewhere does.
  void refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 500,
          child: runInScopePath(
            widget.scope,
            () => TomRichTextEditor(
              identity: 'note',
              read: () => widget.unreadable
                  ? throw StateError(
                      'the stored text is in a dialect '
                      'this editor does not read',
                    )
                  : Store.codec.documentFromBlocks(store.blocks),
              source: () => store.blocks,
              write: widget.readOnly ? null : store.write,
              readOnly: widget.readOnly,
              plugins: [boxPlugin],
              onUndo: () => store.undos++,
              onBlockSelected: store.selected.add,
              onCommandSink: (sink) => store.sink = sink,
              initialBlockId: widget.initialBlockId,
            ),
          ),
        ),
      ),
    );
  }
}

Future<Store> pump(
  WidgetTester tester, {
  String text = 'Hello',
  bool readOnly = false,
  bool unreadable = false,
  String scope = 'tom_rich_text_editor',
  String? initialBlockId,
  List<Object?>? blocks,
}) async {
  final store = Store(text);
  if (blocks != null) store.blocks = blocks;
  await tester.pumpWidget(
    Host(
      store: store,
      readOnly: readOnly,
      unreadable: unreadable,
      scope: scope,
      initialBlockId: initialBlockId,
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

EditorState editorOf(WidgetTester tester) =>
    tester.widget<AppFlowyEditor>(find.byType(AppFlowyEditor)).editorState;

/// Gives the editor the keyboard at the end of the first block — a
/// selection by a UI event, not awaited: its future waits on a frame.
Future<void> focus(WidgetTester tester) async {
  unawaited(
    editorOf(tester).updateSelectionWithReason(
      Selection.collapsed(Position(path: [0], offset: 5)),
      reason: SelectionUpdateReason.uiEvent,
    ),
  );
  await tester.pumpAndSettle();
}

/// Types [text] after the first five characters, the way the input service
/// does: one transaction.
Future<void> type(WidgetTester tester, String text) async {
  await focus(tester);
  final state = editorOf(tester);
  await state.apply(
    state.transaction
      ..insertText(state.document.nodeAtPath([0])!, 5, text)
      ..afterSelection = Selection.collapsed(
        Position(path: [0], offset: 5 + text.length),
      ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a transaction is written through once, with the block id kept', (
    tester,
  ) async {
    final store = await pump(tester);
    await type(tester, ' world');
    expect(store.text, 'Hello world');
    expect(store.writes, 1, reason: 'one transaction, one write');
    expect((store.blocks.first as Map)['id'], 'p1');
  });

  testWidgets('a write from elsewhere is shown', (tester) async {
    final store = await pump(tester);
    store.blocks = Store('Changed elsewhere').blocks;
    tester.state<HostState>(find.byType(Host)).refresh();
    await tester.pumpAndSettle();
    expect(find.text('Changed elsewhere', findRichText: true), findsOneWidget);
    expect(store.writes, 0, reason: 'reloading writes nothing');
  });

  testWidgets('the undo key calls the host; the editor records nothing', (
    tester,
  ) async {
    final store = await pump(tester);
    await type(tester, '!');
    expect(editorOf(tester), isA<TomRichTextEditorState>());
    expect(editorOf(tester).undoManager.undoStack.isEmpty, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(store.undos, 1);
  });

  testWidgets('the block the selection starts in is reported, and a tool bar '
      'sink handed over', (tester) async {
    final store = await pump(tester);
    await focus(tester);
    expect(store.selected.last, 'p1');
    expect(store.sink, isNotNull);
  });

  testWidgets('it opens on the block a host names, without the keyboard; '
      'an id the text does not have is ignored', (tester) async {
    final two = [
      ...Store('First').blocks,
      {
        'type': 'paragraph',
        'id': 'p2',
        'data': {
          'delta': [
            {'insert': 'Second'},
          ],
        },
      },
    ];
    final store = await pump(tester, blocks: two, initialBlockId: 'p2');
    expect(editorOf(tester).selection?.start.path, [1]);
    expect(store.selected.last, 'p2');
    expect(
      tester.testTextInput.hasAnyClients,
      isFalse,
      reason: 'the keyboard stays where it was',
    );
    expect(store.writes, 0, reason: 'opening on a block writes nothing');

    await tester.pumpWidget(const SizedBox());
    final other = await pump(tester, initialBlockId: 'gone');
    expect(editorOf(tester).selection, isNull);
    expect(other.selected, isEmpty);
  });

  testWidgets('a plugin\'s block is drawn and its menu entry offered while '
      'the editor can be edited', (tester) async {
    final store = await pump(tester);
    store.blocks = [
      ...store.blocks,
      {'type': 'host_box', 'id': 'b1'},
    ];
    tester.state<HostState>(find.byType(Host)).refresh();
    await tester.pumpAndSettle();
    expect(find.text('host box'), findsOneWidget);
    final names = [
      for (final item in TomRichTextEditor.menuItemsFor([
        boxPlugin,
      ], editable: true))
        item.name,
    ];
    expect(names, contains('Host box'));
    expect(names.where((n) => n.toLowerCase().contains('image')), isEmpty);
    expect(
      TomRichTextEditor.menuItemsFor([
        boxPlugin,
      ], editable: false).map((item) => item.name),
      isNot(contains('Host box')),
    );
  });

  testWidgets('read-only: the text is shown and nothing is written', (
    tester,
  ) async {
    final store = await pump(tester, readOnly: true);
    expect(editorOf(tester).editable, isFalse);
    expect(store.sink, isNull);
  });

  testWidgets('text that cannot be read is shown, not opened', (tester) async {
    await pump(tester, unreadable: true);
    expect(find.byType(AppFlowyEditor), findsNothing);
    expect(
      find.text('This text cannot be opened for editing.'),
      findsOneWidget,
    );
    expect(find.textContaining('dialect'), findsOneWidget);
  });

  group('grades', () {
    testWidgets('read: shown, not editable, no sink', (tester) async {
      await withAuthGrades(
        {'tom_rich_text_editor.editor.richTextView': TomAuthState.read},
        () async {
          final store = await pump(tester);
          expect(editorOf(tester).editable, isFalse);
          expect(store.sink, isNull);
        },
      );
    });

    testWidgets('none: not built', (tester) async {
      await withAuthGrades(
        {'tom_rich_text_editor.editor.richTextView': TomAuthState.none},
        () async {
          await pump(tester);
          expect(find.byType(AppFlowyEditor), findsNothing);
        },
      );
    });

    testWidgets('disabled: shown inactive', (tester) async {
      await withAuthGrades(
        {'tom_rich_text_editor.editor.richTextView': TomAuthState.disabled},
        () async {
          await pump(tester);
          expect(editorOf(tester).editable, isFalse);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, it reads its texts there', (
    tester,
  ) async {
    PackageTexts.load('tom_rich_text_editor').install('app.notes');
    await pump(tester, unreadable: true, scope: 'app.notes');
    expect(
      find.text('This text cannot be opened for editing.'),
      findsOneWidget,
    );
  });
}
