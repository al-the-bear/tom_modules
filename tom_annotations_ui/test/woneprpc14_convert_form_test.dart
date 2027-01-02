/// woneprpc14 — D11 §4.2's "explicit folder action", as the controller
/// performs it.
///
/// D11 §4.2 fixes a folder's container form at creation and allows exactly one
/// way out: an explicit act. The act is awkward for a reason that is not
/// incidental — the live store holds the very file the conversion deletes — so
/// the controller has to tear its own store down, convert, and put a store
/// back. Every test here is about one of the three moments that sequence can go
/// wrong:
///
///  * **before** — an unflushed write is in memory and the converter reads
///    storage, so a conversion that did not flush would drop it silently;
///  * **during** — the folder has no store at all, and a converter that throws
///    would leave it that way;
///  * **instead** — the states where the action must refuse rather than guess.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'support/names.dart';

const _folder = '/docs';
const _scope = TomAnnotationScope(names: testNames, _folder);
const _locator = '$_folder/handbook.webwork.kdbx';

final class _Store extends TomAnnotationStoreBase {
  _Store(this.scope, this.form);

  @override
  final TomAnnotationScope scope;

  /// Which container this store stands for, so a test can tell the store built
  /// before a conversion from the one built after it.
  final TomCollaborationForm form;

  int flushes = 0;
  int disposals = 0;
  Object? flushError;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retireSource() async {}

  @override
  Future<void> flush() async {
    flushes++;
    final failure = flushError;
    if (failure != null) throw failure;
    await super.flush();
  }

  @override
  Future<void> dispose() async {
    disposals++;
    await super.dispose();
  }
}

/// A folder whose container form the test controls, and which records every
/// conversion asked of it.
class _Folder {
  _Folder({this.form = TomCollaborationForm.yaml, this.bothPresent = false});

  TomCollaborationForm form;
  bool bothPresent;
  Object? convertError;

  final List<TomCollaborationForm> requested = [];
  final List<_Store> built = [];

  TomAnnotationStoreResult store(
    TomAnnotationScope scope,
    TomAnnotationBackend backend,
    TomCollaborationForm? configured,
  ) {
    if (backend == TomAnnotationBackend.githubIssues) {
      // The Issues backend keeps no collaboration file, so it carries no
      // container — which is what makes the conversion action absent for it
      // rather than merely disabled.
      final store = _Store(scope, TomCollaborationForm.yaml);
      built.add(store);
      return TomAnnotationStoreResult(store);
    }
    final store = _Store(scope, form);
    built.add(store);
    return TomAnnotationStoreResult(
      store,
      container: TomCollaborationChoice(
        form: form,
        discovery: TomCollaborationDiscovery(
          scope: scope,
          present: bothPresent
              ? TomCollaborationForm.values.toSet()
              : {form},
        ),
      ),
    );
  }

  Future<TomCollaborationForm> convert(
    TomAnnotationScope scope,
    TomCollaborationForm target,
  ) async {
    requested.add(target);
    final failure = convertError;
    if (failure != null) throw failure;
    form = target;
    return target;
  }
}

TomAnnotationController _controller(
  _Folder folder, {
  bool withConverter = true,
  TomDiagnostics? diagnostics,
}) =>
    TomAnnotationController(
      scopeFor: testScopeFor,
      settings: TomCollaborationSettings(),
      diagnostics: diagnostics ?? const TomNullDiagnostics(),
      createStore: folder.store,
      convertContainer: withConverter ? folder.convert : null,
    );

void main() {
  group('woneprpc14 the conversion, when it runs', () {
    test('WONEPRPC14-11: flushes, replaces the store, and keeps the holders '
        '[0918]', () async {
      final folder = _Folder();
      final controller = _controller(folder);
      await controller.retain(_locator);
      await controller.retain('$_folder/second.webwork.zip');
      final before = folder.built.single;

      final change = await controller.convertCollaborationForm(
        scope: _scope,
        target: TomCollaborationForm.kdbx,
      );

      expect(change.from, TomCollaborationForm.yaml);
      expect(change.to, TomCollaborationForm.kdbx);
      expect(folder.requested, [TomCollaborationForm.kdbx]);

      // Before: anything only in memory would have been dropped by a converter
      // that reads the file.
      expect(before.flushes, 1);
      expect(before.disposals, 1, reason: 'nothing may hold the deleted file');

      // After: a live store in the new form, and the two documents that were
      // holding the folder still are.
      expect(controller.collaborationFormOf(_scope),
          TomCollaborationForm.kdbx);
      expect(folder.built.last.form, TomCollaborationForm.kdbx);
      await controller.release(_locator);
      expect(controller.storeFor('$_folder/second.webwork.zip'), isNotNull,
          reason: 'a conversion must not silently drop a holder');
      controller.dispose();
    });

    test('WONEPRPC14-12: records what it did [0918]', () async {
      final sink = TomInMemoryDiagnostics();
      final folder = _Folder();
      final controller = _controller(folder, diagnostics: sink);
      await controller.retain(_locator);
      await controller.convertCollaborationForm(
        scope: _scope,
        target: TomCollaborationForm.kdbx,
      );

      final logged = sink.events
          .where((event) => event.operation == 'collaboration.convert')
          .toList();
      expect(logged, hasLength(1));
      expect(logged.single.fields,
          containsPair('from', 'yaml'));
      expect(logged.single.fields, containsPair('to', 'kdbx'));
      expect(logged.single.fields, containsPair('folder', _folder));
      controller.dispose();
    });
  });

  group('woneprpc14 the conversion, when it does not', () {
    test('WONEPRPC14-13: a folder holding BOTH files is refused, and the '
        'converter is never called [0918]', () async {
      final folder = _Folder(bothPresent: true);
      final controller = _controller(folder);
      await controller.retain(_locator);

      expect(controller.collaborationBothPresent(_scope), isTrue);
      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains(testNames.kdbx),
              contains(testNames.yaml)),
        )),
      );
      // The point of refusing *here* as well as in the converter: nothing was
      // torn down, so the folder is exactly as it was.
      expect(folder.requested, isEmpty);
      expect(folder.built.single.disposals, 0);
      expect(controller.storeFor(_locator), isNotNull);
      controller.dispose();
    });

    test('WONEPRPC14-14: a converter that throws leaves the folder with a '
        'LIVE store [0918]', () async {
      final folder = _Folder()..convertError = StateError('disk is full');
      final controller = _controller(folder);
      await controller.retain(_locator);

      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>()),
      );

      // The failure is recoverable rather than a folder nobody can annotate
      // until they restart — and it re-discovers the untouched source, so the
      // form on screen is what is actually on disk.
      expect(controller.storeFor(_locator), isNotNull);
      expect(controller.collaborationFormOf(_scope),
          TomCollaborationForm.yaml);
      expect(folder.built, hasLength(2), reason: 'torn down, then rebuilt');
      controller.dispose();
    });

    test('WONEPRPC14-15: a flush that fails aborts before anything is torn '
        'down [0918]', () async {
      final folder = _Folder();
      final controller = _controller(folder);
      await controller.retain(_locator);
      final store = folder.built.single
        ..flushError = StateError('the sidecar is read-only');

      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>()),
      );
      expect(store.disposals, 0);
      expect(folder.requested, isEmpty);
      expect(controller.storeFor(_locator), same(store));
      controller.dispose();
    });

    test('WONEPRPC14-16: a build with no converter says so, and refuses '
        '[0918]', () async {
      final folder = _Folder();
      final controller = _controller(folder, withConverter: false);
      await controller.retain(_locator);

      expect(controller.canConvertCollaborationForm, isFalse);
      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>()),
      );
      controller.dispose();
    });

    test('WONEPRPC14-17: a backend with no collaboration file has no form to '
        'convert [0918]', () async {
      final folder = _Folder();
      final controller = _controller(folder);
      const document = 'github:acme/docs/handbook.webwork.kdbx';
      await controller.retain(document);
      final scope = testScopeFor(document);

      expect(controller.collaborationFormOf(scope), isNull);
      await expectLater(
        controller.convertCollaborationForm(
          scope: scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>()),
      );
      controller.dispose();
    });

    test('WONEPRPC14-18: converting to the form it already has is refused '
        '[0918]', () async {
      final folder = _Folder(form: TomCollaborationForm.kdbx);
      final controller = _controller(folder);
      await controller.retain(_locator);

      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(folder.requested, isEmpty);
      controller.dispose();
    });

    test('WONEPRPC14-19: a closed folder has nothing to convert [0918]',
        () async {
      final controller = _controller(_Folder());
      await expectLater(
        controller.convertCollaborationForm(
          scope: _scope,
          target: TomCollaborationForm.kdbx,
        ),
        throwsA(isA<StateError>()),
      );
      controller.dispose();
    });
  });
}
