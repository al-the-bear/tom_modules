/// The codec's ids and normalization, the tool bar commanding an editor
/// through its controller (and its grades), and the code and page-break
/// blocks the editor draws.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_rich_text_editor/tom_rich_text_editor.dart';

const codec = TomRichTextCodec();

Map<String, Object?> paragraph(String id, List<Map<String, Object?>> delta) => {
  'type': 'paragraph',
  'id': id,
  'data': {'delta': delta},
};

/// An editor over [blocks] with a tool bar above it, both in the package's
/// scope; answers the stored blocks as they are written.
class Rig {
  List<Object?> blocks;
  TomRichTextCommandSink? sink;
  Rig(this.blocks);
}

Future<Rig> pumpRig(WidgetTester tester, List<Object?> blocks) async {
  final rig = Rig(blocks);
  await tester.pumpWidget(
    StatefulBuilder(
      builder: (context, setState) => MaterialApp(
        home: Scaffold(
          body: runInScopePath(
            'tom_rich_text_editor',
            () => Column(
              children: [
                TomRichTextToolbar(sink: rig.sink),
                SizedBox(
                  height: 400,
                  child: TomRichTextEditor(
                    identity: 'text',
                    read: () => codec.documentFromBlocks(rig.blocks),
                    source: () => rig.blocks,
                    write: (document) {
                      rig.blocks = codec.blocksFromDocument(document);
                      return true;
                    },
                    onCommandSink: (sink) => setState(() => rig.sink = sink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return rig;
}

EditorState editorOf(WidgetTester tester) =>
    tester.widget<AppFlowyEditor>(find.byType(AppFlowyEditor)).editorState;

/// Selects [start] to [end] of the first block, by a UI event (not awaited:
/// its future waits on a frame).
Future<void> select(WidgetTester tester, int start, int end) async {
  unawaited(
    editorOf(tester).updateSelectionWithReason(
      Selection.single(path: [0], startOffset: start, endOffset: end),
      reason: SelectionUpdateReason.uiEvent,
    ),
  );
  await tester.pumpAndSettle();
}

IconButton control(WidgetTester tester, String key) =>
    tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(Key('tom-format-$key')),
        matching: find.byType(IconButton),
      ),
    );

void main() {
  group('codec', () {
    test('every block keeps its id across a write and a read', () {
      final document = codec.documentFromBlocks([
        paragraph('a1', [
          {'insert': 'One'},
        ]),
        paragraph('a2', [
          {'insert': 'Two'},
        ]),
      ]);
      expect([for (final n in document.root.children) n.id], ['a1', 'a2']);
      final stored = codec.blocksFromDocument(document);
      expect([for (final b in stored) (b as Map)['id']], ['a1', 'a2']);
    });

    test(
      'a block stored without an id gets one, which the next write keeps',
      () {
        final document = codec.documentFromBlocks([
          {
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': 'x'},
              ],
            },
          },
        ]);
        final id = (codec.blocksFromDocument(document).single as Map)['id'];
        expect(id, isA<String>());
        expect(document.root.children.single.id, id);
      },
    );

    test('deltas are normalized: same-attribute runs merge, empty runs go, '
        'unknown attributes are kept', () {
      expect(
        tomRichTextNormalizeDelta([
          {'insert': 'a'},
          {'insert': 'b', 'attributes': <String, Object?>{}},
          {'insert': ''},
          {
            'insert': 'c',
            'attributes': {'bold': true, 'later_mark': 1},
          },
          {
            'insert': 'd',
            'attributes': {'bold': true, 'later_mark': 1},
          },
        ]),
        [
          {'insert': 'ab'},
          {
            'insert': 'cd',
            'attributes': {'bold': true, 'later_mark': 1},
          },
        ],
      );
    });
  });

  group('tool bar', () {
    testWidgets('with no body every control is disabled, not absent', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: runInScopePath(
              'tom_rich_text_editor',
              () => TomRichTextToolbar(sink: null),
            ),
          ),
        ),
      );
      for (final key in ['bold', 'italic', 'link', 'divider', 'page-break']) {
        expect(control(tester, key).onPressed, isNull, reason: key);
      }
      expect(find.byTooltip('Bold'), findsOneWidget);
    });

    testWidgets('Bold makes the selected text bold in what is stored, and '
        'shows on', (tester) async {
      final rig = await pumpRig(tester, [
        paragraph('p1', [
          {'insert': 'Hello world'},
        ]),
      ]);
      await select(tester, 0, 5);
      expect(rig.sink, isA<TomRichTextController>());
      await tester.tap(find.byKey(const Key('tom-format-bold')));
      await tester.pumpAndSettle();
      final delta =
          ((rig.blocks.single as Map)['data'] as Map)['delta'] as List;
      expect(delta.first, {
        'insert': 'Hello',
        'attributes': {'bold': true},
      });
      expect(rig.sink!.state.marks, contains(TomRichTextMark.bold));
    });

    testWidgets(
      'a page break is put after the block and drawn with its label',
      (tester) async {
        final rig = await pumpRig(tester, [
          paragraph('p1', [
            {'insert': 'Hello'},
          ]),
        ]);
        await select(tester, 0, 5);
        await tester.tap(find.byKey(const Key('tom-format-page-break')));
        await tester.pumpAndSettle();
        expect(
          [for (final b in rig.blocks) (b as Map)['type']],
          ['paragraph', tomPageBreakNodeType],
        );
        expect(find.text('page break'), findsOneWidget);
      },
    );

    testWidgets('the block menu offers paragraph, six headings and quote', (
      tester,
    ) async {
      await pumpRig(tester, [
        paragraph('p1', [
          {'insert': 'Hello'},
        ]),
      ]);
      await select(tester, 0, 5);
      await tester.tap(find.byKey(const Key('tom-format-block')));
      await tester.pumpAndSettle();
      expect(find.text('Paragraph'), findsOneWidget);
      expect(find.text('Heading 3'), findsOneWidget);
      await tester.tap(find.text('Heading 2'));
      await tester.pumpAndSettle();
      expect(editorOf(tester).document.root.children.first.type, 'heading');
    });

    group('grades', () {
      testWidgets('none: the tool bar is not built', (tester) async {
        await withAuthGrades(
          {'tom_rich_text_editor.toolbar.formattingPanel': TomAuthState.none},
          () async {
            await pumpRig(tester, [
              paragraph('p1', [
                {'insert': 'Hello'},
              ]),
            ]);
            expect(find.byKey(const Key('tom-format-bold')), findsNothing);
          },
        );
      });

      testWidgets('read: shown, every control inactive', (tester) async {
        await withAuthGrades(
          {'tom_rich_text_editor.toolbar.formattingPanel': TomAuthState.read},
          () async {
            await pumpRig(tester, [
              paragraph('p1', [
                {'insert': 'Hello'},
              ]),
            ]);
            await select(tester, 0, 5);
            expect(control(tester, 'bold').onPressed, isNull);
          },
        );
      });

      testWidgets('disabled: a single control taken away', (tester) async {
        await withAuthGrades(
          {
            'tom_rich_text_editor.toolbar.boldIconButton':
                TomAuthState.disabled,
          },
          () async {
            final rig = await pumpRig(tester, [
              paragraph('p1', [
                {'insert': 'Hello'},
              ]),
            ]);
            await select(tester, 0, 5);
            await tester.tap(find.byKey(const Key('tom-format-bold')));
            await tester.pumpAndSettle();
            expect(rig.sink!.state.marks, isEmpty);
            expect(control(tester, 'italic').onPressed, isNotNull);
          },
        );
      });
    });
  });

  testWidgets('a code block shows its language, and the menu sets it as one '
      'write', (tester) async {
    final rig = await pumpRig(tester, [
      {
        'type': tomCodeBlockNodeType,
        'id': 'c1',
        'data': {
          'delta': [
            {'insert': 'print(1);'},
          ],
          tomCodeBlockLanguageKey: '',
        },
      },
    ]);
    expect(find.text('plain'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-code-block-language')));
    await tester.pumpAndSettle();
    expect(find.text('None'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-code-block-language-dart')));
    await tester.pumpAndSettle();
    expect(
      ((rig.blocks.single as Map)['data'] as Map)[tomCodeBlockLanguageKey],
      'dart',
    );
    expect(find.text('dart'), findsOneWidget);
  });

  testWidgets('the Markdown rewrite text names the construct and the line', (
    tester,
  ) async {
    final trip = tomMarkdownRoundTrip('# T\r\n\r\nText\r\n');
    await tester.pumpWidget(
      MaterialApp(
        home: runInScopePath(
          'tom_rich_text_editor',
          () => TomMarkdownRewriteText(trip: trip),
        ),
      ),
    );
    expect(
      find.text(
        'Read here: rich editing would rewrite Windows line endings (CRLF) '
        'on line 1.',
      ),
      findsOneWidget,
    );
  });
}
