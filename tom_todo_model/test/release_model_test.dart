/// The release model's keys (release_cycles part-todo-model, collab_execution
/// part-todo-model): processes, events, products and releases, reference
/// entries, the issue item, the status `failed`, the rules `check()` and the
/// resolver enforce, and the resolver itself.
///
///   RM-1 every new key round-trips (processes with a position and with a
///        status, a release todo with a release phase todo, the issue item,
///        a failed todo, events, spec, a pointer)
///   RM-2 the field order: the new keys in TomItem.fields and the workflow
///        fields; guidelines_text after guidelines, finished_prompt after
///        instructions
///   RM-3 the status failed: open, needs attention, not terminal
///   RM-4 the single-item rules, each failing and passing
///   RM-5 the issue item's check, each failing and passing
///   RM-6 the issues file family
///   RM-7 the resolver: pointers, nested groups, a stub, a deleted record,
///        a pointer to a pointer, a cycle, the derived release membership
///   RM-8 the rules across todos, each failing and passing
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

TomItem roundTrip(TomItem item) {
  final map = item.toMap();
  final read = TomItem.fromMap(jsonDecode(jsonEncode(map)) as Map);
  expect(read.toMap(), map);
  expect(read, item);
  return read;
}

Matcher refused(Pattern message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(message)),
);

/// A todo file's text (JSON is YAML).
String file(List<Map<String, Object?>> todos) => jsonEncode({'todos': todos});

Map<String, Object?> todo(
  String id, {
  String status = 'not-started',
  List<String> members = const [],
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'title': id,
  'status': members.isEmpty ? status : 'group',
  if (members.isNotEmpty) 'comprised_of': members,
  ...extra,
};

Map<String, Object?> pointer(String id, String quest) => {
  'id': id,
  'ref': '$quest/$id',
};

void main() {
  group('RM-1 round trips', () {
    test('a process with a position, one with a status, history capped', () {
      final item = TomItem(
        id: 'spec1',
        workflow: TomItemWorkflow(
          processes: [
            TomTodoProcess(
              process: 'tom_specs',
              run: 'uam',
              position: {
                'stack': [
                  {'phase': 'phase2', 'step': 'deepening', 'stepIteration': 2},
                ],
              },
              variables: {'process-subject': 'Specification of Tom UAM 1.0.0'},
              history: [
                TomTodoProcessMove(
                  position: 'phase2/deepening',
                  at: '2026-12-07T10:15+01:00',
                  by: 'agent',
                ),
              ],
            ),
            TomTodoProcess(
              process: 'negotiation',
              owner: 'tom_uam',
              status: 'in-negotiation',
              history: [
                TomTodoProcessMove(status: 'drafted', at: '2026-12-01'),
                TomTodoProcessMove(status: 'sent', at: '2026-12-02T09:00Z'),
              ],
            ),
          ],
        ),
      );
      final read = roundTrip(item);
      expect(
        read.workflow!.processes.first.variables['process-subject'],
        startsWith('Specification'),
      );
      expect(read.toMap()['processes'], hasLength(2));
      final p = read.workflow!.processes.last;
      for (var i = 0; i < 12; i++) {
        p.addMove(TomTodoProcessMove(status: 's$i', at: '2026-12-07'));
      }
      expect(p.history, hasLength(TomTodoProcess.defaultHistoryLimit));
      expect(p.history.last.status, 's11', reason: 'newest last');
      p.addMove(TomTodoProcessMove(status: 'x', at: '2026-12-07'), limit: 3);
      expect(p.history.map((h) => h.status), ['s10', 's11', 'x']);
    });

    test('a release todo with a release phase todo, and a planned todo', () {
      final release = TomItem(
        id: 'rel1',
        status: TomTodoStatus.group,
        comprisedOf: const ['relph1'],
        workflow: TomItemWorkflow(
          groupKind: TomTodoGroupKind.release,
          product: 'tom_uam',
          release: 'tom_uam@1.1.0',
          workType: 'release_cycle',
          revisioningMode: TomTodoRevisioningMode.releasebranchStrict,
          review: TomTodoReview.review,
          onDone: TomTodoOnDone(
            instructions: 'Report',
            finishedPrompt: 'The release group is finished.',
          ),
        ),
      );
      final phase = TomItem(
        id: 'relph1',
        status: TomTodoStatus.group,
        comprisedOf: const ['a1', 'a2', 'tom_core/b1'],
        workflow: TomItemWorkflow(
          groupKind: TomTodoGroupKind.releasePhase,
          releasePhase: 'gate2',
          product: 'tom_uam',
          phases: const [
            ['a1', 'tom_core/b1'],
            ['a2'],
          ],
        ),
      );
      final planned = TomItem(
        id: 'a1',
        workflow: TomItemWorkflow(
          product: 'tom_uam',
          changeItem: 'tom_uam@1.1.0#CHI-ITEM-3',
          workAnalysis: 'Extend the export handler.',
          guidelines: const {
            'dart': ['packages'],
          },
          guidelinesText: 'Keep the API stable.',
          originCorrelationId: 'ISS-7',
          internalCorrelationId: 'corr-12',
          remindTarget: 'tom_uam/default',
          remindPrompt: 'Check the export.',
          spec: TomTodoSpec({
            'provider': 'tom_core',
            'form': 'change',
            'interface': 'TenantExport',
            'neededBy': {
              'changeItems': ['tom_uam@1.1.0#CHI-ITEM-3'],
              'stages': ['gate2'],
            },
            'changeItems': ['tom_core@2.0.0#CHI-ITEM-1'],
            'generated': [
              {
                'todo': 'tom_core/b1',
                'flow': 'tracking',
                'flowStatus': 'filed',
                'status': 'not-started',
              },
            ],
            'later': 'a key of a later tom_specs, kept',
          }),
          onEvent: [
            TomTodoEvent(
              when: TomTodoEventWhen.flow,
              flow: 'negotiation',
              to: 'agreed',
              action: const [
                TomTodoEventAction.dependencyUpdate,
                TomTodoEventAction.notify,
              ],
              quest: 'tom_uam',
              run: 'default',
              instructions: 'Update the PRM.',
            ),
            TomTodoEvent(
              when: TomTodoEventWhen.memberAdded,
              action: const [TomTodoEventAction.notify],
            ),
          ],
        ),
      );
      roundTrip(release);
      roundTrip(phase);
      final read = roundTrip(planned);
      expect(read.workflow!.spec!.form, TomTodoSpecForm.change);
      expect(read.workflow!.spec!.values['later'], startsWith('a key'));
      expect(release.toMap()['review'], 'review');
      expect(release.toMap()['revisioning_mode'], 'releasebranch-strict');
      expect(release.toMap()['on_done'], {
        'instructions': 'Report',
        'finished_prompt': 'The release group is finished.',
      });
    });

    test('the issue item, a failed todo, a pointer, candidates', () {
      final issue = TomItem(
        id: 'UAM-alghAb',
        itemTypes: const [TomTodoItemTypes.issue],
        headline: 'Export fails on empty tenants',
        issue: TomItemIssue(
          severity: 'high',
          reporter: {'login': 'al-the-bear'},
          report: {
            'repo': 'al-the-bear/tom_uam',
            'number': 42,
            'url': 'https://github.com/al-the-bear/tom_uam/issues/42',
          },
          labels: const ['bug'],
          context: 'Tenant export',
          expected: 'An empty file',
          rootCause: 'A null list',
          resolution: 'Fixed in CI-3',
          duplicateOf: 'UAM-algfAa',
          candidate: 'tom_uam/cand3_algh-export',
          changeItems: const ['tom_uam@1.1.0#CHI-ITEM-3'],
          tests: [
            {
              'project': 'tom_uam_server',
              'module': 'export',
              'ids': ['EXP-4'],
              'scanned': '2026-12-07T10:00Z',
              'spec_sections': ['FRE-REQU-EXPORT'],
            },
          ],
          mirror: {'status': 'open', 'at': '2026-12-07T10:00+01:00'},
          migratedFrom: {
            'repo': 'al-the-bear/tom_uam',
            'number': 42,
            'ids': ['uam42'],
          },
        ),
      );
      final read = roundTrip(issue);
      expect(read.types(), {TomItemType.issue});
      expect(read.issue!.effectiveSeverity, TomIssueSeverity.high);
      expect(TomItemIssue().effectiveSeverity, TomIssueSeverity.normal);
      expect(read.toMap().keys.last, 'issue');

      roundTrip(TomItem(id: 'f1', status: TomTodoStatus.failed));
      expect(
        TomItem.fromMap({'id': 'f1', 'status': 'failed'}).status,
        TomTodoStatus.failed,
      );

      final ptr = TomItem.fromMap(pointer('01b_rel4_alek-x', 'tom_uam'));
      expect(ptr.isPointer, isTrue);
      expect(ptr.toMap(), pointer('01b_rel4_alek-x', 'tom_uam'));
      expect(ptr.copy().toMap(), ptr.toMap());

      roundTrip(
        TomItem(
          id: 'cand1',
          status: TomTodoStatus.group,
          workflow: TomItemWorkflow(
            groupKind: TomTodoGroupKind.candidates,
            product: 'tom_uam',
          ),
        ),
      );
    });
  });

  group('RM-2 the field order', () {
    test('the new keys in the flat form and the workflow fields', () {
      final flat = TomItem.fields.toList();
      expect(flat.sublist(0, 2), ['id', 'ref']);
      expect(flat[flat.indexOf('description') + 1], 'work_analysis');
      expect(
        flat.sublist(flat.indexOf('categories') + 1, flat.indexOf('scope')),
        ['product', 'release', 'release_phase', 'change_item'],
      );
      expect(
        flat.sublist(
          flat.indexOf('comprised_of') + 1,
          flat.indexOf('blocked_until'),
        ),
        ['phases', 'generated', 'group_kind', 'work_type'],
      );
      expect(
        flat,
        containsAllInOrder([
          'remind_count',
          'remind_target',
          'remind_prompt',
          'due_reminded',
        ]),
      );
      expect(
        flat,
        containsAllInOrder([
          'source',
          'spec',
          'origin_correlation_id',
          'internal_correlation_id',
          'created',
        ]),
      );
      expect(flat[flat.indexOf('guidelines') + 1], 'guidelines_text');
      expect(
        flat,
        containsAllInOrder([
          'chat_variables',
          'revisioning_mode',
          'review',
          'review_round',
          'rework_round',
          'derived_from',
        ]),
      );
      expect(
        flat.sublist(flat.indexOf('on_done'), flat.indexOf('on_done') + 5),
        ['on_done', 'on_event', 'migrated_from', 'processes', 'filed_by'],
      );
      expect(flat.last, 'issue');
      final wf = TomItemWorkflow.fields;
      expect(wf[wf.indexOf('guidelines') + 1], 'guidelines_text');
      expect(
        wf,
        containsAllInOrder(['scope', 'work_analysis', 'execution_role']),
      );
      expect(
        wf,
        containsAllInOrder(['on_done', 'on_event', 'processes', 'last_answer']),
      );
      final onDone = TomTodoOnDone.fields.toList();
      expect(onDone[onDone.indexOf('instructions') + 1], 'finished_prompt');
      expect(TomItemIssue.fields, [
        'severity',
        'reporter',
        'report',
        'labels',
        'context',
        'expected',
        'root_cause',
        'resolution',
        'duplicate_of',
        'candidate',
        'change_items',
        'tests',
        'mirror',
        'migrated_from',
      ]);
    });

    test('an item writes its keys in that order', () {
      final item = TomItem(
        id: 'o1',
        status: TomTodoStatus.group,
        comprisedOf: const ['m1'],
        workflow: TomItemWorkflow(
          processes: [TomTodoProcess(process: 'p', status: 's')],
          phases: const [
            ['m1'],
          ],
          product: 'tom_uam',
          workAnalysis: 'how',
          guidelinesText: 'text',
          remindPrompt: 'r',
        ),
      );
      final keys = item.toMap().keys.toList();
      expect(TomItem.fields.where(keys.contains).toList(), keys);
    });
  });

  group('RM-3 the status failed', () {
    test('open, needs attention, not terminal', () {
      expect(TomTodoStatus.failed.wire, 'failed');
      expect(TomTodoStatus.failed.isOpen, isTrue);
      expect(TomTodoStatus.failed.needsAttention, isTrue);
      expect(TomTodoStatus.failed.isTerminal, isFalse);
      expect(TomTodoStatus.decisionNeeded.needsAttention, isTrue);
      expect(TomTodoStatus.inProgress.needsAttention, isFalse);
      expect(TomTodoStatus.values.where((s) => s.isTerminal), [
        TomTodoStatus.completed,
        TomTodoStatus.cancelled,
      ]);
      expect(TomTodoStatus.values.where((s) => !s.isOpen), [
        TomTodoStatus.group,
        TomTodoStatus.none,
        TomTodoStatus.completed,
        TomTodoStatus.cancelled,
      ]);
      expect(TomItem(id: 'f', status: TomTodoStatus.failed).isDone, isFalse);
    });
  });

  group('RM-4 the single-item rules', () {
    TomItem group(
      TomItemWorkflow wf, {
      List<String> members = const ['m1', 'm2'],
    }) => TomItem(
      id: 'g',
      status: TomTodoStatus.group,
      comprisedOf: members,
      workflow: wf,
    );

    test('a group_kind is on a group only', () {
      expect(
        () => TomItem(
          id: 's',
          workflow: TomItemWorkflow(
            groupKind: TomTodoGroupKind.candidates,
            product: 'p',
          ),
        ),
        refused('on a group only'),
      );
      group(
        TomItemWorkflow(groupKind: TomTodoGroupKind.candidates, product: 'p'),
      );
    });

    test('a finished group may hold no members: a release phase whose work '
        'needed no member todo ends completed without comprised_of', () {
      for (final status in [TomTodoStatus.completed, TomTodoStatus.cancelled]) {
        TomItem(
          id: 'relph',
          status: status,
          workflow: TomItemWorkflow(
            groupKind: TomTodoGroupKind.releasePhase,
            releasePhase: 'phase7',
          ),
        );
        TomItem(
          id: 'rel',
          status: status,
          workflow: TomItemWorkflow(
            groupKind: TomTodoGroupKind.release,
            release: 'p@1.0.1',
            product: 'p',
          ),
        );
      }
      // Still open and without members: no group at all.
      for (final status in [
        TomTodoStatus.notStarted,
        TomTodoStatus.inProgress,
        TomTodoStatus.blocked,
      ]) {
        expect(
          () => TomItem(
            id: 'relph',
            status: status,
            workflow: TomItemWorkflow(
              groupKind: TomTodoGroupKind.releasePhase,
              releasePhase: 'phase7',
            ),
          ),
          refused('on a group only'),
          reason: status.wire,
        );
      }
      // A finished group still needs its keys.
      expect(
        () => TomItem(
          id: 'relph',
          status: TomTodoStatus.completed,
          workflow: TomItemWorkflow(groupKind: TomTodoGroupKind.releasePhase),
        ),
        refused('needs release_phase'),
      );
    });

    test('a release todo needs release and product', () {
      expect(
        () => group(
          TomItemWorkflow(groupKind: TomTodoGroupKind.release, product: 'p'),
        ),
        refused('needs release'),
      );
      expect(
        () => group(
          TomItemWorkflow(
            groupKind: TomTodoGroupKind.release,
            release: 'p@1.0.0',
          ),
        ),
        refused('needs product'),
      );
      group(
        TomItemWorkflow(
          groupKind: TomTodoGroupKind.release,
          release: 'p@1.0.0',
          product: 'p',
        ),
      );
    });

    test('a release phase todo needs release_phase', () {
      expect(
        () => group(TomItemWorkflow(groupKind: TomTodoGroupKind.releasePhase)),
        refused('needs release_phase'),
      );
      group(
        TomItemWorkflow(
          groupKind: TomTodoGroupKind.releasePhase,
          releasePhase: 'gate2',
        ),
      );
    });

    test('a candidates group needs product', () {
      expect(
        () => group(TomItemWorkflow(groupKind: TomTodoGroupKind.candidates)),
        refused('needs product'),
      );
      group(
        TomItemWorkflow(groupKind: TomTodoGroupKind.candidates, product: 'p'),
      );
    });

    test('a change-set group needs release and product', () {
      expect(
        () => group(TomItemWorkflow(groupKind: TomTodoGroupKind.changeSet)),
        refused('needs release and product'),
      );
      expect(
        () => group(
          TomItemWorkflow(groupKind: TomTodoGroupKind.changeSet, product: 'p'),
        ),
        refused('needs release'),
      );
      group(
        TomItemWorkflow(
          groupKind: TomTodoGroupKind.changeSet,
          release: 'p@1.1.0',
          product: 'p',
        ),
      );
      expect(
        TomTodoGroupKind.fromWire('change_set'),
        TomTodoGroupKind.changeSet,
      );
    });

    test('phases lists every member exactly once', () {
      expect(
        () => group(
          TomItemWorkflow(
            phases: const [
              ['m1'],
              ['m1', 'm2'],
            ],
          ),
        ),
        refused('twice m1'),
      );
      expect(
        () => group(
          TomItemWorkflow(
            phases: const [
              ['m1'],
              ['m2', 'm3'],
            ],
          ),
        ),
        refused('not a member m3'),
      );
      expect(
        () => group(
          TomItemWorkflow(
            phases: const [
              ['m1'],
            ],
          ),
        ),
        refused('missing m2'),
      );
      expect(
        () => TomItem.fromMap({
          'id': 'g',
          'status': 'group',
          'comprised_of': ['m1'],
          'phases': [[]],
        }),
        refused('non-empty'),
      );
      group(
        TomItemWorkflow(
          phases: const [
            ['m2'],
            ['m1'],
          ],
        ),
      );
    });

    test('phases is on a group only', () {
      expect(
        () => TomItem(
          id: 's',
          workflow: TomItemWorkflow(
            phases: const [
              ['m1'],
            ],
          ),
        ),
        refused('on a group only'),
      );
      group(
        TomItemWorkflow(
          phases: const [
            ['m1', 'm2'],
          ],
        ),
      );
    });

    test('a pointer has exactly id and ref, its id the record\'s', () {
      expect(
        () => TomItem.fromMap({...pointer('x1', 'q'), 'status': 'completed'}),
        refused('status belong in the record q/x1'),
      );
      expect(
        () => TomItem(id: 'x1', ref: 'q/x2'),
        refused('must read <quest>/x1'),
      );
      expect(
        () => TomItem(id: 'x1', ref: 'x1'),
        refused('must read <quest>/x1'),
      );
      expect(
        () => TomItem(id: 'x1', ref: 'q/x1', headline: 'Mine'),
        refused('exactly "id" and "ref"'),
      );
      expect(TomItem(id: 'x1', ref: 'q/x1').toMap(), pointer('x1', 'q'));
    });

    test('a processes entry is unique by process and owner', () {
      expect(
        () => TomItem(
          id: 'p',
          workflow: TomItemWorkflow(
            processes: [
              TomTodoProcess(
                process: 'negotiation',
                owner: 'tom_uam',
                status: 'sent',
              ),
              TomTodoProcess(
                process: 'negotiation',
                owner: 'tom_uam',
                status: 'agreed',
              ),
            ],
          ),
        ),
        refused('twice'),
      );
      TomItem(
        id: 'p',
        workflow: TomItemWorkflow(
          processes: [
            TomTodoProcess(
              process: 'negotiation',
              owner: 'tom_uam',
              status: 'sent',
            ),
            TomTodoProcess(
              process: 'negotiation',
              owner: 'tom_core',
              status: 'sent',
            ),
            TomTodoProcess(process: 'negotiation', status: 'sent'),
          ],
        ),
      );
      expect(() => TomTodoProcess(process: 'bad id'), refused('process id'));
      expect(
        () => TomTodoProcessMove(at: '2026-12-07'),
        refused('exactly one'),
      );
      expect(
        () => TomTodoProcessMove(status: 's', position: 'p', at: '2026-12-07'),
        refused('exactly one'),
      );
      expect(
        () => TomTodoProcessMove(status: 's', at: 'yesterday'),
        refused('timestamp'),
      );
    });

    test('change_item, release and product match their patterns', () {
      expect(
        () => TomItemWorkflow(changeItem: 'tom_uam@1.1.0#3'),
        refused('change_item'),
      );
      expect(
        () => TomItemWorkflow(changeItem: 'tom_uam#CHI-ITEM-3'),
        refused('change_item'),
      );
      TomItemWorkflow(changeItem: 'tom_uam@1.1.0#CHI-ITEM-3');
      expect(
        () => TomItemWorkflow(release: 'tom_uam@latest'),
        refused('"release"'),
      );
      expect(() => TomItemWorkflow(release: 'tom_uam'), refused('"release"'));
      TomItemWorkflow(release: 'tom_uam@v1.1.0-rc.1');
      expect(() => TomItemWorkflow(product: 'Tom UAM'), refused('product id'));
      expect(
        () => TomItemWorkflow(workType: 'two words'),
        refused('work_type'),
      );
      TomItemWorkflow(workType: 'none');
      expect(
        () => TomItem.fromMap({'id': 'a', 'group_kind': 'feature'}),
        refused('group_kind'),
      );
      expect(
        () => TomItem.fromMap({
          'id': 'a',
          'revisioning_mode': 'featurebranch-free',
        }),
        refused('revisioning_mode'),
      );
      expect(
        () => TomItem.fromMap({'id': 'a', 'review': 'yes'}),
        refused('review'),
      );
    });

    test('events: one action written as a scalar reads and writes as a '
        'scalar; a list stays a list [04a_agkit11]', () {
      final scalar = TomTodoEvent.fromMap({
        'when': 'status',
        'action': 'dependency_update',
      });
      expect(scalar.action, [TomTodoEventAction.dependencyUpdate]);
      expect(scalar.toMap(), {'when': 'status', 'action': 'dependency_update'});
      expect(scalar.copy().toMap(), scalar.toMap());
      final list = TomTodoEvent.fromMap({
        'when': 'status',
        'action': ['notify'],
      });
      expect(list.toMap()['action'], ['notify']);
      // Two actions are a list, however the first was written.
      scalar.action = [...scalar.action, TomTodoEventAction.notify];
      expect(scalar.toMap()['action'], ['dependency_update', 'notify']);
    });

    test(
      'events: an action or instructions; flow only on flow; no from/to on member_added',
      () {
        expect(
          () => TomTodoEvent(when: TomTodoEventWhen.status),
          refused('action or instructions'),
        );
        expect(
          () => TomTodoEvent(
            when: TomTodoEventWhen.status,
            flow: 'negotiation',
            action: const [TomTodoEventAction.notify],
          ),
          refused('only when it is "flow"'),
        );
        expect(
          () => TomTodoEvent(
            when: TomTodoEventWhen.memberAdded,
            to: 'x',
            action: const [TomTodoEventAction.notify],
          ),
          refused('no "from" or "to"'),
        );
        expect(
          () => TomTodoEvent(
            when: TomTodoEventWhen.status,
            to: 'done',
            action: const [TomTodoEventAction.notify],
          ),
          refused('Unknown todo status'),
        );
        expect(
          () => TomTodoEvent.fromMap({'when': 'status', 'action': 'queue'}),
          refused('on_event action'),
        );
        TomTodoEvent(
          when: TomTodoEventWhen.status,
          to: 'failed',
          instructions: 'Replan it.',
        );
        expect(
          TomTodoEvent.fromMap({'when': 'status', 'action': 'unblock'}).action,
          [TomTodoEventAction.unblock],
        );
      },
    );

    test('spec: form, neededBy, changeItems, generated', () {
      expect(() => TomTodoSpec({'form': 'wish'}), refused('spec.form'));
      expect(
        () => TomTodoSpec({
          'neededBy': {'other': 1},
        }),
        refused('spec.neededBy'),
      );
      expect(
        () => TomTodoSpec({
          'changeItems': ['x'],
        }),
        refused('spec.changeItems'),
      );
      expect(
        () => TomTodoSpec({
          'generated': [
            {'todo': 'a', 'extra': 1},
          ],
        }),
        refused('spec.generated'),
      );
      TomTodoSpec({
        'form': 'fork',
        'neededBy': {'byContract': true},
      });
    });

    test('an issue id only on an issue item', () {
      expect(
        () => TomItem(id: 'UAM-alghAb'),
        refused('accepted only on an item of type "issue"'),
      );
      TomItem(id: 'UAM-alghAb', itemTypes: const ['todo', 'issue']);
      expect(tomIsIssueId('UAM-alghAbc'), isTrue);
      expect(tomIsIssueId('uam-alghAb'), isFalse);
      expect(
        tomIsIssueId('UAM-bmmhAb'),
        isFalse,
        reason: 'm is no month letter',
      );
      expect(tomIsTodoId('UAM-alghAb'), isFalse);
    });

    test('a dependency change id only on a dependency-change item', () {
      expect(
        () => TomItem(id: 'DEP-3'),
        refused('accepted only on an item of type "dependency-change"'),
      );
      final entry = TomItem(
        id: 'DEP-3',
        itemTypes: const ['dependency-change'],
      );
      expect(entry.types(), {TomItemType.dependencyChange});
      expect(
        TomItemType.tryWire('dependency-change'),
        TomItemType.dependencyChange,
      );
      expect(tomIsDependencyChangeId('DEP-12'), isTrue);
      expect(tomIsDependencyChangeId('DEP-0'), isFalse);
      expect(tomIsDependencyChangeId('dep-3'), isFalse);
      expect(tomIsTodoId('DEP-3'), isFalse);
    });

    test('a change item names any PRM list item id', () {
      TomItemWorkflow(changeItem: 'tom_uam@1.1.0#CHI-ITEM-12');
      expect(
        () => TomItemWorkflow(changeItem: 'tom_uam@1.1.0#chi-item-1'),
        refused('change_item'),
      );
    });
  });

  group('RM-5 the issue item\'s check', () {
    test('each rule fails and passes', () {
      expect(() => TomItemIssue(severity: 'urgent'), refused('severity'));
      expect(() => TomItemIssue(reporter: {}), refused('login or a name'));
      expect(
        () => TomItemIssue(reporter: {'email': 'x'}),
        refused('issue.reporter'),
      );
      expect(
        () => TomItemIssue(report: {'number': 0}),
        refused('report.number'),
      );
      expect(
        () => TomItemIssue(report: {'number': '7'}),
        refused('report.number'),
      );
      expect(
        () => TomItemIssue(report: {'number': 7, 'repo': 'tom_uam'}),
        refused('report.repo'),
      );
      expect(
        () => TomItemIssue(migratedFrom: {'repo': 'a/b/c'}),
        refused('migrated_from.repo'),
      );
      expect(() => TomItemIssue(candidate: 'cand3'), refused('candidate'));
      expect(
        () => TomItemIssue(changeItems: const ['CI-3']),
        refused('change_items'),
      );
      expect(
        () => TomItemIssue(
          tests: [
            {'module': 'x'},
          ],
        ),
        refused('project id'),
      );
      expect(
        () => TomItemIssue(
          tests: [
            {'project': 'p', 'scanned': 'today'},
          ],
        ),
        refused('tests.scanned'),
      );
      expect(
        () => TomItemIssue(mirror: {'at': '07.12.2026'}),
        refused('mirror.at'),
      );
      // An unknown key of the extension itself is kept (webwork D1 §3.5);
      // one inside a nested mapping is still refused.
      expect(TomItemIssue.fromMap({'priority': 'x'}).unknownFields, {
        'priority': 'x',
      });
      expect(
        () => TomItemIssue.fromMap({
          'reporter': {'login': 'a', 'team': 'x'},
        }),
        refused('Unknown issue.reporter field'),
      );
      TomItemIssue(
        severity: 'critical',
        reporter: {'name': 'Al'},
        report: {'repo': 'al-the-bear/tom_uam', 'number': 1},
        candidate: 'tom_uam/c1',
        changeItems: const ['tom_uam@1.0.0#CHI-ITEM-1'],
        tests: [
          {'project': 'tom_uam', 'scanned': '2026-12-07'},
        ],
        mirror: {'status': 'closed', 'at': '2026-12-07T08:00:00.5Z'},
        migratedFrom: {'repo': 'al-the-bear/tom_uam', 'number': 3},
      );
    });
  });

  group('RM-6 the issues file family', () {
    test('a quest\'s and a product\'s issues files, with siblings', () {
      final q = TomTodoFileName.parse('issues.tom_uam.todo.yaml')!;
      expect(
        [q.family, q.sibling, q.quest, q.product],
        [TomTodoFileFamily.issues, TomTodoFileSibling.live, 'tom_uam', null],
      );
      final p = TomTodoFileName.parse(
        'issues-archived.uam_server.tom_uam.todo.yaml',
      )!;
      expect(
        [p.family, p.sibling, p.quest, p.product],
        [
          TomTodoFileFamily.issues,
          TomTodoFileSibling.archived,
          'tom_uam',
          'uam_server',
        ],
      );
      expect(
        TomTodoFileName.parse('issues.a.b.c.todo.yaml')!.family,
        TomTodoFileFamily.other,
      );
    });
  });

  group('RM-7 the resolver', () {
    TomTodoMemorySource source() => TomTodoMemorySource({
      'tom_uam': {
        'todos.tom_uam.todo.yaml': file([
          todo('top', members: ['sub', 'tom_core/b1', 'pgrp']),
          todo('sub', members: ['a1', 'a2']),
          todo('a1'),
          todo('a2', status: 'completed'),
          pointer('pgrp', 'tom_core'),
          pointer('stale', 'tom_core'),
          pointer('gone', 'tom_core'),
          pointer('archived1', 'tom_core'),
          pointer('nowhere', 'tom_core'),
          pointer('twice', 'tom_core'),
          todo('cyc1', members: ['cyc2']),
          todo('cyc2', members: ['tom_core/cycp']),
        ]),
        'issues.tom_uam.todo.yaml': file([
          {
            'id': 'UAM-alghAb',
            'title': 'An issue',
            'status': 'not-started',
            'item_types': ['issue'],
          },
        ]),
        'session-todo.mbp.tom_uam.todo.yaml': file([todo('wt-1')]),
      },
      'tom_core': {
        'todos.tom_core.todo.yaml': file([
          todo('b1'),
          todo('pgrp', members: ['c1', 'tom_uam/a1']),
          todo('c1'),
          todo('new-id'),
          pointer('twice', 'tom_vscode'),
          todo('cycp', members: ['tom_uam/cyc1']),
        ]),
        'todos-archived.tom_core.todo.yaml': file([
          todo('archived1', status: 'completed'),
        ]),
        'todos-deleted.tom_core.todo.yaml': file([
          {
            'id': 'stale',
            'title': 'stale: renamed to new-id',
            'status': 'cancelled',
            'description': 'Renamed 2026-12-01 to new-id.',
          },
          todo('gone', status: 'cancelled'),
        ]),
      },
    });

    test('a pointer resolves to its record; a plain todo to itself', () {
      final r = TomTodoResolver(source());
      final res = r.resolve('tom_uam', 'pgrp');
      expect(res.entry!.ref, 'tom_uam/pgrp');
      expect(res.record!.ref, 'tom_core/pgrp');
      expect(res.chain, ['tom_uam/pgrp', 'tom_core/pgrp']);
      expect(res.findings, isEmpty);
      expect(r.resolve('tom_uam', 'a1').record!.ref, 'tom_uam/a1');
      expect(
        r.resolve('tom_uam', 'archived1').record!.sibling,
        TomTodoFileSibling.archived,
      );
      expect(
        r.resolve('tom_uam', 'UAM-alghAb').record!.fileName,
        'issues.tom_uam.todo.yaml',
      );
      expect(
        r.find('tom_uam', 'wt-1'),
        isNull,
        reason: 'session todos are no quest todos',
      );
    });

    test('a stub is followed to the new id (refStale)', () {
      final res = TomTodoResolver(source()).resolve('tom_uam', 'stale');
      expect(res.record!.ref, 'tom_core/new-id');
      expect(res.chain, ['tom_uam/stale', 'tom_core/stale', 'tom_core/new-id']);
      expect(res.findings.map((f) => f.code), [TomTodoFindingCode.refStale]);
    });

    test(
      'a deleted record (refDeleted), a missing one, a pointer to a pointer',
      () {
        final r = TomTodoResolver(source());
        final gone = r.resolve('tom_uam', 'gone');
        expect(gone.isDeleted, isTrue);
        expect(gone.findings.map((f) => f.code), [
          TomTodoFindingCode.refDeleted,
        ]);
        expect(
          r.resolve('tom_uam', 'nowhere').findings.single.code,
          TomTodoFindingCode.refMissing,
        );
        final twice = r.resolve('tom_uam', 'twice');
        expect(twice.record, isNull);
        expect(twice.findings.single.code, TomTodoFindingCode.refToRef);
        expect(twice.findings.single.chain, [
          'tom_uam/twice',
          'tom_core/twice',
          'tom_vscode/twice',
        ]);
      },
    );

    test('nested groups, a pointer to a group, members across quests', () {
      final tree = TomTodoResolver(source()).members('tom_uam', 'top');
      expect(tree.findings, isEmpty);
      expect(tree.root.members.map((m) => m.resolution.record!.ref), [
        'tom_uam/sub',
        'tom_core/b1',
        'tom_core/pgrp',
      ]);
      expect(
        tree.root.members.first.members.map((m) => m.resolution.record!.ref),
        ['tom_uam/a1', 'tom_uam/a2'],
      );
      expect(
        tree.root.members.last.members.map((m) => m.resolution.record!.ref),
        ['tom_core/c1', 'tom_uam/a1'],
      );
      expect(tree.root.all, hasLength(7));
    });

    test('a cycle through groups and a pointer is reported with its chain', () {
      final tree = TomTodoResolver(source()).members('tom_uam', 'cyc1');
      final cycle = tree.findings.singleWhere(
        (f) => f.code == TomTodoFindingCode.refCycle,
      );
      expect(cycle.chain, [
        'tom_uam/cyc1',
        'tom_uam/cyc2',
        'tom_core/cycp',
        'tom_uam/cyc1',
      ]);
      expect(
        cycle.message,
        contains('tom_uam/cyc1 → tom_uam/cyc2 → tom_core/cycp → tom_uam/cyc1'),
      );
    });

    test('the derived release membership', () {
      final r = TomTodoResolver(
        TomTodoMemorySource({
          'tom_uam': {
            'todos.tom_uam.todo.yaml': file([
              todo(
                'rel',
                members: ['ph1', 'direct'],
                extra: {
                  'group_kind': 'release',
                  'release': 'tom_uam@1.1.0',
                  'product': 'tom_uam',
                },
              ),
              todo(
                'ph1',
                members: ['tom_core/g1'],
                extra: {
                  'group_kind': 'release_phase',
                  'release_phase': 'gate2',
                },
              ),
              todo('direct', members: ['x']),
              todo('x'),
              todo('other', members: ['y']),
              todo('y'),
            ]),
          },
          'tom_core': {
            'todos.tom_core.todo.yaml': file([
              todo('g1', members: ['z']),
              todo('z'),
            ]),
          },
        }),
      );
      expect(r.releasesOf('tom_core', 'g1').map((t) => t.ref), ['tom_uam/rel']);
      expect(r.releasesOf('tom_uam', 'direct').map((t) => t.ref), [
        'tom_uam/rel',
      ]);
      expect(r.releasesOf('tom_uam', 'ph1').map((t) => t.ref), ['tom_uam/rel']);
      expect(r.releasesOf('tom_uam', 'other'), isEmpty);
      expect(r.check(), isEmpty);
    });
  });

  group('RM-8 the rules across todos', () {
    List<TomTodoFindingCode> codes(Map<String, Map<String, String>> files) =>
        TomTodoResolver(
          TomTodoMemorySource(files),
        ).check().map((f) => f.code).toList();

    Map<String, Object?> rel(
      String id,
      List<String> members, [
      String version = '1.0.0',
    ]) => todo(
      id,
      members: members,
      extra: {'group_kind': 'release', 'release': 'p@$version', 'product': 'p'},
    );
    Map<String, Object?> phase(String id, List<String> members) => todo(
      id,
      members: members,
      extra: {'group_kind': 'release_phase', 'release_phase': 'gate2'},
    );

    Map<String, Map<String, String>> quest(List<Map<String, Object?>> todos) =>
        {
          'q': {'todos.q.todo.yaml': file(todos)},
        };

    test('a release todo is a member of no group', () {
      expect(
        codes(
          quest([
            todo('outer', members: ['r']),
            rel('r', ['a']),
            todo('a'),
          ]),
        ),
        [TomTodoFindingCode.releaseInGroup],
      );
      expect(
        codes(
          quest([
            rel('r', ['a']),
            todo('a'),
          ]),
        ),
        isEmpty,
      );
    });

    test('exactly one release todo per release', () {
      expect(
        codes(
          quest([
            rel('r1', ['a']),
            rel('r2', ['b']),
            todo('a'),
            todo('b'),
          ]),
        ),
        [
          TomTodoFindingCode.releaseDuplicate,
          TomTodoFindingCode.releaseDuplicate,
        ],
      );
      expect(
        codes(
          quest([
            rel('r1', ['a']),
            rel('r2', ['b'], '1.1.0'),
            todo('a'),
            todo('b'),
          ]),
        ),
        isEmpty,
      );
    });

    test(
      'a release phase todo: in exactly one release todo, in no other group',
      () {
        expect(
          codes(
            quest([
              phase('ph', ['a']),
              todo('a'),
            ]),
          ),
          [TomTodoFindingCode.releasePhaseMembership],
        );
        expect(
          codes(
            quest([
              rel('r', ['ph']),
              todo('g', members: ['ph']),
              phase('ph', ['a']),
              todo('a'),
            ]),
          ),
          [TomTodoFindingCode.releasePhaseMembership],
        );
        expect(
          codes(
            quest([
              rel('r', ['ph']),
              phase('ph', ['a']),
              todo('a'),
            ]),
          ),
          isEmpty,
        );
      },
    );

    test('a group belongs to at most one release todo', () {
      expect(
        codes(
          quest([
            rel('r1', ['ph']),
            phase('ph', ['g']),
            rel('r2', ['g'], '2.0.0'),
            todo('g', members: ['a']),
            todo('a'),
          ]),
        ),
        [TomTodoFindingCode.groupInTwoReleases],
      );
      expect(
        codes(
          quest([
            rel('r1', ['ph']),
            phase('ph', ['g']),
            todo('g', members: ['a']),
            todo('a'),
          ]),
        ),
        isEmpty,
      );
    });

    test('a dependency points only to members of earlier phases', () {
      Map<String, Object?> g() => todo(
        'g',
        members: ['a', 'b'],
        extra: {
          'phases': [
            ['a'],
            ['b'],
          ],
        },
      );
      expect(
        codes(
          quest([
            g(),
            todo(
              'a',
              extra: {
                'dependencies': ['b'],
              },
            ),
            todo('b'),
          ]),
        ),
        [TomTodoFindingCode.phaseDependency],
      );
      expect(
        codes(
          quest([
            todo(
              'g',
              members: ['a', 'b'],
              extra: {
                'phases': [
                  ['a', 'b'],
                ],
              },
            ),
            todo(
              'a',
              extra: {
                'dependencies': ['b'],
              },
            ),
            todo('b'),
          ]),
        ),
        [TomTodoFindingCode.phaseDependency],
        reason: 'the same phase is no earlier phase',
      );
      expect(
        codes(
          quest([
            g(),
            todo('a'),
            todo(
              'b',
              extra: {
                'dependencies': ['a', 'elsewhere'],
              },
            ),
          ]),
        ),
        isEmpty,
      );
    });

    test('pointers and refused entries are reported', () {
      expect(
        codes({
          'q': {
            'todos.q.todo.yaml': file([
              pointer('p1', 'r'),
              {'id': 'bad', 'title': 'x', 'status': 'done'},
            ]),
          },
          'r': {
            'todos.r.todo.yaml': file([todo('p1')]),
          },
        }),
        [TomTodoFindingCode.invalidEntry],
      );
      expect(
        codes({
          'q': {
            'todos.q.todo.yaml': file([pointer('p1', 'r')]),
          },
          'r': {
            'todos-deleted.r.todo.yaml': file([
              todo('p1', status: 'cancelled'),
            ]),
          },
        }),
        [TomTodoFindingCode.refDeleted],
      );
      expect(
        codes({
          'q': {'todos.q.todo.yaml': 'todos: [unclosed'},
        }),
        [TomTodoFindingCode.invalidEntry],
      );
    });
  });
}
