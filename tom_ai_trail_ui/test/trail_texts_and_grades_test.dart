/// The trail view, chip, panel and session picker in their words and grades
/// (the workspace guidelines `i18n.md` and `ui_authorization.md`).
///
/// Each is constructed under `tom_ai_trail_ui`'s scope, as the applications
/// construct them, and reads its words from
/// `lib/resources/tom_ai_trail_ui_en.json` there; numbers and times are
/// formatted for the reader, and the controls are graded by the elements
/// `lib/resources/tom_ai_trail_ui_auth.json` declares. What the model and
/// the tools said is shown as it came.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _scope = 'tom_ai_trail_ui';

/// Trails whose records are all made at 09:30:15 UTC.
LlmTrails _trails() =>
    LlmTrails(clock: () => DateTime.utc(2026, 7, 15, 9, 30, 15));

const _report = LlmCallReport(
  providerId: 'fake',
  modelId: '',
  anchorHash: '',
  promptHash: '',
  tokensIn: 0,
  tokensOut: 0,
  retries: 0,
  wallClockMs: 0,
);

/// A run of one tool call that was retried after 5 s, then stalled, and its
/// summary with a cached read; recorded at 09:30:15 UTC ([_trails]).
void _run(LlmTrails trails) {
  trails
    ..record(
      'default',
      const LlmRunStarted(purpose: 'agent', providerId: 'hosted'),
      runId: 'r1',
    )
    ..record(
      'default',
      const LlmUserPrompt(
        instruction: 'Sort it',
        contextSectionIds: ['s1'],
        contextLength: 1200,
        elidedCount: 2,
      ),
      runId: 'r1',
    )
    ..record(
      'default',
      const LlmRetry(attempt: 3, delay: Duration(seconds: 5)),
      runId: 'r1',
    )
    ..record('default', const LlmStall(Duration(seconds: 90)), runId: 'r1')
    ..record(
      'default',
      const LlmUsage(inputTokens: 1500, outputTokens: 40, cacheReadTokens: 900),
      runId: 'r1',
    )
    ..record(
      'default',
      const LlmRunCompleted(
        report: _report,
        toolCalls: 1,
        rounds: 1,
        duration: Duration(milliseconds: 12500),
      ),
      runId: 'r1',
    );
}

Widget _host(Widget Function() build, {String scope = _scope}) => MaterialApp(
  key: UniqueKey(),
  home: Scaffold(body: runInScopePath(scope, build)),
);

String? _shown(WidgetTester tester, String key) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .data;

void main() {
  tearDown(() => TomResourceContext.setTimeZone(null));

  group('words', () {
    testWidgets('the run header, its context, the notices and the summary '
        'are worded from their values, in the reader\'s time and numbers', (
      tester,
    ) async {
      TomResourceContext.setTimeZone('Asia/Tokyo');
      final trails = _trails();
      final c = TomAiTrailController(trails: trails);
      addTearDown(c.dispose);
      _run(trails);
      c.select('default');
      await tester.pumpWidget(_host(() => TomAiTrailView(controller: c)));
      await tester.pump();

      // 09:30:15 UTC is 18:30:15 in Tokyo.
      expect(find.text('agent · hosted · 18:30:15'), findsOneWidget);
      expect(
        find.text('1 section of context, 1,200 characters, 2 cut'),
        findsOneWidget,
      );
      expect(find.text('Retrying (attempt 3) in 5 s.'), findsOneWidget);
      expect(
        find.text('Nothing arrived for 90 s; the run was abandoned.'),
        findsOneWidget,
      );
      expect(
        _shown(tester, 'tom-ai-trail-summary'),
        'completed · 12.5 s · 1 tool call · 1 round · 1,500 in · 40 out · '
        '900 cached',
      );
    });

    testWidgets('the chip and the panel name themselves from the resource '
        'file', (tester) async {
      final c = TomAiTrailController(trails: LlmTrails());
      addTearDown(c.dispose);
      await tester.pumpWidget(_host(() => TomAiTrailChip(controller: c)));
      expect(find.text('Trail'), findsOneWidget);
      expect(find.byTooltip('Show the AI trail'), findsOneWidget);

      await tester.pumpWidget(
        _host(() => TomAiTrailPanel(controller: c, available: 800)),
      );
      expect(find.text('All'), findsOneWidget);
      expect(find.byTooltip('New session'), findsOneWidget);
      expect(find.byTooltip('Filter by kind'), findsOneWidget);
      expect(find.byTooltip('Close the trail'), findsOneWidget);
      expect(
        find.text('No AI run yet. Runs show here as they happen.'),
        findsOneWidget,
      );
    });

    testWidgets('the session picker and the session line', (tester) async {
      final c = TomAiTrailController(trails: LlmTrails());
      addTearDown(c.dispose);
      await tester.pumpWidget(
        _host(() => TomAiSessionPicker(registry: c.registry, agent: true)),
      );
      await tester.pump();
      expect(find.text('Session'), findsOneWidget);
      expect(tomAiSessionLine(c.registry, 'chat'), 'Runs in the chat session.');
    });

    test('the controller refuses in its package\'s words', () async {
      final trails = LlmTrails();
      final c = TomAiTrailController(trails: trails);
      addTearDown(c.dispose);
      trails.record(
        'chat',
        const LlmRunStarted(purpose: 'summarize', providerId: 't'),
        runId: 'r1',
      );
      final busy = await c.createSession('Busy');
      trails.record(
        busy.id,
        const LlmRunStarted(purpose: 'summarize', providerId: 't'),
        runId: 'r2',
      );
      await expectLater(
        c.removeSession(busy.id),
        throwsA(
          isA<LlmSessionException>().having(
            (e) => e.message,
            'message',
            'A session cannot be removed while it has a run.',
          ),
        ),
      );
    });
  });

  group('grades', () {
    testWidgets('New session graded none is not offered; Close graded '
        'disabled does not close', (tester) async {
      final c = TomAiTrailController(trails: LlmTrails());
      addTearDown(c.dispose);
      var closed = false;
      await withAuthGrades(
        {
          '$_scope.trail.newSessionIconButton': TomAuthState.none,
          '$_scope.trail.closeIconButton': TomAuthState.disabled,
        },
        () async {
          await tester.pumpWidget(
            _host(
              () => TomAiTrailView(controller: c, onClose: () => closed = true),
            ),
          );
          expect(find.byTooltip('New session'), findsNothing);
          await tester.tap(
            find.byKey(const Key('tom-ai-trail-close')),
            warnIfMissed: false,
          );
          await tester.pump();
          expect(closed, isFalse);
        },
      );
      await tester.pumpWidget(
        _host(
          () => TomAiTrailView(controller: c, onClose: () => closed = true),
        ),
      );
      expect(find.byTooltip('New session'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tom-ai-trail-close')));
      expect(closed, isTrue);
    });

    testWidgets('the session picker graded none is not shown', (tester) async {
      final c = TomAiTrailController(trails: LlmTrails());
      addTearDown(c.dispose);
      await withAuthGrades(
        {'$_scope.session.sessionField': TomAuthState.none},
        () async {
          await tester.pumpWidget(
            _host(() => TomAiSessionPicker(registry: c.registry, agent: true)),
          );
          await tester.pump();
          expect(find.text('Session'), findsNothing);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the view names no package in '
      'its ids', (tester) async {
    PackageTexts.load(_scope).install('app.ai');
    final c = TomAiTrailController(trails: LlmTrails());
    addTearDown(c.dispose);
    await tester.pumpWidget(
      _host(() => TomAiTrailView(controller: c), scope: 'app.ai'),
    );
    expect(find.text('All'), findsOneWidget);
    expect(find.byTooltip('Copy the whole trail'), findsOneWidget);
  });
}
