/// The ZetaOffice view in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The view and its controller are constructed under
/// `tom_office_zetaoffice`'s scope, as a host mounts the package, and read
/// their words from `lib/resources/tom_office_zetaoffice_en.json` there;
/// their buttons are graded by the elements
/// `lib/resources/tom_office_zetaoffice_auth.json` declares. One test mounts
/// the package under a nested scope.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_office_zetaoffice/testing.dart';
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support.dart';

const _package = 'tom_office_zetaoffice';
const _notPermitted = 'You may not change this';

class _Tab {
  _Tab({
    TomZetaOfficeCacheState cache = TomZetaOfficeCacheState.missing,
    bool browser = false,
    bool download = false,
    this.scope = _package,
  }) : files = FakeZetaOfficeFiles(state: cache, keptByBrowser: browser) {
    controller = runInScopePath(
      scope,
      () => TomZetaOfficeController(
        host: host,
        files: files,
        serving: serving,
        fileDownload: download
            ? (name, bytes) async => downloads.add((name, bytes))
            : null,
      ),
    );
  }

  final String scope;
  final host = TestHost();
  final FakeZetaOfficeFiles files;
  final serving = FakeZetaOfficeServing();
  final channel = FakeZetaOfficeChannel();
  final downloads = <(String, Uint8List)>[];
  late final TomZetaOfficeController controller;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: runInScopePath(
            scope,
            () => TomZetaOfficeView(
              controller: controller,
              channelForTesting: channel,
            ),
          ),
        ),
      ),
    );
    await settle(tester, controller.prepare());
  }

  Future<void> settle(WidgetTester tester, Future<void> future) async {
    var done = false;
    unawaited(future.whenComplete(() => done = true));
    for (var i = 0; i < 100 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await settle(tester, controller.close());
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump(const Duration(seconds: 2));
  }
}

/// The [T] the component keyed [key] draws.
T _inner<T extends Widget>(WidgetTester tester, String key) => tester.widget<T>(
  find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byWidgetPredicate((w) => w is T),
    matchRoot: true,
  ),
);

void main() {
  group('words', () {
    testWidgets('the download prompt on a machine names the size', (
      tester,
    ) async {
      final tab = _Tab();
      await tab.pump(tester);
      expect(
        find.text(
          'ZetaOffice runs LibreOffice in the browser engine. Its files are '
          'downloaded once from cdn.zetaoffice.net and kept on this machine: '
          '52.5 MB.',
        ),
        findsOneWidget,
      );
      expect(find.text('Download 52.5 MB'), findsOneWidget);
      await tab.close(tester);
    });

    testWidgets('the damaged cache says why, with the cache\'s diagnostic', (
      tester,
    ) async {
      final tab = _Tab(cache: TomZetaOfficeCacheState.damaged);
      await tab.pump(tester);
      expect(
        find.text(
          'The cached files are damaged (soffice.wasm.br does not match its '
          'checksum); they are downloaded again.',
        ),
        findsOneWidget,
      );
      await tab.close(tester);
    });

    testWidgets('the browser\'s prompt, its load button and the file '
        'instead', (tester) async {
      final tab = _Tab(browser: true, download: true);
      await tab.pump(tester);
      expect(
        find.text(
          'ZetaOffice runs LibreOffice in this browser. To open report.docx '
          'the browser loads it from cdn.zetaoffice.net, about 52.5 MB, and '
          'keeps it in its cache. It needs about 3 GB of memory.',
        ),
        findsOneWidget,
      );
      expect(find.text('Load ZetaOffice (52.5 MB)'), findsOneWidget);
      expect(find.text('Download report.docx instead'), findsOneWidget);
      await tab.close(tester);
    });

    testWidgets('the start, the failure, the content process, another tab', (
      tester,
    ) async {
      var tab = _Tab(cache: TomZetaOfficeCacheState.ready);
      await tab.pump(tester);
      expect(
        find.text('Starting ZetaOffice for report.docx… 0 s'),
        findsOneWidget,
      );
      expect(
        find.text(
          'The first start compiles 160 MB of WebAssembly; it can take up to '
          'three minutes.',
        ),
        findsOneWidget,
      );
      tab.channel.emit({'type': 'ready'});
      await tester.pump();
      expect(tab.controller.statusText, 'ZetaOffice is running');
      expect(find.text('ZetaOffice is running'), findsOneWidget);

      final second = _Tab(cache: TomZetaOfficeCacheState.ready);
      await second.pump(tester);
      expect(
        find.text(
          'Another ZetaOffice tab is open. ZetaOffice runs in one tab at a '
          'time: close the other one first.',
        ),
        findsOneWidget,
      );
      await second.close(tester);

      await tab.pump(tester);
      tab.channel.emit({
        'type': 'error',
        'code': 'outOfMemory',
        'message': 'memory',
      });
      await tester.pump();
      expect(
        find.text(
          'ZetaOffice ran out of memory on report.docx (it needs about 3 GB). '
          'Unsaved changes are lost.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      await tab.close(tester);

      tab = _Tab(cache: TomZetaOfficeCacheState.ready);
      await tab.pump(tester);
      tab.controller.contentProcessGone();
      await tester.pump();
      expect(
        find.text(
          'The system ended the web content process that showed this '
          'document. Unsaved changes are lost.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reopen'), findsOneWidget);
      expect(
        tab.host.notices.last.$2,
        'The web content process showing report.docx was ended by the '
        'system; unsaved changes are lost.',
      );
      await tab.close(tester);
    });

    test('ZetaOffice\'s reasons in words', () {
      expect(zetaOfficeReason('  '), 'ZetaOffice gave no reason.');
      expect(zetaOfficeReason('IO error'), 'ZetaOffice reported: IO error.');
    });
  });

  group('grades', () {
    testWidgets('the download button graded none is left out', (tester) async {
      await withAuthGrades(
        {'$_package.download.downloadButton': TomAuthState.none},
        () async {
          final tab = _Tab();
          await tab.pump(tester);
          expect(find.byKey(const ValueKey('zeta-download')), findsNothing);
          expect(find.textContaining('52.5 MB'), findsOneWidget);
          await tab.close(tester);
        },
      );
    });

    testWidgets('the download button graded disabled is inactive and says '
        'it is not permitted', (tester) async {
      await withAuthGrades(
        {'$_package.download.downloadButton': TomAuthState.disabled},
        () async {
          final tab = _Tab();
          await tab.pump(tester);
          final button = _inner<FilledButton>(tester, 'zeta-download');
          expect(button.onPressed, isNull);
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          await tab.close(tester);
        },
      );
    });

    testWidgets('the browser\'s load button and the file instead graded '
        'none are left out; Try again graded read is inactive', (tester) async {
      await withAuthGrades(
        {
          '$_package.download.loadButton': TomAuthState.none,
          '$_package.file.downloadInsteadButton': TomAuthState.none,
          '$_package.failed.tryAgainButton': TomAuthState.read,
        },
        () async {
          final tab = _Tab(browser: true, download: true);
          await tab.pump(tester);
          expect(find.byKey(const ValueKey('zeta-download')), findsNothing);
          expect(
            find.byKey(const ValueKey('zeta-file-download')),
            findsNothing,
          );
          await tab.settle(tester, tab.controller.start());
          tab.channel.emit({
            'type': 'error',
            'code': 'notIsolated',
            'message': 'crossOriginIsolated is false',
          });
          await tester.pump();
          expect(
            _inner<FilledButton>(tester, 'zeta-try-again').onPressed,
            isNull,
          );
          expect(find.byTooltip(_notPermitted), findsOneWidget);
          await tab.close(tester);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the view and the controller '
      'read the package\'s words there', (tester) async {
    final texts = PackageTexts.load(_package);
    installTexts(texts.mountedAt('host.$_package'));
    final tab = _Tab(scope: 'host.$_package');
    await tab.pump(tester);
    expect(find.text('Download 52.5 MB'), findsOneWidget);
    tab.controller.contentProcessGone();
    await tester.pump();
    expect(find.text('Reopen'), findsOneWidget);
    expect(tab.host.notices.last.$2, contains('report.docx was ended'));
    await tab.close(tester);
  });
}
