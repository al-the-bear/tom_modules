// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The install help, its route cards, the confirmation and the run view in
/// their words and grades (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`).
///
/// The widgets are constructed under `tom_tool_installer_ui`'s scope, as an
/// application mounts them, and read their words from
/// `lib/resources/tom_tool_installer_ui_en.json` there; their buttons are
/// graded by the elements `lib/resources/tom_tool_installer_ui_auth.json`
/// declares. One test mounts the package under a nested scope, one
/// constructs the help in a scope of another package.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

const _package = 'tom_tool_installer_ui';
const _notPermitted = 'You may not change this';

const _missing = LibreOfficeInstallation(state: LibreOfficeState.missing);

/// Pumps the install help for [installation] on macOS, constructed under
/// [scope], with every callback.
Future<List<String>> _pump(
  WidgetTester tester,
  LibreOfficeInstallation installation, {
  String scope = _package,
  TomToolPlatform platform = TomToolPlatform.macos,
}) async {
  final calls = <String>[];
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          scope,
          () => TomLibreOfficeInstallHelp(
            installation: installation,
            platform: platform,
            onInstall: (route) {
              calls.add('install ${route.id}');
              return TomInstallRun.finished(const TomInstallResult(0));
            },
            onOpenDownloadPage: (url) => calls.add('download'),
            onCheckAgain: () => calls.add('check'),
            onOpenTerms: (url) => calls.add('terms'),
          ),
        ),
      ),
    ),
  );
  return calls;
}

/// The widget of type [T] at [of] or below it.
T _below<T extends Widget>(WidgetTester tester, Finder of) => tester.widget<T>(
  find
      .descendant(
        of: of,
        matching: find.byWidgetPredicate((w) => w is T),
        matchRoot: true,
      )
      .first,
);

Finder _key(String key) => find.byKey(ValueKey(key));

String _why(WidgetTester tester) =>
    _below<SelectableText>(tester, _key('tool-install-why')).data!;

/// The tooltips around [key].
Iterable<String?> _tips(WidgetTester tester, String key) => tester
    .widgetList<Tooltip>(
      find.ancestor(of: _key(key), matching: find.byType(Tooltip)),
    )
    .map((t) => t.message);

void main() {
  group('words', () {
    testWidgets('TTI-UI-I18N-1: the help, the routes and the buttons in the '
        'file\'s words', (tester) async {
      await _pump(tester, _missing);
      expect(find.text('LibreOffice is not installed.'), findsOneWidget);
      expect(_why(tester), contains('None was found in the usual places on '));
      expect(find.text('Install LibreOffice on macOS'), findsOneWidget);
      expect(find.text('Install with Homebrew'), findsOneWidget);
      expect(find.text('Open the download page'), findsOneWidget);
      expect(find.text('Check again'), findsOneWidget);
      expect(
        find.text(
          'Installs LibreOffice.app into /Applications, through Homebrew\'s '
          'libreoffice cask.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Runs as you; no administrator rights are asked for.'),
        findsWidgets,
      );
    });

    testWidgets('TTI-UI-I18N-2: the reason line is worded from the code, not '
        'from the developer message', (tester) async {
      await _pump(
        tester,
        const LibreOfficeInstallation(
          state: LibreOfficeState.damaged,
          bundlePath: '/Applications/LibreOffice.app',
          reason: 'developer: lipo says x86_64',
          reasonCode: LibreOfficeReason.intelOnAppleSilicon,
        ),
      );
      expect(
        find.text(
          'LibreOffice at /Applications/LibreOffice.app cannot be used.',
        ),
        findsOneWidget,
      );
      expect(
        _why(tester),
        'Intel build on an Apple Silicon Mac. Installing it again may help.',
      );

      await _pump(
        tester,
        const LibreOfficeInstallation(
          state: LibreOfficeState.missing,
          bundlePath: '/nowhere',
          source: 'setting',
          reason: 'developer: Nothing at /nowhere.',
          reasonCode: LibreOfficeReason.nothingAtPath,
          reasonParams: {'path': '/nowhere'},
        ),
      );
      expect(
        find.text('The LibreOffice path you set cannot be used.'),
        findsOneWidget,
      );
      expect(
        _why(tester),
        '/nowhere: Nothing at /nowhere. Choose another path in the settings, '
        'or install LibreOffice.',
      );
    });

    test('TTI-UI-I18N-3: every reason code has its words', () {
      for (final code in LibreOfficeReason.values) {
        final text = libreOfficeReasonText(
          LibreOfficeInstallation(
            state: LibreOfficeState.damaged,
            reasonCode: code,
            reasonParams: const {
              'folders': '/opt/libreoffice*/program',
              'registry': true,
              'path': '/x',
              'identifier': 'org.example',
              'missing': 'soffice',
              'architectures': 'x86_64',
              'machine': 'arm64',
              'output': 'out',
              'seconds': 30,
              'exitCode': 1,
              'reported': '1.0',
              'expected': '2.0',
              'source': 'Info.plist',
            },
          ),
        );
        expect(text, isNot(contains('reasons.')), reason: code.name);
        expect(text, isNot(contains(r'${')), reason: code.name);
      }
      expect(
        libreOfficeReasonText(
          const LibreOfficeInstallation(
            state: LibreOfficeState.missing,
            reasonCode: LibreOfficeReason.noProgramFolderFound,
            reasonParams: {'folders': 'C:/LO', 'registry': true},
          ),
        ),
        'No LibreOffice program folder in C:/LO, the registry or on PATH.',
      );
      // Without a code: the developer's message, as an older caller set it.
      expect(
        libreOfficeReasonText(
          const LibreOfficeInstallation(
            state: LibreOfficeState.damaged,
            reason: 'as it was',
          ),
        ),
        'as it was',
      );
    });

    testWidgets('TTI-UI-I18N-4: the confirmation and the run in the file\'s '
        'words', (tester) async {
      await _pump(tester, _missing);
      await tester.tap(_key('tool-install-run-macos-brew-cask'));
      await tester.pumpAndSettle();
      expect(find.text('Install LibreOffice with Homebrew?'), findsOneWidget);
      expect(find.text('Read the terms'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(_key('tool-install-confirm'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'The install with Homebrew finished. Choose Check again to use '
          'LibreOffice.',
        ),
        findsOneWidget,
      );
    });
  });

  group('grades', () {
    testWidgets('TTI-UI-AUTH-1: none leaves the install buttons out', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.installHelp.installButton': TomAuthState.none},
        () async {
          await _pump(tester, _missing);
          expect(_key('tool-install-route-macos-brew-cask'), findsOneWidget);
          expect(_key('tool-install-run-macos-brew-cask'), findsNothing);
          expect(find.text('Install with Homebrew'), findsNothing);
          // The by-hand route's button is another element.
          expect(_key('tool-install-download'), findsOneWidget);
        },
      );
    });

    testWidgets('TTI-UI-AUTH-2: disabled shows the install buttons inactive '
        'under the not-permitted text; nothing runs', (tester) async {
      await withAuthGrades(
        {'$_package.installHelp.installButton': TomAuthState.disabled},
        () async {
          final calls = await _pump(tester, _missing);
          const key = 'tool-install-run-macos-brew-cask';
          expect(_key(key), findsOneWidget);
          expect(_below<FilledButton>(tester, _key(key)).onPressed, isNull);
          expect(_tips(tester, key), contains(_notPermitted));
          await tester.tap(_key(key), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(_key('tool-install-confirm-dialog'), findsNothing);
          expect(calls, isEmpty);
        },
      );
    });

    testWidgets('TTI-UI-AUTH-3: the download page and Check again are graded '
        '(none, read)', (tester) async {
      await withAuthGrades(
        {
          '$_package.installHelp.downloadPageButton': TomAuthState.none,
          '$_package.installHelp.checkAgainButton': TomAuthState.read,
        },
        () async {
          await _pump(tester, _missing);
          expect(_key('tool-install-download'), findsNothing);
          const check = 'tool-install-check-again';
          expect(_key(check), findsOneWidget);
          expect(_below<FilledButton>(tester, _key(check)).onPressed, isNull);
          expect(_tips(tester, check), contains(_notPermitted));
        },
      );
    });

    testWidgets('TTI-UI-AUTH-4: the confirmation grades its own buttons; a '
        'hidden dialog confirms nothing', (tester) async {
      await withAuthGrades(
        {
          '$_package.confirm.acceptButton': TomAuthState.none,
          '$_package.confirm.readTermsButton': TomAuthState.disabled,
        },
        () async {
          await _pump(tester, _missing);
          await tester.tap(_key('tool-install-run-macos-brew-cask'));
          await tester.pumpAndSettle();
          expect(_key('tool-install-confirm-dialog'), findsOneWidget);
          expect(_key('tool-install-confirm'), findsNothing);
          expect(
            _below<TextButton>(
              tester,
              _key('tool-install-confirm-open-terms'),
            ).onPressed,
            isNull,
          );
          await tester.tap(_key('tool-install-cancel'));
          await tester.pumpAndSettle();
        },
      );
      await withAuthGrades(
        {'$_package.confirm.installDialog': TomAuthState.none},
        () async {
          final calls = await _pump(tester, _missing);
          await tester.tap(_key('tool-install-run-macos-brew-cask'));
          await tester.pumpAndSettle();
          expect(_key('tool-install-confirm-dialog'), findsNothing);
          expect(calls, isEmpty);
          expect(_key('tool-install-run'), findsNothing);
        },
      );
    });
  });

  group('scopes', () {
    testWidgets('TTI-UI-SCOPE-1: mounted under host.$_package, it reads its '
        'words and grades there', (tester) async {
      PackageTexts.load(_package).installAt(['host.$_package']);
      await withAuthGrades(
        {'host.$_package.installHelp.installButton': TomAuthState.none},
        () async {
          await _pump(tester, _missing, scope: 'host.$_package');
          expect(find.text('LibreOffice is not installed.'), findsOneWidget);
          expect(find.text('Open the download page'), findsOneWidget);
          expect(_key('tool-install-run-macos-brew-cask'), findsNothing);
        },
      );
    });

    testWidgets('TTI-UI-SCOPE-2: embedded in another package\'s scope, it '
        'reads under its own at the root', (tester) async {
      PackageTexts.load(_package).install();
      await withAuthGrades(
        {'$_package.installHelp.installButton': TomAuthState.disabled},
        () async {
          await _pump(tester, _missing, scope: 'tom_office_editor');
          expect(find.text('LibreOffice is not installed.'), findsOneWidget);
          const key = 'tool-install-run-macos-brew-cask';
          expect(_below<FilledButton>(tester, _key(key)).onPressed, isNull);
          expect(_tips(tester, key), contains(_notPermitted));
        },
      );
    });
  });
}
