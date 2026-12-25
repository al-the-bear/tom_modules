// PromptQueueView for a user who may only read the queue: its items stay
// shown, the controls that change the queue or send a prompt are disabled
// under the host's tooltip.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_agentic_ui/tom_agentic_ui.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_file_system/tom_file_system.dart';

const _keys = [
  'prompt-queue-send-next',
  'prompt-queue-up-q1',
  'prompt-queue-down-q0',
  'prompt-queue-remove-q0',
];

PromptQueueController _queue() {
  final fs = TomMemoryFileSystem();
  var seq = 0;
  return PromptQueueController(
      coordinator: ChatSendCoordinator(
        send: AgentSendController(
          connection: AgentConnectionController(
            store: BridgeChoiceStore.resolveDefault(fs),
          ),
          sessionStore: SpecSessionStore.resolveDefault(fs),
        ),
        trail: PromptTrailController(
          store: PromptTrailStore.resolveDefault(fs),
        ),
      ),
      store: PromptQueueStore.resolveDefault(fs),
      newId: () => 'q${seq++}',
    )
    ..addPrompt('first prompt')
    ..addPrompt('second prompt');
}

/// Whether the Flutter button the Tom component keyed [key] draws is enabled.
bool _enabled(WidgetTester tester, String key) {
  final widget = tester.widget(
    find
        .descendant(
          of: find.byKey(Key(key)),
          matching: find.byWidgetPredicate(
            (w) => w is IconButton || w is ButtonStyleButton,
          ),
          matchRoot: true,
        )
        .first,
  );
  return widget is IconButton
      ? widget.onPressed != null
      : (widget as ButtonStyleButton).onPressed != null;
}

Future<void> _pump(WidgetTester tester, Widget view) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));

void main() {
  testWidgets('PQV-RO-1: readOnly disables sending, retrying, reordering and '
      'removing under readOnlyTooltip, the items stay shown', (tester) async {
    final queue = _queue();
    await _pump(
      tester,
      PromptQueueView(
        controller: queue,
        readOnly: true,
        readOnlyTooltip: 'Not permitted',
      ),
    );

    expect(find.text('first prompt'), findsOneWidget);
    expect(find.text('second prompt'), findsOneWidget);
    for (final key in _keys) {
      expect(_enabled(tester, key), isFalse, reason: key);
    }
    expect(find.byTooltip('Not permitted'), findsNWidgets(7));
    expect(find.byTooltip('Remove'), findsNothing);
    await tester.tap(
      find.byKey(const Key('prompt-queue-remove-q0')),
      warnIfMissed: false,
    );
    expect(queue.items, hasLength(2));
  });

  testWidgets('PQV-RO-2: without readOnly the controls work under their own '
      'tooltips', (tester) async {
    final queue = _queue();
    await _pump(tester, PromptQueueView(controller: queue));

    for (final key in _keys) {
      expect(_enabled(tester, key), isTrue, reason: key);
    }
    expect(find.byTooltip('Remove'), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('prompt-queue-remove-q0')));
    await tester.pump();
    expect(queue.items.map((p) => p.id), ['q1']);
  });
}
