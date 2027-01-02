/// woneprpc74 — what a D11 §5 migration leaves behind when it dies halfway,
/// and what the operator is told about it.
///
/// `woneprpb21` tested the copy that succeeds and the copy that finds the
/// target non-empty. It never tested the copy that **dies partway**, which is
/// the one that actually happens: one of the two backends is GitHub Issues and
/// a migration is dozens of sequential API calls. Measured during woneprpc73, a
/// 50-section create-flush against a real repository died on GitHub's
/// content-creation block after writing some of its issues — so "the transport
/// gives up halfway with a durable partial write" is not a hypothetical shape.
///
/// The design says this is safe, and the argument is entirely about ORDER:
///
/// * the swap to the target happens only **after** `tomMigrateAnnotations`
///   returns, so a throw leaves the folder on its old backend with a disposed
///   target;
/// * the D11 §5 pin is written after the swap, so it is not written either;
/// * `tomMigrateAnnotations` skips an item whose id the target already holds, so
///   the re-run reports the partial copy as already-present rather than
///   duplicating it.
///
/// Every clause of that was a claim. If the swap were ever moved above the
/// copy, or a partial bucket written without its ids, the folder would end up
/// on a store holding half its annotations and nothing would notice. These
/// cases are what notices.
///
/// The second half is the prose. The panel rendered `'$_failure'`, so an
/// operator who lost their network mid-migration read a Dart exception's
/// `toString()` — true in every word and silent on the only question they
/// have, which is whether their annotations are still there.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/durable_annotation_store.dart';
import 'support/names.dart';

const _doc = 'github:al-the-bear/docs/handbook.webwork.kdbx';
const _folder = 'github:al-the-bear/docs';
const _idIntro = '11111111-1111-4111-8111-111111111111';
const _idTasks = '22222222-2222-4222-8222-222222222222';
const _idNotes = '33333333-3333-4333-8333-333333333333';

final _scope = testScopeFor(_doc);

TomComment _comment(String id, String body) => TomComment(
      id: id,
      author: 'alexis',
      created: DateTime.utc(2026, 1, 2, 3, 4),
      body: body,
    );

/// Tap [key] and let the action it starts actually finish.
///
/// A migration is a chain of futures that schedules no frames while in flight,
/// so `pumpAndSettle` alone returns with the copy half-done. `runAsync` puts
/// the tap on the real event loop.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(Key(key)));
    await Future<void>.delayed(Duration.zero);
  });
  await tester.pumpAndSettle();
}

Widget _host(TomAnnotationController controller) => MaterialApp(
      home: Scaffold(
        body: runInScopePath(
          'tom_annotations_ui',
          () => TomBackendMigrationPanel(
          controller: controller,
          scope: _scope,
          heldAnchors: () => const {_idIntro, _idTasks, _idNotes},
        ),
        ),
      ),
    );

void main() {
  late List<FakeDurableAnnotationStore> built;
  late List<TomCollaborationSettings> written;
  late Map<String, Map<String, TomAnchorAnnotations>> durable;

  /// How the next store built for a given backend should fail.
  late void Function(FakeDurableAnnotationStore store) arm;

  TomAnnotationController controllerFor() => TomAnnotationController(
        scopeFor: testScopeFor,
        settings: TomCollaborationSettings(),
        createStore: (scope, backend, form) {
          final store = FakeDurableAnnotationStore(scope, backend, durable);
          built.add(store);
          arm(store);
          return TomAnnotationStoreResult(store);
        },
        persistSettings: (next) async {
          written.add(next);
          return true;
        },
      );

  FakeDurableAnnotationStore live(TomAnnotationController controller) =>
      controller.storeFor(_doc)! as FakeDurableAnnotationStore;

  /// The target store a migration built — the second one, the source being
  /// first. Named rather than indexed at each call site so a test that builds
  /// a third store fails loudly instead of asserting about the wrong one.
  FakeDurableAnnotationStore targetOf(int attempt) {
    final targets = built
        .where((s) => s.backend == TomAnnotationBackend.sidecar)
        .toList();
    expect(targets.length, greaterThan(attempt),
        reason: 'no target store was built for attempt $attempt');
    return targets[attempt];
  }

  setUp(() {
    built = [];
    written = [];
    durable = {};
    arm = (_) {};
  });

  /// Seeds the source folder with three annotated sections.
  Future<TomAnnotationController> seeded() async {
    final controller = controllerFor();
    await controller.retain(_doc);
    final source = live(controller);
    await source.addComment(_idIntro, _comment('c-1', 'first'));
    await source.addComment(_idNotes, _comment('c-2', 'second'));
    await source.addComment(_idTasks, _comment('c-3', 'third'));
    return controller;
  }

  group('woneprpc74 a copy that dies halfway (D11 §5)', () {
    test(
        'C74-01: the folder stays on its SOURCE backend, with no pending '
        'migration and no pin written [0921]', () async {
      final controller = await seeded();
      // Fails on the flush after two of the three sections are durable — the
      // shape a real interrupted migration has, because `tomMigrateAnnotations`
      // buffers every section and flushes once.
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failPersistAfter = 2;
        }
      };

      await expectLater(
        controller.beginMigration(
          scope: _scope,
          to: TomAnnotationBackend.sidecar,
        ),
        throwsA(isA<FakeAnnotationTransportFailure>()),
      );

      expect(controller.backendOf(_scope),
          TomAnnotationBackend.githubIssues,
          reason: 'the swap happens after the copy returns, so a throw leaves '
              'the folder where it was');
      expect(live(controller).backend, TomAnnotationBackend.githubIssues,
          reason: 'and the live store is the same object, not a replacement');
      expect(controller.pendingMigration(_scope), isNull,
          reason: 'nothing to retire — there is no verified copy');
      expect(written, isEmpty,
          reason: 'the D11 §5 pin is written after the swap, so a restart '
              'must not resolve to the half-filled target');
      expect(controller.settings.backendFor(_folder), isNull);
      expect(targetOf(0).disposals, 1,
          reason: 'the abandoned target holds a broadcast controller and is in '
              'no map for a later teardown to find');
      controller.dispose();
    });

    test(
        'C74-02: the re-run reports the partial copy as already present, and '
        'copies only the rest [0921]', () async {
      final controller = await seeded();
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failPersistAfter = 2;
        }
      };
      await expectLater(
        controller.beginMigration(
          scope: _scope,
          to: TomAnnotationBackend.sidecar,
        ),
        throwsA(isA<FakeAnnotationTransportFailure>()),
      );
      final partial = targetOf(0).written;
      expect(partial, hasLength(2),
          reason: 'two sections reached durable state before the throw');

      // Second attempt, this time healthy.
      arm = (_) {};
      final migration = await controller.beginMigration(
        scope: _scope,
        to: TomAnnotationBackend.sidecar,
      );

      expect(migration.report.skipped, hasLength(2),
          reason: 'the id-keyed skip is what makes a re-run safe; without it '
              'the two already-copied comments would be duplicated');
      expect(migration.report.comments, 1,
          reason: 'only the section the first attempt never reached');
      expect(migration.report.anchorCount, 3,
          reason: 'every section is still WALKED — "sections" counts what was '
              'visited, not what was newly written');
      controller.dispose();
    });

    test(
        'C74-03: no annotation is duplicated by the re-run [0921]', () async {
      // The consequence C74-02 is a proxy for, asserted on the durable state
      // rather than on the report: a report can count a skip and a store can
      // still have written the item twice.
      final controller = await seeded();
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failPersistAfter = 2;
        }
      };
      await expectLater(
        controller.beginMigration(
          scope: _scope,
          to: TomAnnotationBackend.sidecar,
        ),
        throwsA(isA<FakeAnnotationTransportFailure>()),
      );
      arm = (_) {};
      await controller.beginMigration(
        scope: _scope,
        to: TomAnnotationBackend.sidecar,
      );

      final target = live(controller);
      for (final section in const [_idIntro, _idNotes, _idTasks]) {
        final ids =
            target.annotationsFor(section).comments.map((c) => c.id).toList();
        expect(ids.toSet(), hasLength(ids.length),
            reason: '$section holds a duplicate comment');
        expect(ids, hasLength(1));
      }
      controller.dispose();
    });

    test(
        'C74-04: a target that cannot even be opened leaves the folder exactly '
        'as it was [0921]', () async {
      // The other end of "any point in the copy": the failure lands before a
      // single write. Worth its own case because it is the branch where
      // `tomMigrateAnnotations` never ran at all, so nothing about the SKIP logic
      // is protecting the folder — only the order is.
      final controller = await seeded();
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failLoad = true;
        }
      };

      await expectLater(
        controller.beginMigration(
          scope: _scope,
          to: TomAnnotationBackend.sidecar,
        ),
        throwsA(isA<FakeAnnotationTransportFailure>()),
      );

      expect(controller.backendOf(_scope),
          TomAnnotationBackend.githubIssues);
      expect(controller.pendingMigration(_scope), isNull);
      expect(written, isEmpty);
      expect(targetOf(0).written, isEmpty);
      expect(targetOf(0).disposals, 1);
      controller.dispose();
    });

    test(
        'C74-05: a failure while READING the source leaves the folder alone '
        'too, and the source keeps its annotations [0921]', () async {
      // The third point, and the one whose damage would be worst: the source
      // is the only copy at this moment.
      final controller = await seeded();
      live(controller).failLoadSection = _idNotes;

      await expectLater(
        controller.beginMigration(
          scope: _scope,
          to: TomAnnotationBackend.sidecar,
        ),
        throwsA(isA<FakeAnnotationTransportFailure>()),
      );

      final source = live(controller);
      expect(source.backend, TomAnnotationBackend.githubIssues);
      expect(source.retirements, 0);
      expect(source.annotationsFor(_idIntro).comments, hasLength(1));
      expect(source.annotationsFor(_idNotes).comments, hasLength(1));
      expect(source.annotationsFor(_idTasks).comments, hasLength(1));
      expect(controller.pendingMigration(_scope), isNull);
      expect(written, isEmpty);
      controller.dispose();
    });
  });

  group('woneprpc74 what the operator is told', () {
    testWidgets(
        'C74-06: a failed copy shows prose and still offers the run button '
        '[0921]', (tester) async {
      final controller = await seeded();
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failPersistAfter = 2;
        }
      };
      await tester.pumpWidget(_host(controller));
      await _press(tester, 'tom-migrate-run');

      final failure = tester.widget<Text>(
        find.byKey(const Key('tom-migrate-failure')),
      );
      expect(failure.data, contains('The copy did not finish'));
      expect(failure.data, contains('still stores its annotations in '
          'GitHub Issues'));
      expect(failure.data, contains('Running it again is safe'));
      // Not the exception's text (woneprpd166): it was written for a
      // developer and can quote the file it failed on. What failed is logged
      // as structure, and the sentence says where.
      expect(failure.data, contains('diagnostics log'));
      expect(failure.data, isNot(contains('connection closed')));

      expect(find.byKey(const Key('tom-migrate-run')), findsOneWidget,
          reason: 'the whole point of a safe failure is that you can retry it');
      expect(find.byKey(const Key('tom-migrate-retire')), findsNothing,
          reason: 'nothing was copied that could be verified, so nothing is '
              'offered for retirement');
      controller.dispose();
    });

    testWidgets(
        'C74-07: a later act that succeeds clears the previous failure '
        '[0921]', (tester) async {
      // The message names a state the folder WAS in. A failed copy's "the copy
      // did not finish" standing beside a report of a copy that plainly did is
      // worse than no message: it is a message contradicted by the panel
      // around it.
      final controller = await seeded();
      arm = (store) {
        if (store.backend == TomAnnotationBackend.sidecar) {
          store.failPersistAfter = 2;
        }
      };
      await tester.pumpWidget(_host(controller));
      await _press(tester, 'tom-migrate-run');
      expect(find.byKey(const Key('tom-migrate-failure')), findsOneWidget);

      arm = (_) {};
      await _press(tester, 'tom-migrate-run');
      expect(find.byKey(const Key('tom-migrate-failure')), findsNothing,
          reason: 'the re-run succeeded');

      controller.dispose();
    });

    testWidgets(
        'C74-08: a retirement the transport refuses can be retried, and its '
        'message goes when it succeeds [0921]', (tester) async {
      // Two things at once, because they are one behaviour. D11 §5 calls
      // retirement the act that cannot be re-run — which is a statement about
      // a retirement that HAPPENED. One the transport refused has not
      // happened, and the panel now tells the operator so; that sentence has
      // to be true, and it was not: the migration marked itself settled before
      // the attempt, so every later try returned early and the source could
      // never be retired at all.
      final controller = await seeded();
      await tester.pumpWidget(_host(controller));
      await _press(tester, 'tom-migrate-run');

      final source = built.first;
      source.failRetireTimes = 1;
      await _press(tester, 'tom-migrate-retire');
      await _press(tester, 'tom-migrate-confirm');

      final failure = tester.widget<Text>(
        find.byKey(const Key('tom-migrate-failure')),
      );
      expect(failure.data, contains('was not retired'));
      expect(failure.data, contains('still in both places'));
      expect(source.retirements, 0);
      expect(find.byKey(const Key('tom-migrate-retire')), findsOneWidget,
          reason: 'the offer must survive a refusal, or the sentence above is '
              'a promise the panel cannot keep');

      await _press(tester, 'tom-migrate-retire');
      await _press(tester, 'tom-migrate-confirm');

      expect(source.retirements, 1, reason: 'the retry actually retired it');
      expect(find.byKey(const Key('tom-migrate-failure')), findsNothing,
          reason: 'the message named a state the folder has moved past');
      expect(controller.pendingMigration(_scope), isNull,
          reason: 'and the verdict is now taken');
      controller.dispose();
    });

    test(
        'C74-10: a refusal is shown as its own sentence, not as "Bad state:" '
        '[0921]', () {
      // `StateError.message` is already the operator's sentence — what was
      // wrong was the rendering. `'$error'` prefixes `Bad state: `, which
      // reads as a crash report about a deliberate refusal.
      final refusal = StateError(
        'A migration of $_folder is already awaiting a verdict; retire or '
        'abandon it before starting another.',
      );
      final said = tomMigrationFailureMessage(testTexts(), refusal,
        step: TomMigrationStep.copy,
        active: TomAnnotationBackend.githubIssues,
      );
      expect(said, refusal.message);
      expect(said, isNot(contains('Bad state')));
    });

    test(
        'C74-11: an unavailable backend is named with what it means for the '
        'folder [0921]', () {
      final said = tomMigrationFailureMessage(testTexts(), TomAnnotationBackendUnavailable(
          scope: _scope,
          requested: TomAnnotationBackend.githubIssues,
          reason: 'the folder cannot serve it',
        ),
        step: TomMigrationStep.copy,
        active: TomAnnotationBackend.sidecar,
      );
      expect(said, contains('GitHub Issues cannot store'));
      expect(said, contains('the folder cannot serve it'));
      expect(said, contains('still in Collaboration file'),
          reason: 'the reassurance names where the annotations actually are');
      // The wire name is settings vocabulary and never shown.
      expect(said, isNot(contains('github-issues')));
    });

    test(
        'C74-12: the reassurance is true of the step that failed, and the '
        'three steps differ [0921]', () {
      // The reason the step is a parameter rather than a constant. A retire
      // that failed has NOT moved the folder, so telling the operator
      // "nothing was switched" would be describing a different act; and a
      // conversion leaves a file, not a backend.
      String say(TomMigrationStep step) => tomMigrationFailureMessage(testTexts(), FakeAnnotationTransportFailure(
              _scope,
              TomAnnotationBackend.sidecar,
            ),
            step: step,
            active: TomAnnotationBackend.githubIssues,
          );

      expect(say(TomMigrationStep.copy), contains('nothing was switched'));
      expect(say(TomMigrationStep.convert),
          contains('The collaboration file was left as it was'));
      expect(say(TomMigrationStep.retire),
          contains('still in both places'));

      final said = {for (final s in TomMigrationStep.values) say(s)};
      expect(said, hasLength(TomMigrationStep.values.length),
          reason: 'a step whose sentence duplicated another would be a step '
              'the operator cannot tell apart');
      for (final step in TomMigrationStep.values) {
        expect(say(step), contains('diagnostics log'));
        expect(say(step), isNot(contains('connection closed')),
            reason: 'no unnamed failure shows its raw text (woneprpd166)');
      }
    });
  });

  testWidgets('authorization: under none the move is not offered, under read '
      'it cannot be started', (tester) async {
    built = [];
    written = [];
    durable = {};
    arm = (_) {};
    final controller = controllerFor();
    await tester.runAsync(() => controller.retain(_doc));
    await withAuthGrades(
      {'tom_annotations_ui.migration.moveButton': TomAuthState.none},
      () async {
        await tester.pumpWidget(_host(controller));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('tom-migrate-run')),
            matching: find.byType(FilledButton),
          ),
          findsNothing,
        );
      },
    );
    await withAuthGrades(
      {'tom_annotations_ui.migration.*': TomAuthState.read},
      () async {
        await tester.pumpWidget(Container());
        await tester.pumpWidget(_host(controller));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('tom-migrate-run')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(controller.pendingMigration(_scope), isNull);
      },
    );
    controller.dispose();
  });
}
