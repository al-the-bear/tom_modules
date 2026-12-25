// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

const _notFound = LibreOfficeInstallation(state: LibreOfficeState.missing);

const _tooOld = LibreOfficeInstallation(
  state: LibreOfficeState.tooOld,
  bundlePath: '/somewhere/LibreOffice',
  version: '24.2.7.2',
  source: 'applications',
);

const _unusable = LibreOfficeInstallation(
  state: LibreOfficeState.damaged,
  bundlePath: '/home/me/tools',
  reason: '/home/me/tools is not a LibreOffice program folder.',
  source: 'setting',
);

/// The ids of [platform]'s routes.
List<String> _routeIds(TomToolPlatform platform) => [
  for (final r in TomLibreOfficeTool.standard.routes(platform)) r.id,
];

Future<void> _pump(
  WidgetTester tester,
  LibreOfficeInstallation installation, {
  TomToolPlatform platform = TomToolPlatform.macos,
  TomInstallRouteRunner? onInstall,
  ValueChanged<String>? onOpenDownloadPage,
  VoidCallback? onCheckAgain,
  Map<String, bool>? routeAvailability,
}) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TomLibreOfficeInstallHelp(
          installation: installation,
          platform: platform,
          onInstall: onInstall,
          onOpenDownloadPage: onOpenDownloadPage,
          onCheckAgain: onCheckAgain,
          routeAvailability: routeAvailability,
        ),
      ),
    ),
  );
}

String _title(WidgetTester tester) => _below<Text>(
  tester,
  find.byKey(const ValueKey('tool-install-title')),
).data!;

String _why(WidgetTester tester) => _below<SelectableText>(
  tester,
  find.byKey(const ValueKey('tool-install-why')),
).data!;

/// The widget of type [T] at [of] or below it (a Flutter widget below the Tom
/// component that carries the key).
T _below<T extends Widget>(WidgetTester tester, Finder of) => tester.widget<T>(
  find
      .descendant(
        of: of,
        matching: find.byWidgetPredicate((w) => w is T),
        matchRoot: true,
      )
      .first,
);

void main() {
  group('TTI-UI-INSTALL states per platform', () {
    for (final platform in TomToolPlatform.values) {
      final minimum = TomLibreOfficeTool.standard.minimumVersion(platform);
      final cases = <(String, LibreOfficeInstallation, String, String)>[
        ('not found', _notFound, 'LibreOffice is not installed.', 'None was'),
        (
          'too old',
          _tooOld,
          'LibreOffice 24.2.7.2 is older than $minimum.',
          'Install a newer one',
        ),
        (
          'unusable path',
          _unusable,
          'The LibreOffice path you set cannot be used.',
          'is not a LibreOffice program folder',
        ),
      ];
      for (final (name, installation, title, why) in cases) {
        testWidgets(
          'TTI-UI-INSTALL-1: $name on ${platform.name}: text and routes',
          (tester) async {
            await _pump(
              tester,
              installation,
              platform: platform,
              onInstall: (_) =>
                  TomInstallRun.finished(const TomInstallResult(0)),
              onOpenDownloadPage: (_) {},
              onCheckAgain: () {},
            );
            expect(_title(tester), title);
            expect(_why(tester), contains(why));
            if (installation != _unusable) {
              expect(_why(tester), contains('LibreOffice $minimum or newer'));
            }
            for (final id in _routeIds(platform)) {
              expect(
                find.byKey(ValueKey('tool-install-route-$id')),
                findsOneWidget,
                reason: id,
              );
            }
            // Only this platform's routes.
            for (final other in TomToolPlatform.values.where(
              (p) => p != platform,
            )) {
              for (final id in _routeIds(other)) {
                expect(
                  find.byKey(ValueKey('tool-install-route-$id')),
                  findsNothing,
                );
              }
            }
            expect(
              find.byKey(const ValueKey('tool-install-download')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('tool-install-warnings')),
              platform == TomToolPlatform.linux ? findsOneWidget : findsNothing,
            );
            expect(
              find.byKey(const ValueKey('tool-install-check-again')),
              findsOneWidget,
            );
          },
        );
      }
    }

    testWidgets(
      'TTI-UI-INSTALL-2: the commands, elevation and Linux warnings',
      (tester) async {
        await _pump(tester, _notFound, platform: TomToolPlatform.linux);
        expect(find.textContaining('Snap and Flatpak'), findsOneWidget);
        expect(
          find.textContaining('/opt/libreoffice<x.y>/program'),
          findsWidgets,
        );
        expect(find.text('pkexec dpkg -i {packages}'), findsOneWidget);
        expect(
          find.text('pkexec add-apt-repository -y ppa:libreoffice/ppa'),
          findsOneWidget,
        );
        expect(
          find.text('pkexec apt-get install -y libreoffice'),
          findsOneWidget,
        );
        expect(
          find.text(
            'https://download.documentfoundation.org/libreoffice/stable/26.8.3/'
            'deb/x86_64/LibreOffice_26.8.3_Linux_x86-64_deb.tar.gz',
          ),
          findsOneWidget,
        );
        // No onInstall: the routes are shown, not runnable.
        final run = _below<FilledButton>(
          tester,
          find.byKey(const ValueKey('tool-install-run-linux-apt-ppa')),
        );
        expect(run.onPressed, isNull);

        await _pump(tester, _notFound, platform: TomToolPlatform.windows);
        expect(
          find.text(
            'winget install --id TheDocumentFoundation.LibreOffice -e '
            '--accept-package-agreements --accept-source-agreements',
          ),
          findsOneWidget,
        );
        expect(find.text('choco install libreoffice-fresh -y'), findsOneWidget);
        expect(
          find.text(TomInstallElevation.elevatedShell.description),
          findsOneWidget,
        );

        await _pump(tester, _notFound);
        expect(find.text('brew install --cask libreoffice'), findsOneWidget);
      },
    );

    testWidgets('TTI-UI-INSTALL-3: found and quarantined offer no routes', (
      tester,
    ) async {
      await _pump(
        tester,
        const LibreOfficeInstallation(
          state: LibreOfficeState.found,
          version: '26.8.3.1',
        ),
      );
      expect(_title(tester), 'LibreOffice 26.8.3.1 is ready.');
      expect(find.byKey(const ValueKey('tool-install-download')), findsNothing);
      await _pump(
        tester,
        const LibreOfficeInstallation(state: LibreOfficeState.quarantined),
      );
      expect(_title(tester), contains('has not been opened yet'));
      expect(
        find.byKey(const ValueKey('tool-install-run-macos-brew-cask')),
        findsNothing,
      );
    });
  });

  group('TTI-UI-INSTALL running a route', () {
    testWidgets(
      'TTI-UI-INSTALL-4: cancel runs nothing; confirm runs that route',
      (tester) async {
        final ran = <TomInstallRoute>[];
        await _pump(
          tester,
          _notFound,
          platform: TomToolPlatform.windows,
          onInstall: (route) {
            ran.add(route);
            return TomInstallRun.finished(const TomInstallResult(0));
          },
        );
        await tester.tap(
          find.byKey(const ValueKey('tool-install-run-windows-choco')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('tool-install-confirm-dialog')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tool-install-confirm-dialog')),
            matching: find.text('choco install libreoffice-fresh -y'),
          ),
          findsOneWidget,
        );
        expect(
          _below<Text>(
            tester,
            find.byKey(const ValueKey('tool-install-confirm-elevation')),
          ).data,
          TomInstallElevation.elevatedShell.description,
        );
        await tester.tap(find.byKey(const ValueKey('tool-install-cancel')));
        await tester.pumpAndSettle();
        expect(ran, isEmpty);
        expect(find.byKey(const ValueKey('tool-install-run')), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('tool-install-run-windows-winget')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
        await tester.pumpAndSettle();
        expect(ran.map((r) => r.id), ['windows-winget']);
      },
    );

    testWidgets('TTI-UI-INSTALL-5: the managed download names its hash check', (
      tester,
    ) async {
      await _pump(
        tester,
        _tooOld,
        platform: TomToolPlatform.linux,
        onInstall: (_) => TomInstallRun.finished(const TomInstallResult(0)),
      );
      await tester.tap(
        find.byKey(const ValueKey('tool-install-run-linux-tdf-rpm')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'LibreOffice_26.8.3_Linux_x86-64_rpm.tar.gz.sha256',
        ),
        findsWidgets,
      );
      expect(find.text(TomInstallElevation.pkexec.description), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('tool-install-cancel')));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'TTI-UI-INSTALL-6: streamed output, the end, then Check again',
      (tester) async {
        final controller = TomInstallRunController();
        var checks = 0;
        await _pump(
          tester,
          _notFound,
          onInstall: (_) {
            controller.add('==> Downloading LibreOffice\n');
            return controller.run;
          },
          onCheckAgain: () => checks++,
        );
        await tester.tap(
          find.byKey(const ValueKey('tool-install-run-macos-brew-cask')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
        await tester.pump();
        await tester.pump();
        String output() => _below<SelectableText>(
          tester,
          find.byKey(const ValueKey('tool-install-output')),
        ).data!;
        String status() => _below<Text>(
          tester,
          find.byKey(const ValueKey('tool-install-status')),
        ).data!;
        expect(output(), contains('Downloading LibreOffice'));
        expect(status(), 'Installing with Homebrew…');
        // While it runs: no second run, no Check again.
        expect(
          _below<FilledButton>(
            tester,
            find.byKey(const ValueKey('tool-install-check-again')),
          ).onPressed,
          isNull,
        );
        expect(
          _below<FilledButton>(
            tester,
            find.byKey(const ValueKey('tool-install-run-macos-brew-cask')),
          ).onPressed,
          isNull,
        );
        controller.add(
          '==> Moving App \'LibreOffice.app\' to '
          '\'/Applications/LibreOffice.app\'\n',
        );
        await tester.pump();
        expect(output(), contains('Moving App'));
        controller.finish(0);
        await tester.pump();
        await tester.pump();
        expect(status(), contains('finished. Choose Check again'));
        await tester.tap(
          find.byKey(const ValueKey('tool-install-check-again')),
        );
        expect(checks, 1);
      },
    );

    testWidgets('TTI-UI-INSTALL-7: a failed run shows its exit and message', (
      tester,
    ) async {
      await _pump(
        tester,
        _notFound,
        platform: TomToolPlatform.linux,
        onInstall: (_) => TomInstallRun.finished(
          const TomInstallResult(-1, message: 'The SHA-256 does not match'),
          output: 'downloaded 312 MB\n',
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('tool-install-run-linux-tdf-deb')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
      await tester.pumpAndSettle();
      expect(
        _below<Text>(
          tester,
          find.byKey(const ValueKey('tool-install-status')),
        ).data,
        contains('failed (exit -1): The SHA-256 does not match'),
      );
      expect(find.text('downloaded 312 MB\n'), findsOneWidget);
    });

    testWidgets('TTI-UI-INSTALL-8: a route whose package manager is missing', (
      tester,
    ) async {
      await _pump(
        tester,
        _notFound,
        platform: TomToolPlatform.windows,
        onInstall: (_) => throw StateError('not run'),
        routeAvailability: const {'windows-choco': false},
      );
      expect(
        find.byKey(const ValueKey('tool-install-unavailable-windows-choco')),
        findsOneWidget,
      );
      expect(
        _below<FilledButton>(
          tester,
          find.byKey(const ValueKey('tool-install-run-windows-choco')),
        ).onPressed,
        isNull,
      );
      expect(
        _below<FilledButton>(
          tester,
          find.byKey(const ValueKey('tool-install-run-windows-winget')),
        ).onPressed,
        isNotNull,
      );
    });
  });

  testWidgets('TTI-UI-INSTALL-9: the download link and Check again', (
    tester,
  ) async {
    final links = <String>[];
    var checks = 0;
    await _pump(
      tester,
      _tooOld,
      platform: TomToolPlatform.windows,
      onOpenDownloadPage: links.add,
      onCheckAgain: () => checks++,
    );
    await tester.tap(find.byKey(const ValueKey('tool-install-download')));
    expect(links, [kLibreOfficeDownloadPage]);
    await tester.tap(find.byKey(const ValueKey('tool-install-check-again')));
    expect(checks, 1);
  });

  testWidgets('TTI-UI-INSTALL-10: Linux\'s minimum: 26.8.2.2 is enough there', (
    tester,
  ) async {
    const old = LibreOfficeInstallation(
      state: LibreOfficeState.tooOld,
      version: '26.8.2.2',
      minimumVersion: kLibreOfficeMinimumVersion,
    );
    await _pump(tester, old);
    expect(_title(tester), 'LibreOffice 26.8.2.2 is older than 26.8.3.1.');
    expect(
      TomLibreOfficeTool.standard.meetsMinimum(
        '26.8.2.2',
        TomToolPlatform.linux,
      ),
      isTrue,
    );
    expect(
      TomLibreOfficeTool.standard.meetsMinimum(
        '26.8.2.2',
        TomToolPlatform.macos,
      ),
      isFalse,
    );
  });
}
