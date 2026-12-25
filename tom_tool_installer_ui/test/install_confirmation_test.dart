// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every install shows the publisher, the terms and what goes where, and
/// runs only after the user accepted (legal question L-3); a newer
/// LibreOffice than the tested one is used with an *untested version* notice
/// (WF-12 (b)).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

const _missing = LibreOfficeInstallation(state: LibreOfficeState.missing);

Future<void> _pump(
  WidgetTester tester,
  LibreOfficeInstallation installation, {
  TomInstallRouteRunner? onInstall,
  ValueChanged<String>? onOpenTerms,
}) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TomLibreOfficeInstallHelp(
          installation: installation,
          platform: TomToolPlatform.macos,
          onInstall: onInstall,
          onOpenTerms: onOpenTerms,
        ),
      ),
    ),
  );
}

String _text(WidgetTester tester, String key) =>
    _below<Text>(tester, find.byKey(ValueKey(key))).data!;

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
  testWidgets('TTI-UI-CONFIRM-1: the confirmation names the publisher, the '
      'terms with their link and notice, and what the route installs where; '
      'Cancel runs nothing', (tester) async {
    var runs = 0;
    final opened = <String>[];
    await _pump(
      tester,
      _missing,
      onInstall: (route) {
        runs++;
        return TomInstallRunController().run;
      },
      onOpenTerms: opened.add,
    );
    await tester.tap(
      find.byKey(const ValueKey('tool-install-run-macos-brew-cask')),
    );
    await tester.pumpAndSettle();

    expect(
      _text(tester, 'tool-install-confirm-publisher'),
      contains('published by The Document Foundation'),
    );
    expect(
      _text(tester, 'tool-install-confirm-terms'),
      startsWith('It is used under MPL-2.0: LibreOffice is free software'),
    );
    expect(find.text(TomLibreOfficeTool.standard.terms.url), findsOneWidget);
    expect(
      _text(tester, 'tool-install-confirm-installs'),
      'It installs: LibreOffice.app into /Applications, through Homebrew\'s '
      'libreoffice cask.',
    );
    await tester.tap(
      find.byKey(const ValueKey('tool-install-confirm-open-terms')),
    );
    expect(opened, [TomLibreOfficeTool.standard.terms.url]);

    await tester.tap(find.byKey(const ValueKey('tool-install-cancel')));
    await tester.pumpAndSettle();
    expect(runs, 0);
    expect(find.byKey(const ValueKey('tool-install-run')), findsNothing);
  });

  testWidgets('TTI-UI-CONFIRM-2: Accept and install runs the route', (
    tester,
  ) async {
    final ran = <String>[];
    await _pump(
      tester,
      _missing,
      onInstall: (route) {
        ran.add(route.id);
        return TomInstallRunController().run;
      },
    );
    await tester.tap(
      find.byKey(const ValueKey('tool-install-run-macos-brew-cask')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Accept and install'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
    await tester.pump();
    expect(ran, ['macos-brew-cask']);
    expect(find.byKey(const ValueKey('tool-install-run')), findsOneWidget);
  });

  testWidgets('TTI-UI-CONFIRM-3: a newer LibreOffice than the tested one is '
      'ready, with the untested-version notice', (tester) async {
    await _pump(
      tester,
      const LibreOfficeInstallation(
        state: LibreOfficeState.found,
        version: '27.2.0.1',
      ),
    );
    expect(
      _text(tester, 'tool-install-title'),
      'LibreOffice 27.2.0.1 is ready.',
    );
    expect(
      _below<SelectableText>(
        tester,
        find.byKey(const ValueKey('tool-install-why')),
      ).data,
      'LibreOffice 27.2.0.1 is newer than the tested 26.8.3.1: it is used, '
      'but it has not been tested with this app.',
    );
  });
}
