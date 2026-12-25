// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The Agent SDK side's values in the file's words (webwork
/// agentsdkreasons1): every message code, every Node finding and the
/// provider's unavailability render from
/// `lib/resources/tom_tool_installer_ui_en.json`, with no raw key and no
/// unfilled placeholder.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

/// A value for every parameter any code takes.
const _params = <String, Object?>{
  'floor': 20,
  'findings': [LlmNodeNothingLooked()],
  'path': '/usr/local/bin/node',
  'major': 16,
  'sdkVersion': '0.3.286',
  'platform': 'linux-ppc64',
  'shipped': ['darwin-arm64', 'linux-x64'],
  'dir': '/app/ai',
  'name': 'package.json',
  'package': '@anthropic-ai/claude-agent-sdk',
  'command': 'npm ci --omit=dev',
  'error': 'denied',
  'peer': 'zod',
  'expected': 'darwin-arm64',
  'found': ['linux-x64'],
  'foreign': ['linux-x64'],
  'files': ['package.json'],
  'npm': 'npm',
  'exitCode': 1,
  'tail': ['npm ERR! code ECONNREFUSED'],
  'problems': [AgentSdkMessage(AgentSdkMessageCode.sdkNoEntryPoint)],
  'nodeVersion': 'v22.22.3',
  'line': 'added 3 packages',
  'url': 'https://example.org/install',
  'envVar': 'TOM_AI_SERVER_SCRIPT',
  'output': ['Error: Cannot find module'],
  'seconds': 20,
  'transport': 'standalone-node',
  'host': '127.0.0.1',
  'minPort': 19900,
  'maxPort': 19909,
  'workspace': 'webwork',
  'count': 2,
  'ports': [19900, 19901],
  'port': 19900,
  'status': 401,
  'session': 'chat',
  'type': 'StateError',
};

void _expectWorded(String text, String what) {
  expect(text, isNot(contains('agentSdk.')), reason: what);
  expect(text, isNot(contains(r'${')), reason: what);
  expect(text, isNot(contains('%{')), reason: what);
  expect(text.trim(), isNotEmpty, reason: what);
}

void main() {
  group('agentSdkMessageText', () {
    test('AGENTSDKREASONS1-UI-1: every code has its words', () {
      for (final code in AgentSdkMessageCode.values) {
        _expectWorded(
          agentSdkMessageText(AgentSdkMessage(code, _params)),
          code.name,
        );
      }
    });

    test('AGENTSDKREASONS1-UI-2: the words say what the sentence said', () {
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.nodeTooOld, {
            'path': '/usr/local/bin/node',
            'major': 16,
            'floor': 20,
          }),
        ),
        '"/usr/local/bin/node" is Node 16, and the AI server needs Node 20 or '
        'newer — the Agent SDK runs the Claude Code CLI on it, and older '
        'runtimes cannot parse it. Upgrade Node, or point the setting at a '
        'newer installation.',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.platformNotShipped, {
            'sdkVersion': null,
            'platform': 'linux-ppc64',
            'shipped': ['darwin-arm64', 'linux-x64'],
          }),
        ),
        "Anthropic's Claude Agent SDK ships no Claude Code CLI for "
        'linux-ppc64 (it ships darwin-arm64, linux-x64), so the AI server '
        'cannot run with this Node.js.',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.npmFailed, {
            'exitCode': 1,
            'tail': <String>[],
          }),
        ),
        'npm ci failed with exit code 1.',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.checkingNode, {
            'path': null,
          }),
        ),
        'Checking Node.js (none found)…',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.installCheckFailed, {
            'problems': [
              AgentSdkMessage(AgentSdkMessageCode.cliNone, {'dir': '/x'}),
              AgentSdkMessage(AgentSdkMessageCode.sdkNoEntryPoint),
            ],
          }),
        ),
        'The installed server failed its check:\n'
        '• No Claude Code CLI package under "/x" — the SDK has nothing to '
        'spawn; the tree was installed with optional dependencies omitted.\n'
        "• The Agent SDK's manifest names no entry point (main).",
      );
    });

    test('AGENTSDKREASONS1-UI-3: a missing Node names the search\'s '
        'findings', () {
      final text = agentSdkMessageText(
        const AgentSdkMessage(AgentSdkMessageCode.nodeMissing, {
          'floor': 20,
          'findings': [
            LlmNodeFoundAt(
              LlmNodeCandidate(
                path: '/usr/local/bin/node',
                source: LlmNodeSource.usrLocal,
                outcome: LlmNodeLookOutcome.tooOld,
                version: 'v16.17.0',
                major: 16,
              ),
            ),
            LlmNodeNvmEmpty(),
          ],
        }),
      );
      expect(
        text,
        'No Node.js 20 or newer was found — "/usr/local/bin/node" is '
        'v16.17.0, below 20; nothing under ~/.nvm/versions/node. Install '
        'Node.js 20 or newer, or point the setting (Settings › AI › Node.js) '
        'at an existing installation.',
      );
    });
  });

  group('the transports\' own reasons', () {
    test('AGENTSDKREASONS2-UI-1: the words say what the sentences said', () {
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.serverExited, {
            'exitCode': 7,
            'output': <String>[],
          }),
        ),
        'The standalone AI server exited with code 7 before it was ready. It '
        'wrote nothing to stderr.',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.serverExited, {
            'exitCode': 7,
            'output': ['a', 'b'],
          }),
        ),
        'The standalone AI server exited with code 7 before it was ready. Its '
        'last output: a; b',
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.vsCodeWorkspaceAmbiguous, {
            'count': 2,
            'workspace': 'webwork',
            'ports': [19900, 19901],
            'port': 19900,
          }),
        ),
        startsWith(
          '2 VS Code windows report the workspace "webwork" (ports 19900, '
          '19901). AI is using 19900.',
        ),
      );
      expect(
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.vsCodeNotServing, {
            'host': '127.0.0.1',
            'minPort': 19900,
            'maxPort': 19909,
          }),
        ),
        startsWith('VS Code is not serving AI on 127.0.0.1:19900–19909.'),
      );
    });
  });

  group('agentSdkNodeFindingsText', () {
    test('AGENTSDKREASONS1-UI-4: every finding and outcome has its words', () {
      LlmNodeFinding at(LlmNodeLookOutcome outcome, {String? version}) =>
          LlmNodeFoundAt(
            LlmNodeCandidate(
              path: '/n',
              source: LlmNodeSource.setting,
              outcome: outcome,
              version: version,
            ),
          );
      expect(
        agentSdkNodeFindingsText([
          at(LlmNodeLookOutcome.absent),
          at(LlmNodeLookOutcome.notRunnable),
          at(LlmNodeLookOutcome.tooOld, version: 'v18.0.0'),
          at(LlmNodeLookOutcome.accepted, version: 'v22.0.0'),
          at(LlmNodeLookOutcome.accepted),
          const LlmNodePathEmpty(),
          const LlmNodeNotOnPath(['/usr/bin', '/bin']),
          const LlmNodeNvmEmpty(),
          const LlmNodeFixedPlacesEmpty([
            '/opt/homebrew/bin/node',
            '/usr/local/bin/node',
          ]),
          const LlmNodeGiven('/x/node'),
          const LlmNodeNothingLooked(),
        ], 20),
        '"/n" does not exist (the Node.js path setting); '
        '"/n" could not be run (the Node.js path setting); '
        '"/n" is v18.0.0, below 20 (the Node.js path setting); '
        '"/n" is v22.0.0 (the Node.js path setting); '
        '"/n" runs, version unknown (the Node.js path setting); '
        'PATH is empty; no node on PATH (/usr/bin:/bin); '
        'nothing under ~/.nvm/versions/node; '
        'no /opt/homebrew/bin/node or /usr/local/bin/node; '
        '"/x/node", as given; nothing was looked at',
      );
      expect(
        agentSdkNodeFindingsText([
          const LlmNodeFoundAt(
            LlmNodeCandidate(
              path: '/usr/bin/node',
              source: LlmNodeSource.path,
              outcome: LlmNodeLookOutcome.accepted,
              version: 'v22.1.0',
            ),
          ),
        ], 20),
        '"/usr/bin/node" is v22.1.0',
      );
    });
  });

  group('agentSdkUnavailabilityText', () {
    test('AGENTSDKREASONS1-UI-5: one transport, several, none', () {
      expect(
        agentSdkUnavailabilityText(
          const LlmUnavailability([
            LlmUnavailableTransport(
              transportId: 'standalone',
              cause: AgentSdkMessage(AgentSdkMessageCode.serverOutdated, {
                'url': 'https://example.org/install',
              }),
            ),
          ]),
        ),
        'AI features are unavailable: The installed AI server is from an '
        'earlier version of this app. Select Install to update it (see '
        'https://example.org/install).',
      );
      expect(
        agentSdkUnavailabilityText(
          const LlmUnavailability([
            LlmUnavailableTransport(transportId: 'hosted', reason: 'refused'),
          ]),
        ),
        'AI features are unavailable: refused.',
      );
      expect(
        agentSdkUnavailabilityText(
          const LlmUnavailability([
            LlmUnavailableTransport(transportId: 'hosted'),
            LlmUnavailableTransport(
              transportId: 'standalone',
              cause: AgentSdkMessage(AgentSdkMessageCode.installRunning),
            ),
          ]),
        ),
        'AI features are unavailable:\n'
        '• hosted: not reachable\n'
        '• standalone: An install is already running.',
      );
      expect(
        agentSdkUnavailabilityText(const LlmUnavailability([])),
        'AI features are unavailable: no AI server could be reached.',
      );
    });
  });

  group('agentSdkRunCauseText', () {
    test('AGENTSDKREASONS3-UI-1: a run error\'s cause is worded as its '
        'message or the gate\'s account', () {
      expect(
        agentSdkRunCauseText(
          agentSdkRunCause(
            const AgentSdkMessage(AgentSdkMessageCode.credentialRejected, {
              'status': 401,
            }),
          )!,
        ),
        agentSdkMessageText(
          const AgentSdkMessage(AgentSdkMessageCode.credentialRejected, {
            'status': 401,
          }),
        ),
      );
      expect(
        agentSdkRunCauseText(
          const LlmCause('agentSdk.sessionStopped', {'session': 'chat'}),
        ),
        'The chat AI session stopped.',
      );
      const gate = LlmUnavailability([
        LlmUnavailableTransport(transportId: 'hosted', reason: 'refused'),
      ]);
      expect(
        agentSdkRunCauseText(agentSdkRunCause(gate)!),
        agentSdkUnavailabilityText(gate),
      );
    });

    test('AGENTSDKREASONS3-UI-2: a cause of another vocabulary has no words '
        'here', () {
      expect(agentSdkRunCauseText(const LlmCause('other.thing')), isNull);
      expect(
        agentSdkRunCauseText(const LlmCause('agentSdk.noSuchCode')),
        isNull,
      );
    });
  });
}
