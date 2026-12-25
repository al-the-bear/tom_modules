// The details editor's Agent section (webwork D8 §4, 05a_woneb9; D1 §3.5.7):
// the role and the guidelines in their three modes, shown as stored, set
// from the editor, a row that cannot mix modes, the host's offers, the
// grades, the badges and the reader of a workspace's offers.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/src/todo/todo_agent.dart'
    show TomGuidelineMode, TomTodoAgentDraft, tomTodoUiScope;
import 'package:tom_todo_ui/tom_todo_ui.dart';

Finder _key(String key) => find.byKey(Key(key));

/// Opens the details editor of [todo] from a button, and answers what Save
/// returned (null after Cancel) once [inDialog] has run.
Future<TomItem?> _edit(
  WidgetTester tester,
  TomItem todo,
  Future<void> Function() inDialog, {
  TomTodoAgentOffers? offers,
  bool save = true,
}) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  TomItem? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showTomTodoDetails(
            context,
            todo: todo,
            candidates: const [],
            agentOffers: offers == null ? null : Future.value(offers),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await inDialog();
  if (save) {
    await tester.tap(_key('tom-todo-details-save'));
    await tester.pumpAndSettle();
  }
  return result;
}

Future<void> _expand(WidgetTester tester) async {
  await tester.ensureVisible(_key('tom-todo-details-agent'));
  await tester.tap(find.text('Agent'));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

Future<void> _mode(WidgetTester tester, String aspect, String label) async {
  final mode = _key('tom-todo-details-mode-$aspect');
  await tester.ensureVisible(mode);
  await tester.tap(find.descendant(of: mode, matching: find.text(label)));
  await tester.pumpAndSettle();
}

TomItem _stored() => TomItem.fromMap({
  'id': 's1',
  'title': 'Port the parser',
  'role': 'software_engineer',
  'guidelines': {
    'answer': 'brief',
    'dart': ['packages', 'flutter'],
    'js_ts': ['+react'],
    'night': 'remove',
  },
});

void main() {
  group('shown as stored', () {
    testWidgets('a stored role and every mode open expanded and save back '
        'unchanged', (tester) async {
      final todo = _stored();
      final result = await _edit(tester, todo, () async {
        expect(find.text('software_engineer'), findsOneWidget);
        for (final aspect in ['answer', 'dart', 'js_ts', 'night']) {
          expect(_key('tom-todo-details-aspect-$aspect'), findsOneWidget);
        }
        // Add mode writes the choice with its +, remove shows no choices.
        expect(find.text('+react'), findsOneWidget);
        expect(_key('tom-todo-details-add-choice-night'), findsNothing);
        final segmented = tester.widget<SegmentedButton<TomGuidelineMode>>(
          find.descendant(
            of: _key('tom-todo-details-mode-js_ts'),
            matching: find.byType(SegmentedButton<TomGuidelineMode>),
          ),
        );
        expect(segmented.selected, {TomGuidelineMode.add});
      });
      expect(result!.workflow!.role, 'software_engineer');
      expect(result.workflow!.guidelines, todo.workflow!.guidelines);
    });

    testWidgets('an empty todo starts collapsed and saves nothing', (
      tester,
    ) async {
      final result = await _edit(
        tester,
        TomItem(id: 'e1', headline: 'Empty'),
        () async {
          expect(_key('tom-todo-details-role'), findsNothing);
        },
      );
      expect(result!.workflow?.role, isNull);
      expect(result.workflow?.guidelines ?? const {}, isEmpty);
      expect(result.toMap().containsKey('guidelines'), isFalse);
    });
  });

  group('set from the editor', () {
    testWidgets('replace: the role and several choices', (tester) async {
      final result = await _edit(
        tester,
        TomItem(id: 'r1', headline: 'R'),
        () async {
          await _expand(tester);
          await tester.enterText(
            _key('tom-todo-details-role'),
            'code_reviewer',
          );
          await _submit(tester, 'tom-todo-details-add-aspect', 'dart');
          await _submit(tester, 'tom-todo-details-add-choice-dart', 'packages');
          await _submit(tester, 'tom-todo-details-add-choice-dart', 'flutter');
        },
      );
      expect(result!.workflow!.role, 'code_reviewer');
      expect(result.workflow!.guidelines, {
        'dart': ['packages', 'flutter'],
      });
      expect(result.toMap()['guidelines'], {
        'dart': ['packages', 'flutter'],
      });
    });

    testWidgets('add: every choice written with its +', (tester) async {
      final result = await _edit(
        tester,
        TomItem(id: 'a1', headline: 'A'),
        () async {
          await _expand(tester);
          await _submit(tester, 'tom-todo-details-add-aspect', 'js_ts');
          await _mode(tester, 'js_ts', 'Add');
          // Typed with or without its +, a choice is added once.
          await _submit(tester, 'tom-todo-details-add-choice-js_ts', '+react');
          await _submit(tester, 'tom-todo-details-add-choice-js_ts', 'node');
          expect(find.text('+react'), findsOneWidget);
          expect(find.text('+node'), findsOneWidget);
        },
      );
      expect(result!.workflow!.guidelines, {
        'js_ts': ['+react', '+node'],
      });
    });

    testWidgets('remove: the aspect writes remove and shows no choices', (
      tester,
    ) async {
      final result = await _edit(
        tester,
        TomItem(id: 'm1', headline: 'M'),
        () async {
          await _expand(tester);
          await _submit(tester, 'tom-todo-details-add-aspect', 'night');
          await _submit(tester, 'tom-todo-details-add-choice-night', 'on');
          await _mode(tester, 'night', 'Remove');
          expect(_key('tom-todo-details-add-choice-night'), findsNothing);
        },
      );
      expect(result!.workflow!.guidelines, {
        'night': ['remove'],
      });
      expect(result.toMap()['guidelines'], {'night': 'remove'});
    });

    testWidgets('removing an aspect leaves it inheriting; an emptied role is '
        'none', (tester) async {
      final result = await _edit(tester, _stored(), () async {
        await tester.enterText(_key('tom-todo-details-role'), '');
        await tester.ensureVisible(
          _key('tom-todo-details-remove-aspect-answer'),
        );
        await tester.tap(_key('tom-todo-details-remove-aspect-answer'));
        await tester.pumpAndSettle();
      });
      expect(result!.workflow!.role, isNull);
      expect(result.workflow!.guidelines.keys, ['dart', 'js_ts', 'night']);
    });
  });

  group('a row cannot mix modes', () {
    testWidgets('switching a row to Add turns every choice into an added one', (
      tester,
    ) async {
      final result = await _edit(tester, _stored(), () async {
        await _mode(tester, 'dart', 'Add');
        expect(find.text('+packages'), findsOneWidget);
        expect(find.text('+flutter'), findsOneWidget);
      });
      expect(result!.workflow!.guidelines['dart'], ['+packages', '+flutter']);
      // What was saved is a todo the model accepts.
      expect(() => TomItem.fromMap(result.toMap()), returnsNormally);
    });

    test('the draft refuses a choice that would mix the modes or name '
        'nothing', () {
      final draft = TomTodoAgentDraft.of(TomItem(id: 'x', headline: 'X'));
      expect(draft.addAspect('dart'), isTrue);
      expect(draft.addAspect('dart'), isFalse, reason: 'one row per aspect');
      expect(draft.addAspect('a/b'), isFalse);
      final row = draft.rows.single;
      expect(draft.addChoice(row, 'remove'), isFalse);
      expect(draft.addChoice(row, '++x'), isFalse);
      expect(draft.addChoice(row, ''), isFalse);
      expect(draft.addChoice(row, '+packages'), isTrue);
      expect(row.choices, ['packages'], reason: 'the mode, not the +, decides');
      final item = TomItem(id: 'x', headline: 'X');
      draft.applyTo(item);
      expect(item.workflow!.guidelines, {
        'dart': ['packages'],
      });
    });

    testWidgets('an invalid role blocks Save', (tester) async {
      await _edit(tester, TomItem(id: 'v1', headline: 'V'), () async {
        await _expand(tester);
        await tester.enterText(_key('tom-todo-details-role'), 'bad role');
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Letters, digits, _ and -, starting with a letter or a digit',
          ),
          findsOneWidget,
        );
        final save = tester.widget<FilledButton>(
          find.descendant(
            of: _key('tom-todo-details-save'),
            matching: find.byType(FilledButton),
          ),
        );
        expect(save.onPressed, isNull);
        await tester.tap(_key('tom-todo-details-cancel'));
        await tester.pumpAndSettle();
      }, save: false);
    });
  });

  testWidgets('the host\'s offers: a role, an aspect and a choice chosen '
      'from lists', (tester) async {
    final result = await _edit(
      tester,
      TomItem(id: 'o1', headline: 'O'),
      offers: const TomTodoAgentOffers(
        roles: ['code_reviewer', 'default'],
        aspects: {
          'dart': ['flutter', 'packages'],
        },
      ),
      () async {
        await _expand(tester);
        await tester.tap(_key('tom-todo-details-role-offers'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('code_reviewer').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_key('tom-todo-details-aspect-offers'));
        await tester.tap(_key('tom-todo-details-aspect-offers'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('dart').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_key('tom-todo-details-choice-offers-dart'));
        await tester.tap(_key('tom-todo-details-choice-offers-dart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('flutter').last);
        await tester.pumpAndSettle();
      },
    );
    expect(result!.workflow!.role, 'code_reviewer');
    expect(result.workflow!.guidelines, {
      'dart': ['flutter'],
    });
  });

  group('grades', () {
    testWidgets('read: shown, nothing set', (tester) async {
      await withAuthGrades(
        {'tom_todo_ui.agent.agentSection': TomAuthState.read},
        () async {
          final result = await _edit(tester, _stored(), () async {
            expect(find.text('software_engineer'), findsOneWidget);
            expect(_key('tom-todo-details-add-aspect'), findsNothing);
            expect(_key('tom-todo-details-remove-aspect-answer'), findsNothing);
            final role = tester.widget<TextField>(
              find.descendant(
                of: _key('tom-todo-details-role'),
                matching: find.byType(TextField),
              ),
            );
            expect(role.readOnly, isTrue);
          });
          expect(result!.workflow!.guidelines, _stored().workflow!.guidelines);
        },
      );
    });

    testWidgets('none: the section is not built', (tester) async {
      await withAuthGrades(
        {'tom_todo_ui.agent.agentSection': TomAuthState.none},
        () async {
          await _edit(tester, _stored(), () async {
            expect(find.text('Agent'), findsNothing);
            expect(find.text('software_engineer'), findsNothing);
          });
        },
      );
    });

    testWidgets('a read-only editor shows the section without input', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTomTodoDetails(
                context,
                todo: _stored(),
                candidates: const [],
                readOnly: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('software_engineer'), findsOneWidget);
      expect(_key('tom-todo-details-add-aspect'), findsNothing);
    });
  });

  testWidgets('the badges name the role and count the aspects', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TomTodoBadges(item: _stored())),
      ),
    );
    expect(find.text('software_engineer'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    final tooltip = tester.widget<Tooltip>(_key('tom-todo-guidelines-s1'));
    expect(
      tooltip.message,
      '4 guideline aspects\n'
      'answer: brief\n'
      'dart: packages, flutter\n'
      'js_ts: +react\n'
      'night: remove',
    );
    final role = tester.widget<Tooltip>(_key('tom-todo-role-s1'));
    expect(role.message, 'Runs as the role software_engineer');
    expect(TomTodoAgentBadges.hasAny(TomItem(id: 'n', headline: 'N')), isFalse);
  });

  test('tomCopyTodoDetails carries the role and the guidelines', () {
    final to = TomItem(id: 's1', headline: 'old');
    tomCopyTodoDetails(_stored(), to);
    expect(to.workflow!.role, 'software_engineer');
    expect(to.workflow!.guidelines, _stored().workflow!.guidelines);
  });

  test(
    'a workspace\'s offers are read from its _ai and _agent_guidelines',
    () async {
      final ai = TomMemoryFileSystem(
        root: Uri.directory('/ws/_ai/'),
        seed: {
          '/ws/_ai/roles/default/role.md': '# Default',
          '/ws/_ai/roles/code_reviewer/role.md': '# Reviewer',
          '/ws/_ai/roles/_shared/coordination.md': '',
          '/ws/_ai/aspect_guidelines/dart/aspect.yaml':
              'name: Dart\ndefault: packages\n',
          '/ws/_ai/aspect_guidelines/night_mode/aspect.yaml':
              'name: Night\nchoices:\n  - name: on\n    when: x\n',
          '/ws/_ai/aspect_guidelines/answer/brief.md': 'Be brief.',
        },
      );
      final guidelines = TomMemoryFileSystem(
        root: Uri.directory('/ws/_agent_guidelines/'),
        seed: {'/ws/_agent_guidelines/aspects/dart/flutter.md': ''},
      );
      final offers = await tomReadTodoAgentOffers(
        ai: ai,
        guidelines: guidelines,
      );
      expect(offers.roles, ['code_reviewer', 'default']);
      expect(offers.aspects, {
        'answer': ['brief'],
        'dart': ['flutter', 'packages'],
        'night_mode': ['on'],
      });
      final empty = await tomReadTodoAgentOffers(
        ai: TomMemoryFileSystem(root: Uri.directory('/none/')),
      );
      expect(empty.roles, isEmpty);
      expect(empty.aspects, isEmpty);
    },
  );

  test('the section is constructed under the package\'s own scope', () {
    expect(TomScope.buildScopePath(tomTodoUiScope), 'tom_todo_ui');
  });

  group('from the hosts', () {
    const offers = TomTodoAgentOffers(roles: ['code_reviewer']);

    Future<void> setRole(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Todo options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tom-todo-details')));
      await tester.pumpAndSettle();
      await _expand(tester);
      await tester.tap(_key('tom-todo-details-role-offers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('code_reviewer').last);
      await tester.pumpAndSettle();
      await _submit(tester, 'tom-todo-details-add-aspect', 'night');
      await _mode(tester, 'night', 'Remove');
      await tester.tap(_key('tom-todo-details-save'));
      await tester.pumpAndSettle();
    }

    testWidgets('the checklist row', (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final items = [TomItem(id: 'a', headline: 'Milk')];
      final edits = <TomChecklistEdit>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: runInScopePath(
              'tom_todo_ui',
              () => TomTodoChecklist(
                items: items,
                onEdit: (edit) {
                  edits.add(edit);
                  edit.applyTo(items);
                },
                agentOffers: () async => offers,
              ),
            ),
          ),
        ),
      );
      await setRole(tester);
      expect(edits, hasLength(1), reason: 'one edit, however many fields');
      expect(items.single.workflow!.role, 'code_reviewer');
      expect(items.single.workflow!.guidelines, {
        'night': ['remove'],
      });
    });

    testWidgets('the copy row (the annotation panel\'s todo slot)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final todo = TomItem(id: 'a', headline: 'Milk');
      TomItem? reported;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TomTodoCopyRow(
              item: todo,
              onChanged: (t) => reported = t,
              agentOffers: () async => offers,
            ),
          ),
        ),
      );
      await setRole(tester);
      expect(reported!.workflow!.role, 'code_reviewer');
      expect(reported!.workflow!.guidelines, {
        'night': ['remove'],
      });
      expect(todo.workflow?.role, isNull, reason: 'the row reports a copy');
    });
  });
}
