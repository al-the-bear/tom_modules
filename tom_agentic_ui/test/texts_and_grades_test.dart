/// The agent and chat views in their words and grades (the workspace
/// guidelines `i18n.md` and `ui_authorization.md`).
///
/// The views and controllers are constructed under `tom_agentic_ui`'s scope,
/// as an application mounts them, and read their words from
/// `lib/resources/tom_agentic_ui_en.json` there; their controls are graded by
/// the elements `lib/resources/tom_agentic_ui_auth.json` declares. One test
/// mounts the package under a nested scope, one constructs the views in a
/// scope of another package.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_agentic_ui/tom_agentic_ui.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_agentic_ui';
const _notPermitted = 'You may not change this';

/// A connection controller over a fake scan answering [servers]; bound to
/// port 19900 when [bound].
Future<AgentConnectionController> _connection({
  bool bound = true,
  Map<int, String> servers = const {},
}) async {
  final store = BridgeChoiceStore.resolveDefault(TomMemoryFileSystem());
  if (bound) {
    await store.save(const BridgeChoice(host: '127.0.0.1', port: 19900));
  }
  final controller = AgentConnectionController(
    service: BridgeConnectionService(
      scanner: ({required host, required minPort, required maxPort}) async =>
          servers,
    ),
    store: store,
  );
  await controller.loadPersisted();
  return controller;
}

/// A connection controller whose scans answer [scans] in turn (the last one
/// repeated), bound to the first scan's server.
Future<AgentConnectionController> _reconnecting(
  List<Map<int, String>> scans,
) async {
  var call = 0;
  final controller = AgentConnectionController(
    service: BridgeConnectionService(
      scanner: ({required host, required minPort, required maxPort}) async {
        final result = scans[call < scans.length ? call : scans.length - 1];
        call++;
        return result;
      },
    ),
    store: BridgeChoiceStore.resolveDefault(TomMemoryFileSystem()),
  );
  await controller.scan();
  controller.bind(controller.servers.single);
  return controller;
}

/// A send controller constructed under [scope], whose every connect fails,
/// so a send runs the reconnect protocol with [backoff].
AgentSendController _send(
  AgentConnectionController connection, {
  String scope = _package,
  List<Duration> backoff = const [Duration.zero],
}) => runInScopePath(
  scope,
  () => AgentSendController(
    connection: connection,
    sessionStore: SpecSessionStore.resolveDefault(TomMemoryFileSystem()),
    reconnectBackoff: backoff,
    clientFactory: ({required host, required port}) async =>
        throw StateError('bridge gone'),
  ),
);

/// A queue with two pending prompts, `q0` and `q1`.
PromptQueueController _queue({bool empty = false}) {
  final fs = TomMemoryFileSystem();
  var seq = 0;
  final queue = PromptQueueController(
    coordinator: ChatSendCoordinator(
      send: AgentSendController(
        connection: AgentConnectionController(
          store: BridgeChoiceStore.resolveDefault(fs),
        ),
        sessionStore: SpecSessionStore.resolveDefault(fs),
      ),
      trail: PromptTrailController(store: PromptTrailStore.resolveDefault(fs)),
    ),
    store: PromptQueueStore.resolveDefault(fs),
    newId: () => 'q${seq++}',
  );
  if (!empty) {
    queue
      ..addPrompt('first prompt')
      ..addPrompt('second prompt');
  }
  return queue;
}

/// Pumps the widget [view] makes, constructed under [scope].
Future<void> _pump(
  WidgetTester tester,
  Widget Function() view, {
  String scope = _package,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(body: runInScopePath(scope, view)),
    ),
  );
}

/// Whether the Flutter button the Tom component keyed [key] draws is
/// enabled.
bool _enabled(WidgetTester tester, Key key) {
  final button = tester.widget(
    find
        .descendant(
          of: find.byKey(key),
          matching: find.byWidgetPredicate(
            (w) => w is IconButton || w is ButtonStyleButton,
          ),
          matchRoot: true,
        )
        .first,
  );
  return button is IconButton
      ? button.onPressed != null
      : (button as ButtonStyleButton).onPressed != null;
}

/// The enabled state of the Flutter button whose caption is [label].
bool _enabledByLabel(WidgetTester tester, String label) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    )
    .enabled;

TextField _textField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  group('chat composer', () {
    Future<AgentSendController> sendController() async =>
        _send(await _connection());

    Widget composer(AgentSendController controller, {List<String>? log}) =>
        ChatComposerPanel(
          controller: controller,
          onSendNow: (p) => log?.add('sent: $p'),
          onAddToQueue: (p) => log?.add('queued: $p'),
          composePreview: (s) async => s,
          profiles: const [ChatComposerProfile(id: 'p1', name: 'Engineer')],
        );

    testWidgets('the output, the input, the picker, the preview and the '
        'actions read the package\'s texts', (tester) async {
      final controller = await sendController();
      await _pump(tester, () => composer(controller));
      expect(
        find.text('Send a prompt to the bound VS Code agent.'),
        findsOneWidget,
      );
      expect(find.text('Ask the agent…'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('No profile'), findsOneWidget);
      expect(find.text('Preview'), findsOneWidget);
      expect(find.text('Add to queue'), findsOneWidget);
      expect(find.text('Send now'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-composer-preview')));
      await tester.pumpAndSettle();
      expect(find.text('Nothing to preview yet.'), findsOneWidget);
    });

    testWidgets('graded none, the composer draws nothing', (tester) async {
      final controller = await sendController();
      await withAuthGrades(
        {'$_package.composer.chatComposerPanel': TomAuthState.none},
        () async {
          await _pump(tester, () => composer(controller));
          expect(find.byType(TextField), findsNothing);
          expect(find.text('Send now'), findsNothing);
        },
      );
    });

    testWidgets('graded read, the prompt is read-only and queuing, sending '
        'and the picker say they are not permitted', (tester) async {
      final controller = await sendController();
      final log = <String>[];
      await withAuthGrades(
        {'$_package.composer.chatComposerPanel': TomAuthState.read},
        () async {
          await _pump(tester, () => composer(controller, log: log));
          expect(_textField(tester).readOnly, isTrue);
          expect(find.text(_notPermitted), findsOneWidget, reason: 'the hint');
          expect(_enabledByLabel(tester, 'Add to queue'), isFalse);
          expect(_enabledByLabel(tester, 'Send now'), isFalse);
          expect(find.byTooltip(_notPermitted), findsNWidgets(3));
          expect(
            find.text('Send a prompt to the bound VS Code agent.'),
            findsOneWidget,
          );
        },
      );
    });

    testWidgets('readOnly narrows the panel to read under the host\'s '
        'tooltip: nothing queues or sends, the answer stays shown; without '
        'it the same panel queues', (tester) async {
      final controller = await sendController();
      final log = <String>[];
      Widget readOnly(bool value) => ChatComposerPanel(
        controller: controller,
        onSendNow: (p) => log.add('sent: $p'),
        onAddToQueue: (p) => log.add('queued: $p'),
        profiles: const [ChatComposerProfile(id: 'p1', name: 'Engineer')],
        readOnly: value,
        readOnlyTooltip: 'Not for you',
      );
      await _pump(tester, () => readOnly(true));
      expect(_textField(tester).readOnly, isTrue);
      expect(_enabledByLabel(tester, 'Add to queue'), isFalse);
      expect(_enabledByLabel(tester, 'Send now'), isFalse);
      expect(find.byTooltip('Not for you'), findsNWidgets(3));
      expect(
        find.text('Send a prompt to the bound VS Code agent.'),
        findsOneWidget,
      );
      expect(log, isEmpty);

      await _pump(tester, () => readOnly(false));
      expect(_textField(tester).readOnly, isFalse);
      expect(find.byTooltip('Not for you'), findsNothing);
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pump();
      await tester.tap(find.text('Add to queue'));
      await tester.pump();
      expect(log, ['queued: hello']);
    });

    testWidgets('Send now graded disabled says it is not permitted while '
        'queuing still works; the picker graded none is left out', (
      tester,
    ) async {
      final controller = await sendController();
      final log = <String>[];
      await withAuthGrades(
        {
          '$_package.composer.sendNowButton': TomAuthState.disabled,
          '$_package.composer.profileSelect': TomAuthState.none,
        },
        () async {
          await _pump(tester, () => composer(controller, log: log));
          expect(find.text('Profile'), findsNothing);
          await tester.enterText(find.byType(TextField), 'do it');
          await tester.pump();
          expect(_enabledByLabel(tester, 'Send now'), isFalse);
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          await tester.tap(find.text('Add to queue'));
          await tester.pump();
          expect(log, ['queued: do it']);
        },
      );
    });
  });

  group('send panel and controller', () {
    testWidgets('the panel reads the package\'s texts; a send without a '
        'bridge fails in the package\'s words', (tester) async {
      final controller = _send(await _connection(bound: false));
      await _pump(tester, () => AgentSendPanel(controller: controller));
      expect(find.text('Ask the agent…'), findsOneWidget);
      expect(find.byTooltip('Bind a VS Code bridge first'), findsOneWidget);
      await tester.runAsync(() => controller.send('hi'));
      await tester.pump();
      expect(controller.error, isA<StateError>());
      expect(
        controller.errorText,
        'No bridge bound — pick a connection first.',
      );
      expect(
        find.text('No bridge bound — pick a connection first.'),
        findsOneWidget,
      );
    });

    testWidgets('bound, the send button reads its tooltip', (tester) async {
      final controller = _send(await _connection());
      await _pump(tester, () => AgentSendPanel(controller: controller));
      expect(find.byTooltip('Send'), findsOneWidget);
    });

    testWidgets('graded none, the panel draws nothing; graded read, the '
        'prompt is read-only and Send says it is not permitted', (
      tester,
    ) async {
      final controller = _send(await _connection());
      await withAuthGrades(
        {'$_package.send.agentSendPanel': TomAuthState.none},
        () async {
          await _pump(tester, () => AgentSendPanel(controller: controller));
          expect(find.byType(TextField), findsNothing);
        },
      );
      await withAuthGrades(
        {'$_package.send.agentSendPanel': TomAuthState.read},
        () async {
          await _pump(tester, () => AgentSendPanel(controller: controller));
          expect(_textField(tester).readOnly, isTrue);
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          expect(find.byTooltip('Send'), findsNothing);
        },
      );
    });

    testWidgets('the send button graded none is not shown', (tester) async {
      final controller = _send(await _connection());
      await withAuthGrades(
        {'$_package.send.sendIconButton': TomAuthState.none},
        () async {
          await _pump(tester, () => AgentSendPanel(controller: controller));
          expect(find.byIcon(Icons.send), findsNothing);
          expect(find.byType(TextField), findsOneWidget);
        },
      );
    });

    test('a coordinated send without a bridge records the failure in the '
        'package\'s words', () async {
      final fs = TomMemoryFileSystem();
      final trail = PromptTrailController(
        store: PromptTrailStore.resolveDefault(fs),
      );
      final coordinator = ChatSendCoordinator(
        send: _send(await _connection(bound: false)),
        trail: trail,
      );
      await coordinator.sendNow('hello');
      expect(
        trail.pairs.single.answer?.text,
        'No bridge bound — pick a connection first.',
      );
    });
  });

  group('reconnect banner', () {
    testWidgets('the probing strip and the still-gone dialog read the '
        'package\'s texts; Retry graded disabled says it is not permitted '
        'and Abort still leaves', (tester) async {
      final connection = await _reconnecting([
        {19900: 'specs-ws'},
        <int, String>{},
      ]);
      final controller = _send(
        connection,
        backoff: const [Duration(milliseconds: 300)],
      );
      await withAuthGrades(
        {'$_package.banner.retryButton': TomAuthState.disabled},
        () async {
          await _pump(tester, () => AgentSendPanel(controller: controller));
          await tester.runAsync(() async {
            unawaited(controller.send('keep this prompt'));
            while (controller.reconnectPhase != ReconnectPhase.probing) {
              await Future<void>.delayed(const Duration(milliseconds: 5));
            }
          });
          await tester.pump();
          expect(
            find.text('Lost connection to the VS Code server — retrying…'),
            findsOneWidget,
          );
          await tester.runAsync(() async {
            while (controller.reconnectPhase !=
                ReconnectPhase.awaitingStillGone) {
              await Future<void>.delayed(const Duration(milliseconds: 5));
            }
          });
          await tester.pumpAndSettle();
          expect(find.text('VS Code server still unavailable'), findsOneWidget);
          expect(
            find.textContaining('No VS Code server is responding'),
            findsOneWidget,
          );
          expect(_enabledByLabel(tester, 'Retry'), isFalse);
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          await tester.tap(find.text('Abort'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          expect(controller.errorText, contains('bridge gone'));
        },
      );
    });

    testWidgets('the different-workspace dialog names the workspace in the '
        'package\'s words', (tester) async {
      final connection = await _reconnecting([
        {19900: 'specs-ws'},
        {19900: 'other-ws'},
      ]);
      final controller = _send(connection);
      await _pump(tester, () => AgentSendPanel(controller: controller));
      await tester.runAsync(() => controller.send('hello there'));
      await tester.pumpAndSettle();
      expect(find.text('Reconnect to a different workspace?'), findsOneWidget);
      expect(
        find.text(
          'The VS Code server on this port now serves "other-ws". Reconnect '
          'to it and re-send the interrupted prompt?',
        ),
        findsOneWidget,
      );
      expect(find.text('Dismiss'), findsOneWidget);
      expect(find.text('Reconnect'), findsOneWidget);
    });

    test('a different workspace without a name is "another workspace"', () {
      final texts = runInScopePath(_package, TomTexts.new);
      expect(
        texts.text(
          'banner.differentWorkspaceText.label',
          params: {'workspace': null},
        ),
        'The VS Code server on this port now serves another workspace. '
        'Reconnect to it and re-send the interrupted prompt?',
      );
    });

    testWidgets('the still-gone dialog graded none is not opened', (
      tester,
    ) async {
      final connection = await _reconnecting([
        {19900: 'specs-ws'},
        <int, String>{},
      ]);
      final controller = _send(connection);
      await withAuthGrades(
        {'$_package.banner.stillGoneDialog': TomAuthState.none},
        () async {
          await _pump(tester, () => AgentSendPanel(controller: controller));
          await tester.runAsync(() => controller.send('keep this prompt'));
          await tester.pumpAndSettle();
          expect(controller.reconnectPhase, ReconnectPhase.awaitingStillGone);
          expect(find.byType(AlertDialog), findsNothing);
        },
      );
    });
  });

  group('prompt queue', () {
    const removeQ0 = Key('prompt-queue-remove-q0');

    testWidgets('the header, the controls and the statuses read the '
        'package\'s texts', (tester) async {
      await _pump(tester, () => PromptQueueView(controller: _queue()));
      expect(find.text('Queue (2)'), findsOneWidget);
      expect(find.text('Send next'), findsOneWidget);
      expect(find.byTooltip('Pending'), findsNWidgets(2));
      expect(find.byTooltip('Move up'), findsNWidgets(2));
      expect(find.byTooltip('Move down'), findsNWidgets(2));
      expect(find.byTooltip('Remove'), findsNWidgets(2));
      await _pump(
        tester,
        () => PromptQueueView(controller: _queue(empty: true)),
      );
      expect(find.text('Queue (0)'), findsOneWidget);
      expect(
        find.text('No queued prompts.\nAdd one from the composer.'),
        findsOneWidget,
      );
    });

    testWidgets('graded none, the queue draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.queue.promptQueueView': TomAuthState.none},
        () async {
          await _pump(tester, () => PromptQueueView(controller: _queue()));
          expect(find.text('first prompt'), findsNothing);
        },
      );
    });

    testWidgets('graded read, the items stay shown and every control says '
        'it is not permitted', (tester) async {
      final queue = _queue();
      await withAuthGrades(
        {'$_package.queue.promptQueueView': TomAuthState.read},
        () async {
          await _pump(tester, () => PromptQueueView(controller: queue));
          expect(find.text('first prompt'), findsOneWidget);
          expect(find.byTooltip(_notPermitted), findsNWidgets(7));
          expect(_enabled(tester, removeQ0), isFalse);
          expect(
            _enabled(tester, const Key('prompt-queue-send-next')),
            isFalse,
          );
          await tester.tap(find.byKey(removeQ0), warnIfMissed: false);
          expect(queue.items, hasLength(2));
        },
      );
    });

    testWidgets('Remove graded none is not shown; Send next graded disabled '
        'says it is not permitted', (tester) async {
      await withAuthGrades(
        {
          '$_package.queue.removeIconButton': TomAuthState.none,
          '$_package.queue.sendNextButton': TomAuthState.disabled,
        },
        () async {
          await _pump(tester, () => PromptQueueView(controller: _queue()));
          expect(find.byTooltip('Remove'), findsNothing);
          expect(find.byTooltip('Move up'), findsNWidgets(2));
          expect(
            _enabled(tester, const Key('prompt-queue-send-next')),
            isFalse,
          );
          expect(find.byTooltip(_notPermitted), findsOneWidget);
        },
      );
    });
  });

  group('prompt trail', () {
    PromptTrailController trail() => PromptTrailController(
      store: PromptTrailStore.resolveDefault(TomMemoryFileSystem()),
    );

    testWidgets('the header, the waiting row and the exchange dialog read '
        'the package\'s texts', (tester) async {
      final controller = trail()..recordRequest('hello');
      await _pump(tester, () => PromptTrailView(controller: controller));
      expect(find.text('Trail (1)'), findsOneWidget);
      expect(find.text('Waiting for the answer…'), findsOneWidget);
      await tester.tap(find.text('hello'));
      await tester.pumpAndSettle();
      expect(find.text('Exchange'), findsOneWidget);
      expect(find.text('Request'), findsOneWidget);
      expect(find.text('Answer'), findsOneWidget);
      expect(find.text('(still streaming)'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Exchange'), findsNothing);

      await _pump(tester, () => PromptTrailView(controller: trail()));
      expect(find.text('No exchanges yet.'), findsOneWidget);
    });

    testWidgets('graded none, the trail draws nothing; the dialog graded '
        'none, a row opens nothing; graded read, the trail still reads', (
      tester,
    ) async {
      final controller = trail()..recordRequest('hello');
      await withAuthGrades(
        {'$_package.trail.promptTrailView': TomAuthState.none},
        () async {
          await _pump(tester, () => PromptTrailView(controller: controller));
          expect(find.text('hello'), findsNothing);
        },
      );
      await withAuthGrades(
        {'$_package.trail.exchangeDialog': TomAuthState.none},
        () async {
          await _pump(tester, () => PromptTrailView(controller: controller));
          await tester.tap(find.text('hello'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );
      await withAuthGrades(
        {'$_package.trail.promptTrailView': TomAuthState.read},
        () async {
          await _pump(tester, () => PromptTrailView(controller: controller));
          await tester.tap(find.text('hello'));
          await tester.pumpAndSettle();
          expect(find.text('Exchange'), findsOneWidget);
        },
      );
    });
  });

  group('connection picker', () {
    testWidgets('the header, the rows and the empty state read the '
        'package\'s texts', (tester) async {
      final controller = await _connection(
        bound: false,
        servers: {19900: 'specs-ws'},
      );
      await controller.scan();
      await _pump(tester, () => AgentConnectionPicker(controller: controller));
      expect(find.text('VS Code bridge'), findsOneWidget);
      expect(find.text('No server bound'), findsOneWidget);
      expect(find.byTooltip('Rescan ports 19900–19909'), findsOneWidget);
      expect(find.text('127.0.0.1:19900 · available'), findsOneWidget);
      await tester.tap(find.text('Bind'));
      await tester.pump();
      expect(find.text('Bound to specs-ws · :19900'), findsOneWidget);
      expect(find.text('127.0.0.1:19900 · bound'), findsOneWidget);
      expect(find.text('bound'), findsOneWidget);

      final empty = await _connection();
      await empty.scan();
      await _pump(tester, () => AgentConnectionPicker(controller: empty));
      expect(find.text('Bound :19900 (offline)'), findsOneWidget);
      expect(
        find.text(
          'No live VS Code server found on 19900–19909.\n'
          'Open a window and rescan.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('graded none, the picker draws nothing; graded read, Bind '
        'says it is not permitted and a tap binds nothing; the rescan '
        'graded none is not shown', (tester) async {
      final controller = await _connection(
        bound: false,
        servers: {19900: 'specs-ws'},
      );
      await controller.scan();
      await withAuthGrades(
        {'$_package.connection.agentConnectionPanel': TomAuthState.none},
        () async {
          await _pump(
            tester,
            () => AgentConnectionPicker(controller: controller),
          );
          expect(find.text('specs-ws'), findsNothing);
        },
      );
      await withAuthGrades(
        {
          '$_package.connection.agentConnectionPanel': TomAuthState.read,
          '$_package.connection.rescanIconButton': TomAuthState.none,
        },
        () async {
          await _pump(
            tester,
            () => AgentConnectionPicker(controller: controller),
          );
          expect(find.text('specs-ws'), findsOneWidget);
          expect(_enabledByLabel(tester, 'Bind'), isFalse);
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          expect(find.byIcon(Icons.refresh), findsNothing);
          await tester.tap(find.text('specs-ws'));
          await tester.pump();
          expect(controller.boundChoice, isNull);
        },
      );
    });

    testWidgets('readOnly narrows the picker to read under the host\'s '
        'tooltip: the servers stay listed and the rescan shown, Bind binds '
        'nothing', (tester) async {
      final controller = await _connection(
        bound: false,
        servers: {19900: 'specs-ws'},
      );
      await controller.scan();
      await _pump(
        tester,
        () => AgentConnectionPicker(
          controller: controller,
          readOnly: true,
          readOnlyTooltip: 'Not for you',
        ),
      );
      expect(find.text('specs-ws'), findsOneWidget);
      expect(find.byTooltip('Rescan ports 19900–19909'), findsOneWidget);
      expect(_enabledByLabel(tester, 'Bind'), isFalse);
      expect(find.byTooltip('Not for you'), findsOneWidget);
      await tester.tap(find.text('Bind'), warnIfMissed: false);
      await tester.pump();
      expect(controller.boundChoice, isNull);
    });
  });

  group('change log and review', () {
    ChangeEntry entry() => ChangeEntry(
      id: 'c1',
      sectionId: 'PD00/a',
      kind: ChangeKind.formField,
      field: 'title',
      turnId: 't1',
      baseAtLastSave: 'BASE',
    );

    testWidgets('the log reads the package\'s texts', (tester) async {
      await _pump(
        tester,
        () => ChangeLogPanel(log: ChangeLog(), onSelect: (_) {}),
      );
      expect(
        find.text('No agent changes since the last save.'),
        findsOneWidget,
      );
      final log = ChangeLog()..record(entry());
      await _pump(tester, () => ChangeLogPanel(log: log, onSelect: (_) {}));
      expect(find.text('Turn t1  ·  1'), findsOneWidget);
      expect(find.text('Set field title'), findsOneWidget);
    });

    testWidgets('the log graded none draws nothing; graded read, a row '
        'still opens its review', (tester) async {
      final log = ChangeLog()..record(entry());
      ChangeEntry? picked;
      await withAuthGrades(
        {'$_package.changes.changeLogPanel': TomAuthState.none},
        () async {
          await _pump(tester, () => ChangeLogPanel(log: log, onSelect: (_) {}));
          expect(find.text('PD00/a'), findsNothing);
        },
      );
      await withAuthGrades(
        {'$_package.changes.changeLogPanel': TomAuthState.read},
        () async {
          await _pump(
            tester,
            () => ChangeLogPanel(log: log, onSelect: (e) => picked = e),
          );
          await tester.tap(find.text('PD00/a'));
          expect(picked?.id, 'c1');
        },
      );
    });

    testWidgets('the review reads the package\'s texts', (tester) async {
      await _pump(
        tester,
        () => ChangeReviewPanel(entry: entry(), onPick: (_) {}),
      );
      expect(find.text('Base (last save)'), findsOneWidget);
      expect(find.text('This edit'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('(empty)'), findsNWidgets(2));
      expect(find.text('Use this pane'), findsNWidgets(3));
    });

    testWidgets('the review graded none draws nothing; graded read, the '
        'panes stay and Use this pane says it is not permitted; the button '
        'graded none is not shown', (tester) async {
      ReviewPane? chosen;
      await withAuthGrades(
        {'$_package.changes.changeReviewPanel': TomAuthState.none},
        () async {
          await _pump(
            tester,
            () => ChangeReviewPanel(entry: entry(), onPick: (_) {}),
          );
          expect(find.text('BASE'), findsNothing);
        },
      );
      await withAuthGrades(
        {'$_package.changes.changeReviewPanel': TomAuthState.read},
        () async {
          await _pump(
            tester,
            () => ChangeReviewPanel(entry: entry(), onPick: (p) => chosen = p),
          );
          expect(find.text('BASE'), findsOneWidget);
          expect(find.byTooltip(_notPermitted), findsNWidgets(3));
          await tester.tap(find.text('Use this pane').first);
          expect(chosen, isNull);
        },
      );
      await withAuthGrades(
        {'$_package.changes.usePaneButton': TomAuthState.none},
        () async {
          await _pump(
            tester,
            () => ChangeReviewPanel(entry: entry(), onPick: (_) {}),
          );
          expect(find.text('Use this pane'), findsNothing);
          expect(find.text('BASE'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the views read their words '
      'there', (tester) async {
    const scope = 'host.$_package';
    PackageTexts.load(_package).install(scope);
    await _pump(
      tester,
      () => PromptQueueView(controller: _queue()),
      scope: scope,
    );
    expect(find.text('Queue (2)'), findsOneWidget);
    expect(find.byTooltip('Remove'), findsNWidgets(2));

    final controller = _send(await _connection(bound: false), scope: scope);
    await _pump(
      tester,
      () => ChatComposerPanel(
        controller: controller,
        onSendNow: (_) {},
        onAddToQueue: (_) {},
      ),
      scope: scope,
    );
    expect(find.text('Add to queue'), findsOneWidget);
    await tester.runAsync(() => controller.send('hi'));
    await tester.pump();
    expect(
      find.text('No bridge bound — pick a connection first.'),
      findsOneWidget,
    );
    await withAuthGrades(
      {'$scope.queue.promptQueueView': TomAuthState.read},
      () async {
        await _pump(
          tester,
          () => PromptQueueView(controller: _queue()),
          scope: scope,
        );
        expect(find.byTooltip(_notPermitted), findsNWidgets(7));
      },
    );
  });

  testWidgets('constructed in another package\'s scope, a view reads the '
      'package\'s own words at the root', (tester) async {
    installTexts(PackageTexts.load(_package).mountedAt());
    await _pump(
      tester,
      () => PlaceholderPreview(source: '', compose: (s) async => s),
      scope: 'host.other_package',
    );
    expect(find.text('Nothing to preview yet.'), findsOneWidget);
    expect(
      runInScopePath(
        'host.other_package',
        () => tomAgenticUiScopeFor(TomScope.current),
      ).getScopePath(),
      _package,
    );
  });
}
