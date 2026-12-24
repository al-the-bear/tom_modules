// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The words `tom_tool_installer_ui` makes from the Agent SDK side's values:
/// what its installer, its checks and its Node probe say
/// ([agentSdkMessageText]), where a Node search looked and what it found
/// ([agentSdkNodeFindingsText]), and why the AI provider's availability gate
/// is shut ([agentSdkUnavailabilityText]), and why a run failed
/// ([agentSdkRunCauseText]).
///
/// Web-safe: it reads values, never the machine.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'tool_installer_ui_scope.dart';

/// [message] in the user's words: the entry of its code
/// (`agentSdk.<code>Message`) with its parameters, read under [scope]
/// (default the current one) when the package is mounted there, else under
/// the package's scope at the root. A list of findings is worded by
/// [agentSdkNodeFindingsText], a list of messages one by one.
String agentSdkMessageText(AgentSdkMessage message, {TomScope? scope}) {
  final s = tomToolInstallerUiScopeFor(scope ?? TomScope.current);
  final texts = TomTexts(s);
  final p = message.params;
  return switch (message.code) {
    AgentSdkMessageCode.nodeMissing => texts.text(
      'agentSdk.nodeMissingMessage.text',
      params: {
        'floor': p['floor'],
        'findings': agentSdkNodeFindingsText(
          [...?(p['findings'] as List?)?.whereType<LlmNodeFinding>()],
          (p['floor'] as int?) ?? llmRequiredNodeMajorVersion,
          scope: s,
        ),
      },
    ),
    AgentSdkMessageCode.nodeNotRunnable => texts.text(
      'agentSdk.nodeNotRunnableMessage.text',
      params: {'path': p['path'], 'floor': p['floor']},
    ),
    AgentSdkMessageCode.nodeTooOld => texts.text(
      'agentSdk.nodeTooOldMessage.text',
      params: {'path': p['path'], 'major': p['major'], 'floor': p['floor']},
    ),
    AgentSdkMessageCode.platformUnsupported => texts.text(
      'agentSdk.platformUnsupportedMessage.text',
      params: {'sdkVersion': p['sdkVersion'], 'platform': p['platform']},
    ),
    AgentSdkMessageCode.platformWindowsOnArm => texts.text(
      'agentSdk.platformWindowsOnArmMessage.text',
      params: {'sdkVersion': p['sdkVersion'], 'floor': p['floor']},
    ),
    AgentSdkMessageCode.platformNotShipped => texts.text(
      'agentSdk.platformNotShippedMessage.text',
      params: {
        'sdkVersion': p['sdkVersion'],
        'platform': p['platform'],
        'shipped': p['shipped'],
      },
    ),
    AgentSdkMessageCode.stagingSourceMissing => texts.text(
      'agentSdk.stagingSourceMissingMessage.text',
      params: {'dir': p['dir']},
    ),
    AgentSdkMessageCode.stagingFileMissing => texts.text(
      'agentSdk.stagingFileMissingMessage.text',
      params: {'name': p['name'], 'dir': p['dir']},
    ),
    AgentSdkMessageCode.sourceMissing => texts.text(
      'agentSdk.sourceMissingMessage.text',
      params: {'dir': p['dir']},
    ),
    AgentSdkMessageCode.sourceFileMissing => texts.text(
      'agentSdk.sourceFileMissingMessage.text',
      params: {'name': p['name'], 'path': p['path']},
    ),
    AgentSdkMessageCode.sourceFileEmpty => texts.text(
      'agentSdk.sourceFileEmptyMessage.text',
      params: {'name': p['name'], 'path': p['path']},
    ),
    AgentSdkMessageCode.lockfileWithoutSdk => texts.text(
      'agentSdk.lockfileWithoutSdkMessage.text',
      params: {'package': p['package']},
    ),
    AgentSdkMessageCode.lockfileWithoutPlatforms => texts.text(
      'agentSdk.lockfileWithoutPlatformsMessage.text',
    ),
    AgentSdkMessageCode.sourceCarriesNodeModules => texts.text(
      'agentSdk.sourceCarriesNodeModulesMessage.text',
      params: {'dir': p['dir']},
    ),
    AgentSdkMessageCode.sourceCarriesSdk => texts.text(
      'agentSdk.sourceCarriesSdkMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.payloadNotInstalled => texts.text(
      'agentSdk.payloadNotInstalledMessage.text',
      params: {'dir': p['dir'], 'command': p['command']},
    ),
    AgentSdkMessageCode.scriptMissing => texts.text(
      'agentSdk.scriptMissingMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.scriptEmpty => texts.text(
      'agentSdk.scriptEmptyMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.manifestMissing => texts.text(
      'agentSdk.manifestMissingMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.manifestEmpty => texts.text(
      'agentSdk.manifestEmptyMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.sdkNotInstalled => texts.text(
      'agentSdk.sdkNotInstalledMessage.text',
      params: {'dir': p['dir']},
    ),
    AgentSdkMessageCode.sdkManifestUnreadable => texts.text(
      'agentSdk.sdkManifestUnreadableMessage.text',
      params: {'error': p['error']},
    ),
    AgentSdkMessageCode.sdkNoEntryPoint => texts.text(
      'agentSdk.sdkNoEntryPointMessage.text',
    ),
    AgentSdkMessageCode.sdkEntryPointMissing => texts.text(
      'agentSdk.sdkEntryPointMissingMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.sdkEntryPointEmpty => texts.text(
      'agentSdk.sdkEntryPointEmptyMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.sdkPeerMissing => texts.text(
      'agentSdk.sdkPeerMissingMessage.text',
      params: {'peer': p['peer'], 'dir': p['dir']},
    ),
    AgentSdkMessageCode.cliNone => texts.text(
      'agentSdk.cliNoneMessage.text',
      params: {'dir': p['dir']},
    ),
    AgentSdkMessageCode.cliWrongPlatform => texts.text(
      'agentSdk.cliWrongPlatformMessage.text',
      params: {'expected': p['expected'], 'found': p['found']},
    ),
    AgentSdkMessageCode.cliForeignPlatforms => texts.text(
      'agentSdk.cliForeignPlatformsMessage.text',
      params: {'expected': p['expected'], 'foreign': p['foreign']},
    ),
    AgentSdkMessageCode.cliMissing => texts.text(
      'agentSdk.cliMissingMessage.text',
      params: {'platform': p['platform'], 'path': p['path']},
    ),
    AgentSdkMessageCode.cliEmpty => texts.text(
      'agentSdk.cliEmptyMessage.text',
      params: {'platform': p['platform'], 'path': p['path']},
    ),
    AgentSdkMessageCode.cliNotExecutable => texts.text(
      'agentSdk.cliNotExecutableMessage.text',
      params: {'platform': p['platform'], 'path': p['path']},
    ),
    AgentSdkMessageCode.installSourceMissing => texts.text(
      'agentSdk.installSourceMissingMessage.text',
      params: {'files': p['files'], 'dir': p['dir']},
    ),
    AgentSdkMessageCode.installLockfileWithoutSdk => texts.text(
      'agentSdk.installLockfileWithoutSdkMessage.text',
    ),
    AgentSdkMessageCode.installPrepareFailed => texts.text(
      'agentSdk.installPrepareFailedMessage.text',
      params: {'path': p['path'], 'error': p['error']},
    ),
    AgentSdkMessageCode.npmNotRunnable => texts.text(
      'agentSdk.npmNotRunnableMessage.text',
      params: {'npm': p['npm'], 'error': p['error'], 'floor': p['floor']},
    ),
    AgentSdkMessageCode.npmFailed => texts.text(
      'agentSdk.npmFailedMessage.text',
      params: {'exitCode': p['exitCode'], 'tail': p['tail']},
    ),
    AgentSdkMessageCode.installCheckFailed => texts.text(
      'agentSdk.installCheckFailedMessage.text',
      params: {
        'problems': [
          for (final problem
              in (p['problems'] as List? ?? const [])
                  .whereType<AgentSdkMessage>())
            agentSdkMessageText(problem, scope: s),
        ],
      },
    ),
    AgentSdkMessageCode.installMoveFailed => texts.text(
      'agentSdk.installMoveFailedMessage.text',
      params: {'dir': p['dir'], 'error': p['error']},
    ),
    AgentSdkMessageCode.checkingNode => texts.text(
      'agentSdk.checkingNodeMessage.text',
      params: {'path': p['path']},
    ),
    AgentSdkMessageCode.installing => texts.text(
      'agentSdk.installingMessage.text',
      params: {
        'nodeVersion': p['nodeVersion'],
        'platform': p['platform'],
        'sdkVersion': p['sdkVersion'],
        'dir': p['dir'],
      },
    ),
    AgentSdkMessageCode.runningNpm => texts.text(
      'agentSdk.runningNpmMessage.text',
      params: {'command': p['command']},
    ),
    AgentSdkMessageCode.npmOutput => texts.text(
      'agentSdk.npmOutputMessage.text',
      params: {'line': p['line']},
    ),
    AgentSdkMessageCode.checkingInstall => texts.text(
      'agentSdk.checkingInstallMessage.text',
    ),
    AgentSdkMessageCode.installed => texts.text(
      'agentSdk.installedMessage.text',
      params: {'platform': p['platform']},
    ),
    AgentSdkMessageCode.serverNotInstalled => texts.text(
      'agentSdk.serverNotInstalledMessage.text',
      params: {'url': p['url']},
    ),
    AgentSdkMessageCode.serverOutdated => texts.text(
      'agentSdk.serverOutdatedMessage.text',
      params: {'url': p['url']},
    ),
    AgentSdkMessageCode.installedOutsideApp => texts.text(
      'agentSdk.installedOutsideAppMessage.text',
      params: {'envVar': p['envVar']},
    ),
    AgentSdkMessageCode.nothingToInstall => texts.text(
      'agentSdk.nothingToInstallMessage.text',
    ),
    AgentSdkMessageCode.installRunning => texts.text(
      'agentSdk.installRunningMessage.text',
    ),
    AgentSdkMessageCode.serverScriptNotFound => texts.text(
      'agentSdk.serverScriptNotFoundMessage.text',
      params: {'path': p['path'], 'envVar': p['envVar']},
    ),
    AgentSdkMessageCode.configDirFailed => texts.text(
      'agentSdk.configDirFailedMessage.text',
      params: {'error': p['error']},
    ),
    AgentSdkMessageCode.serverNoPort => texts.text(
      'agentSdk.serverNoPortMessage.text',
    ),
    AgentSdkMessageCode.serverUnreadableReadyLine => texts.text(
      'agentSdk.serverUnreadableReadyLineMessage.text',
      params: {'error': p['error']},
    ),
    AgentSdkMessageCode.serverClosedWhileStarting => texts.text(
      'agentSdk.serverClosedWhileStartingMessage.text',
    ),
    AgentSdkMessageCode.serverExited => texts.text(
      'agentSdk.serverExitedMessage.text',
      params: {'exitCode': p['exitCode'], 'output': p['output']},
    ),
    AgentSdkMessageCode.serverStartTimeout => texts.text(
      'agentSdk.serverStartTimeoutMessage.text',
      params: {'seconds': p['seconds']},
    ),
    AgentSdkMessageCode.notConnected => texts.text(
      'agentSdk.notConnectedMessage.text',
      params: {'transport': p['transport']},
    ),
    AgentSdkMessageCode.vsCodeNotServing => texts.text(
      'agentSdk.vsCodeNotServingMessage.text',
      params: {
        'host': p['host'],
        'minPort': p['minPort'],
        'maxPort': p['maxPort'],
      },
    ),
    AgentSdkMessageCode.vsCodeWorkspaceNotFound => texts.text(
      'agentSdk.vsCodeWorkspaceNotFoundMessage.text',
      params: {
        'host': p['host'],
        'minPort': p['minPort'],
        'maxPort': p['maxPort'],
        'workspace': p['workspace'],
      },
    ),
    AgentSdkMessageCode.vsCodeWorkspaceAmbiguous => texts.text(
      'agentSdk.vsCodeWorkspaceAmbiguousMessage.text',
      params: {
        'count': p['count'],
        'workspace': p['workspace'],
        'ports': p['ports'],
        'port': p['port'],
      },
    ),
    AgentSdkMessageCode.serverConnectFailed => texts.text(
      'agentSdk.serverConnectFailedMessage.text',
      params: {'host': p['host'], 'port': p['port']},
    ),
    AgentSdkMessageCode.noServerReachable => texts.text(
      'agentSdk.noServerReachableMessage.text',
    ),
    AgentSdkMessageCode.credentialRejected => texts.text(
      'agentSdk.credentialRejectedMessage.text',
      params: {'status': p['status']},
    ),
    AgentSdkMessageCode.runFailed => texts.text(
      'agentSdk.runFailedMessage.text',
    ),
    AgentSdkMessageCode.messageUnreadable => texts.text(
      'agentSdk.messageUnreadableMessage.text',
      params: {'error': p['error']},
    ),
    AgentSdkMessageCode.transportFailed => texts.text(
      'agentSdk.transportFailedMessage.text',
      params: {'type': p['type']},
    ),
    AgentSdkMessageCode.runStalled => texts.text(
      'agentSdk.runStalledMessage.text',
      params: {'seconds': p['seconds']},
    ),
    AgentSdkMessageCode.sessionStartFailed => texts.text(
      'agentSdk.sessionStartFailedMessage.text',
      params: {'session': p['session'], 'type': p['type']},
    ),
    AgentSdkMessageCode.sessionStopped => texts.text(
      'agentSdk.sessionStoppedMessage.text',
      params: {'session': p['session']},
    ),
    AgentSdkMessageCode.sessionFailed => texts.text(
      'agentSdk.sessionFailedMessage.text',
      params: {'session': p['session'], 'error': p['error']},
    ),
    AgentSdkMessageCode.sessionClosed => texts.text(
      'agentSdk.sessionClosedMessage.text',
      params: {'session': p['session']},
    ),
  };
}

/// A run error's [cause] (what `LlmRunError.cause` carries, made by
/// [agentSdkRunCause]) in the user's words: an [AgentSdkMessage] worded by
/// [agentSdkMessageText], the gate's account by [agentSdkUnavailabilityText].
/// Null for a cause of another vocabulary or a code this version does not
/// know; the caller then shows the run error's own message. Read under
/// [scope] as [agentSdkMessageText] reads.
String? agentSdkRunCauseText(LlmCause cause, {TomScope? scope}) =>
    switch (agentSdkFromRunCause(cause)) {
      final AgentSdkMessage message => agentSdkMessageText(
        message,
        scope: scope,
      ),
      final LlmUnavailability unavailability => agentSdkUnavailabilityText(
        unavailability,
        scope: scope,
      ),
      _ => null,
    };

/// Where a Node search looked and what it found
/// (`LlmNodeResolution.findings`), in the user's words: one clause per
/// finding, joined (`agentSdk.nodeFindings.*`); [floor] is the version the
/// search required. Read under [scope] as [agentSdkMessageText] reads.
String agentSdkNodeFindingsText(
  List<LlmNodeFinding> findings,
  int floor, {
  TomScope? scope,
}) {
  final texts = TomTexts(tomToolInstallerUiScopeFor(scope ?? TomScope.current));
  return texts.text(
    'agentSdk.nodeFindings.listMessage.text',
    params: {
      'findings': [
        for (final finding in findings)
          switch (finding) {
            LlmNodeFoundAt(:final candidate) => _foundAt(
              texts,
              candidate,
              floor,
            ),
            LlmNodePathEmpty() => texts.text(
              'agentSdk.nodeFindings.pathEmptyMessage.text',
            ),
            LlmNodeNotOnPath(:final path) => texts.text(
              'agentSdk.nodeFindings.notOnPathMessage.text',
              params: {'path': path},
            ),
            LlmNodeNvmEmpty() => texts.text(
              'agentSdk.nodeFindings.nvmEmptyMessage.text',
            ),
            LlmNodeFixedPlacesEmpty(:final places) => texts.text(
              'agentSdk.nodeFindings.fixedPlacesEmptyMessage.text',
              params: {'places': places},
            ),
            LlmNodeGiven(:final path) => texts.text(
              'agentSdk.nodeFindings.givenMessage.text',
              params: {'path': path},
            ),
            LlmNodeNothingLooked() => texts.text(
              'agentSdk.nodeFindings.nothingLookedMessage.text',
            ),
          },
      ],
    },
  );
}

String _foundAt(TomTexts texts, LlmNodeCandidate c, int floor) {
  final setting = c.source == LlmNodeSource.setting;
  return switch (c.outcome) {
    LlmNodeLookOutcome.absent => texts.text(
      'agentSdk.nodeFindings.absentMessage.text',
      params: {'path': c.path, 'setting': setting},
    ),
    LlmNodeLookOutcome.notRunnable => texts.text(
      'agentSdk.nodeFindings.notRunnableMessage.text',
      params: {'path': c.path, 'setting': setting},
    ),
    LlmNodeLookOutcome.tooOld => texts.text(
      'agentSdk.nodeFindings.tooOldMessage.text',
      params: {
        'path': c.path,
        'version': c.version,
        'floor': floor,
        'setting': setting,
      },
    ),
    LlmNodeLookOutcome.accepted when c.version == null => texts.text(
      'agentSdk.nodeFindings.acceptedUnknownVersionMessage.text',
      params: {'path': c.path, 'setting': setting},
    ),
    LlmNodeLookOutcome.accepted => texts.text(
      'agentSdk.nodeFindings.acceptedMessage.text',
      params: {'path': c.path, 'version': c.version, 'setting': setting},
    ),
  };
}

/// Why the AI provider's availability gate is shut ([unavailability], what
/// `LlmProvider.unavailability` hands out), in the user's words
/// (`agentSdk.unavailable.*`): each transport's [AgentSdkMessage] cause
/// worded by [agentSdkMessageText], else the transport's own sentence, else
/// "not reachable"; one transport in one sentence, several as a list naming
/// each. Read under [scope] as [agentSdkMessageText] reads.
String agentSdkUnavailabilityText(
  LlmUnavailability unavailability, {
  TomScope? scope,
}) {
  final s = tomToolInstallerUiScopeFor(scope ?? TomScope.current);
  final texts = TomTexts(s);
  String reasonOf(LlmUnavailableTransport failure) => switch (failure) {
    LlmUnavailableTransport(cause: final AgentSdkMessage cause) =>
      agentSdkMessageText(cause, scope: s),
    LlmUnavailableTransport(reason: final String reason) => reason,
    _ => texts.text('agentSdk.unavailable.notReachableMessage.text'),
  };
  final failures = unavailability.failures;
  if (failures.isEmpty) {
    return texts.text('agentSdk.unavailable.noneMessage.text');
  }
  if (failures.length == 1) {
    final reason = reasonOf(failures.single);
    return texts.text(
      'agentSdk.unavailable.oneMessage.text',
      // A transport's own sentence may come without its full stop; the one
      // sentence shown gets one, not two.
      params: {
        'reason': RegExp(r'[.!?…]$').hasMatch(reason) ? reason : '$reason.',
      },
    );
  }
  return texts.text(
    'agentSdk.unavailable.manyMessage.text',
    params: {
      'failures': [
        for (final failure in failures)
          texts.text(
            'agentSdk.unavailable.transportMessage.text',
            params: {
              'transport': failure.transportId,
              'reason': reasonOf(failure),
            },
          ),
      ],
    },
  );
}
