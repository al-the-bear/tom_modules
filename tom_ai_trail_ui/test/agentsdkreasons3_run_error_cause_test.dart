/// webwork agentsdkreasons3 — a run error's line in the trail: its cause (a
/// value `tom_core_agentic` sets for the gate, a session or the channel) in
/// the reader's words, through `tom_tool_installer_ui`; without one, the run
/// error's message as it came (the far end's own text).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

/// The notice entry the trail makes of [error].
LlmTrailNoticeEntry _entry(LlmRunError error) => llmTrailEntries([
  LlmTrailRecord(
    sessionId: 'chat',
    runId: 'r',
    seq: 1,
    at: DateTime.utc(2026, 12, 24, 9),
    event: error,
  ),
]).whereType<LlmTrailNoticeEntry>().single;

void main() {
  test('AGENTSDKREASONS3-T1: a session\'s end is worded from its value', () {
    final entry = _entry(
      LlmRunError(
        LlmErrorKind.protocol,
        'agentSdk.sessionStopped (session: chat)',
        cause: agentSdkRunCause(
          const AgentSdkMessage(AgentSdkMessageCode.sessionStopped, {
            'session': 'chat',
          }),
        ),
      ),
    );
    expect(tomAiTrailNoticeLine(entry), 'The chat AI session stopped.');
    expect(tomAiTrailCopyText(entry), 'The chat AI session stopped.');
  });

  test('AGENTSDKREASONS3-T2: the channel\'s rejected credential is worded '
      'from its value', () {
    const message = AgentSdkMessage(AgentSdkMessageCode.credentialRejected, {
      'status': 401,
    });
    final entry = _entry(
      LlmRunError(
        LlmErrorKind.remote,
        '$message',
        cause: agentSdkRunCause(message),
      ),
    );
    final line = tomAiTrailNoticeLine(entry);
    expect(line, agentSdkMessageText(message));
    expect(line, contains('401'));
    expect(line, isNot(contains('agentSdk.')));
  });

  test('AGENTSDKREASONS3-T3: a run started while the gate is shut shows the '
      'gate\'s account in the reader\'s words', () {
    const gate = LlmUnavailability([
      LlmUnavailableTransport(
        transportId: 'hosted',
        cause: AgentSdkMessage(AgentSdkMessageCode.noServerReachable),
      ),
    ]);
    final entry = _entry(
      LlmRunError(
        LlmErrorKind.unreachable,
        'agentSdk.noServerReachable',
        cause: agentSdkRunCause(gate),
      ),
    );
    final line = tomAiTrailNoticeLine(entry);
    expect(line, agentSdkUnavailabilityText(gate));
    expect(line, isNot(contains('agentSdk.')));
  });

  test('AGENTSDKREASONS3-T4: the far end\'s own text, with no cause, is shown '
      'as it came; so is a cause of a vocabulary nobody words', () {
    expect(
      tomAiTrailNoticeLine(
        _entry(const LlmRunError(LlmErrorKind.remote, 'Overloaded (529).')),
      ),
      'Overloaded (529).',
    );
    expect(
      tomAiTrailNoticeLine(
        _entry(
          const LlmRunError(
            LlmErrorKind.remote,
            'as it came',
            cause: LlmCause('other.vocabulary'),
          ),
        ),
      ),
      'as it came',
    );
  });
}
