/// webwork 05d_woneb17 — `tom_llm` hands out values; this package words
/// them: what a trail copy puts on the clipboard, a notice line, a busy
/// session and the session registry's refusals
/// (`lib/resources/tom_ai_trail_ui_en.json`, installed by
/// flutter_test_config.dart under the package's name).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_llm/tom_llm.dart';

void main() {
  var seq = 0;
  LlmTrailRecord rec(String session, String? run, LlmEvent event) =>
      LlmTrailRecord(
        sessionId: session,
        runId: run,
        seq: ++seq,
        at: DateTime.utc(2026, 12, 23, 9, 0, seq),
        event: event,
      );

  group('WONEB17-T the copy', () {
    test('WONEB17-T1: each entry is copied in the reader\'s words', () {
      final entries = llmTrailEntries([
        rec(
          'default',
          'r',
          const LlmRunStarted(purpose: 'summarize', providerId: 'hosted'),
        ),
        rec(
          'default',
          'r',
          const LlmUserPrompt(
            instruction: 'Sum up',
            contextSectionIds: ['a', 'b'],
            contextLength: 1200,
          ),
        ),
        rec('default', 'r', const LlmThinkingDelta('hmm')),
        rec('default', 'r', const LlmTextDelta('The answer.')),
        rec(
          'default',
          'r',
          const LlmToolCall(callId: 'c', name: 'n', arguments: {'k': 1}),
        ),
        rec(
          'default',
          'r',
          const LlmToolResult(
            callId: 'c',
            isError: false,
            text: 'v',
            fullLength: 1,
          ),
        ),
        rec(
          'default',
          'r',
          const LlmRetry(
            attempt: 2,
            delay: Duration(seconds: 3),
            cause: 'overloaded',
          ),
        ),
      ]);
      final copied = [for (final e in entries) tomAiTrailCopyText(e)];
      expect(copied[0], startsWith('summarize via hosted — '));
      expect(
        copied[0],
        endsWith('\nUser: Sum up\nContext: 2 sections, 1,200 characters'),
      );
      expect(copied[1], 'Thinking:\nhmm');
      expect(copied[2], 'The answer.');
      expect(copied[3], 'Tool n {\n  "k": 1\n}\nResult: v');
      expect(copied[4], 'Retrying (attempt 2) in 3 s: overloaded.');
    });

    test('WONEB17-T2: a result whose call was trimmed is an unknown tool', () {
      final entry = llmTrailEntries([
        rec(
          'chat',
          'r',
          const LlmToolResult(
            callId: 'gone',
            isError: true,
            text: 'E_NOT_FOUND',
            fullLength: 11,
          ),
        ),
      ]).single;
      expect(
        tomAiTrailCopyText(entry),
        'Tool (unknown tool) {}\nError: E_NOT_FOUND',
      );
    });
  });

  test('WONEB17-T3: a busy session and the registry\'s refusals are said in '
      'the reader\'s words; a caller\'s own sentence is shown as it is', () {
    expect(
      tomAiTrailSessionErrorText(const LlmSessionBusyException('default')),
      'The session "default" already has a run.',
    );
    expect(
      tomAiTrailSessionErrorText(
        const LlmSessionException.refused(LlmSessionRefusal.nameMissing),
      ),
      'A session needs a name.',
    );
    expect(
      tomAiTrailSessionErrorText(
        const LlmSessionException.refused(
          LlmSessionRefusal.unknownSession,
          subject: 's9',
        ),
      ),
      'There is no AI session "s9".',
    );
    expect(
      tomAiTrailSessionErrorText(const LlmSessionException('Own words.')),
      'Own words.',
    );
    expect(tomAiTrailSessionErrorText(StateError('x')), isNull);
  });
}
