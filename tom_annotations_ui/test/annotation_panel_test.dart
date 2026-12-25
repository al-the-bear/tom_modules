/// The annotation panel over a host of plain files, with no Webwork package:
/// anchors are file paths, positions are lines, the store is a sidecar under
/// the host's own names.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _names = TomCollaborationNames('files');
const _file = 'docs/notes.md';

/// The lines of the one file the host knows.
const _lines = {'L1': '# Notes', 'L12': 'A typo is here.'};

class _FileAnchors implements TomAnchorResolver {
  final jumps = <String?>[];
  String? selected;

  @override
  String labelOf(String anchor) => anchor == _file ? 'notes.md' : '';

  @override
  bool resolves(String anchor) => anchor == _file;

  @override
  bool resolvesPosition(String anchor, String position) =>
      anchor == _file && _lines.containsKey(position);

  @override
  String textAt(String anchor, String? position) =>
      position == null ? labelOf(anchor) : _lines[position] ?? '';

  @override
  String? selectedPosition(String anchor) => selected;

  @override
  bool anchorLevelOnly(String anchor) => false;

  @override
  void jumpTo(String anchor, String? position) => jumps.add(position);

  @override
  Object? subjectOf(String anchor) => null;
}

class _FileHost implements TomAnnotationPanelHost {
  _FileHost(this.store);

  @override
  final TomAnnotationStore store;

  @override
  final _FileAnchors anchors = _FileAnchors();

  final recorded = <TomAnnotationEdit>[];

  @override
  String get author => 'alexis';

  @override
  CalendarClock get clock => CalendarClock.system;

  @override
  final TomAnnotationEditorRegistry editors = TomAnnotationEditorRegistry();

  @override
  void record(TomAnnotationEdit edit) => recorded.add(edit);

  @override
  void deliveryFailed(
    TomAnnotationScope scope, {
    required String anchor,
    required Object label,
    required Object error,
  }) {}

  @override
  void refresh() {}
}

Future<_FileHost> _host() async {
  final store = TomSidecarAnnotationStore(
    medium: TomMemoryBundleMedium(),
    scope: const TomAnnotationScope('/repo/docs', names: _names),
  );
  await store.load();
  return _FileHost(store);
}

Future<void> _pump(WidgetTester tester, _FileHost host) => tester.pumpWidget(
  MaterialApp(
    key: UniqueKey(),
    home: Scaffold(
      body: runInScopePath(
        'tom_annotations_ui',
        () => TomAnnotationPanel(anchor: _file, host: host),
      ),
    ),
  ),
);

void main() {
  testWidgets('a comment on a line of a plain file: written, recorded, '
      'quoted from the host and stored under its names', (tester) async {
    final host = await tester.runAsync(_host);
    host!.anchors.selected = 'L12';
    await _pump(tester, host);
    await tester.pumpAndSettle();

    expect(find.text('notes.md'), findsOneWidget);
    expect(find.text('Anchors on “A typo is here.”'), findsOneWidget);
    expect(find.text('No annotations here.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-annotation-quote')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('tom-comment-draft')),
      '> A typo is here.\nFix it.',
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('tom-comment-submit')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    final comment = host.store.annotationsFor(_file).comments.single;
    expect(comment.blockId, 'L12');
    expect(comment.author, 'alexis');
    expect(host.recorded.single.label, 'Add comment');
    expect(find.text('> A typo is here.\nFix it.'), findsOneWidget);
    final medium = (host.store as TomSidecarAnnotationStore).medium;
    expect(
      await tester.runAsync(() => medium.exists('collaboration.files.yaml')),
      isTrue,
    );

    // The jump goes to the anchor at the position the host selected.
    await tester.tap(find.byKey(const Key('tom-annotation-jump')));
    expect(host.anchors.jumps, ['L12']);
  });

  testWidgets('a position the host no longer resolves is shown as orphaned, '
      'never removed', (tester) async {
    final host = await tester.runAsync(_host);
    await tester.runAsync(
      () => host!.store.addComment(
        _file,
        TomComment(
          id: 'c0000000-0000-4000-8000-000000000001',
          created: DateTime.utc(2026, 12, 15),
          author: 'sam',
          blockId: 'L99',
          body: 'On a line that is gone.',
        ),
      ),
    );
    await _pump(tester, host!);
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const Key('tom-anchor-orphaned-c0000000-0000-4000-8000-000000000001'),
      ),
      findsOneWidget,
    );
    expect(find.text('On a line that is gone.'), findsOneWidget);
  });

  testWidgets('read: nothing can be written', (tester) async {
    final host = await tester.runAsync(_host);
    await withAuthGrades(
      {'tom_annotations_ui.panel.*': TomAuthState.read},
      () async {
        await _pump(tester, host!);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('tom-annotation-add-comment')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tom-comment-draft')), findsNothing);
      },
    );
  });

  testWidgets('none: deleting a comment is not offered', (tester) async {
    final host = await tester.runAsync(_host);
    await tester.runAsync(
      () => host!.store.addComment(
        _file,
        TomComment(
          id: 'c0000000-0000-4000-8000-000000000002',
          created: DateTime.utc(2026, 12, 15),
          author: 'sam',
          body: 'Keep me.',
        ),
      ),
    );
    await withAuthGrades(
      {'tom_annotations_ui.panel.deleteCommentIconButton': TomAuthState.none},
      () async {
        await _pump(tester, host!);
        await tester.pumpAndSettle();
        expect(find.text('Keep me.'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(
              const Key(
                'tom-comment-delete-c0000000-0000-4000-8000-000000000002',
              ),
            ),
            matching: find.byType(IconButton),
          ),
          findsNothing,
        );
      },
    );
  });
}
