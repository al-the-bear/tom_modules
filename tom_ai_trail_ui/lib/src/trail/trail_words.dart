/// The trail's words that no single widget draws: what *Copy* puts on the
/// clipboard, a notice line, and why a session operation was refused.
///
/// `tom_llm` hands out values only (webwork 05d_woneb17); this package words
/// them from `lib/resources/tom_ai_trail_ui_en.json`. [texts] is the caller's
/// (a widget passes its own); by default the package's scope at the root
/// ([tomAiTrailUiScope]), where an application mounts it.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart'
    show agentSdkRunCauseText;

import 'trail_scope.dart';

/// [entry] as plain text, in the reader's words.
String tomAiTrailCopyText(LlmTrailEntry entry, [TomTexts? texts]) {
  texts ??= TomTexts(tomAiTrailUiScope);
  return switch (entry) {
    LlmTrailRunEntry() => texts.text(
      'entry.copyRunText.label',
      params: {
        'purpose': entry.purpose,
        'provider': entry.providerId,
        'model': entry.model,
        'at': entry.at,
        'instruction': entry.instruction,
        'context':
            entry.contextSectionIds.isNotEmpty || entry.contextLength > 0,
        'sections': entry.contextSectionIds.length,
        'characters': entry.contextLength,
      },
    ),
    LlmTrailThinkingEntry() => texts.text(
      'entry.copyThinkingText.label',
      params: {'text': entry.text},
    ),
    // The model's own text, as it came.
    LlmTrailTextEntry() => entry.text,
    LlmTrailToolEntry() => texts.text(
      'entry.copyToolText.label',
      params: {
        'name': entry.name,
        'arguments': entry.argumentsJson,
        'status': entry.status.name,
        'result': entry.result?.text,
      },
    ),
    LlmTrailNoticeEntry() => tomAiTrailNoticeLine(entry, texts),
    LlmTrailSummaryEntry() => texts.text(
      'entry.summaryText.label',
      params: {
        'outcome': entry.outcome.name,
        'seconds': entry.duration.inMilliseconds / 1000,
        'toolCalls': entry.toolCalls,
        'rounds': entry.rounds,
        'model': entry.model,
        'input': entry.usage?.inputTokens,
        'output': entry.usage?.outputTokens,
        'cached': (entry.usage?.cacheReadTokens ?? 0) > 0
            ? entry.usage!.cacheReadTokens
            : null,
        'cost': entry.usage?.costUsd,
      },
    ),
  };
}

/// [entry]'s line in the reader's words: a session opening or closing, a
/// retry and a stall are worded from their values, and so is a run error with
/// a cause (`tom_tool_installer_ui` words it); a notice, and an error without
/// a cause, are the far end's message, shown as it came.
String tomAiTrailNoticeLine(LlmTrailNoticeEntry entry, [TomTexts? texts]) {
  texts ??= TomTexts(tomAiTrailUiScope);
  return switch (entry.event) {
    LlmSessionOpened(:final sessionKind) => texts.text(
      'notice.sessionOpenedText.label',
      params: {
        'session': entry.sessionId,
        'quest': sessionKind == LlmSessionKind.quest,
      },
    ),
    LlmSessionClosed(:final reason, :final message) =>
      reason == LlmSessionCloseReason.failed
          ? texts.text(
              'notice.sessionFailedText.label',
              params: {'session': entry.sessionId, 'message': message},
            )
          : texts.text(
              'notice.sessionClosedText.label',
              params: {'session': entry.sessionId, 'message': message},
            ),
    LlmRetry(:final attempt, :final delay, :final cause) => texts.text(
      'notice.retryText.label',
      params: {
        'attempt': attempt,
        'delay': delay == null ? null : delay.inMilliseconds / 1000,
        'cause': cause,
      },
    ),
    LlmStall(:final silence) => texts.text(
      'notice.stallText.label',
      params: {'silence': silence.inMilliseconds / 1000},
    ),
    LlmNotice(:final message) => message,
    // A cause is a value, worded where the Agent SDK side's values are; the
    // far end's own text, with none, is shown as it came.
    LlmRunError(:final message, :final cause) =>
      (cause == null
              ? null
              : agentSdkRunCauseText(cause, scope: texts.scope)) ??
          message,
    _ => '',
  };
}

/// Why a session operation could not be done, in the reader's words: a busy
/// session ([LlmSessionBusyException]), a refusal of the session registry
/// ([LlmSessionException.refusal]), or the sentence a caller with its own
/// words built ([LlmSessionException.message]). Null for any other error.
String? tomAiTrailSessionErrorText(Object error, [TomTexts? texts]) {
  texts ??= TomTexts(tomAiTrailUiScope);
  return switch (error) {
    LlmSessionBusyException(:final sessionId) => texts.text(
      'session.busyShortMessage.text',
      params: {'name': sessionId},
    ),
    LlmSessionException(refusal: LlmSessionRefusal.nameMissing) => texts.text(
      'session.nameMissingMessage.text',
    ),
    LlmSessionException(refusal: LlmSessionRefusal.questFolderTaken) =>
      texts.text('session.questFolderTakenMessage.text'),
    LlmSessionException(
      refusal: LlmSessionRefusal.unknownSession,
      :final subject,
    ) =>
      texts.text('session.unknownSessionMessage.text', params: {'id': subject}),
    LlmSessionException(:final message) => message,
    _ => null,
  };
}
