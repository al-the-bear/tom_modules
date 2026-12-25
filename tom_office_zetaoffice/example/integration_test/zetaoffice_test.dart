// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// ZetaOffice in the webview on mbp: a DOCX, an XLSX and a PPTX open in
/// `TomZetaOfficeView`, are edited, saved and reopened with the change; the
/// second open reuses the cached files. The first run downloads ZetaOffice
/// (52.5 MB) into the cache after tapping the prompt's button.
///
/// ```sh
/// cd tom_ai/modules/tom_office_zetaoffice/example
/// flutter test integration_test/zetaoffice_test.dart -d macos
/// ```
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';
import 'package:tom_office_zetaoffice_example/example_texts.dart';
import 'package:tom_office_zetaoffice_example/main.dart';

void _step(String what) => debugPrint('[ZETA-IT] $what');

Future<void> _until(
  WidgetTester tester,
  bool Function() done,
  String what, {
  int seconds = 30,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('no $what');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Runs [future] to its end while pumping.
Future<T> _drive<T>(
  WidgetTester tester,
  Future<T> future,
  String what, {
  int seconds = 120,
}) async {
  var done = false;
  late T value;
  Object? error;
  unawaited(
    future.then(
      (v) {
        value = v;
        done = true;
      },
      onError: (Object e) {
        error = e;
        done = true;
      },
    ),
  );
  await _until(tester, () => done, what, seconds: seconds);
  if (error != null) throw error!;
  return value;
}

/// The text of every part of the zip at [path].
Future<String> _zipText(WidgetTester tester, String path) async {
  final result = await tester.runAsync(
    () => Process.run('unzip', ['-p', path], stdoutEncoding: latin1),
  );
  return result!.stdout as String;
}

/// Opens [sample] in ZetaOffice and waits until the document shows.
Future<TomZetaOfficeController> _open(
  WidgetTester tester,
  ZetaOfficeExamplePageState page,
  Future<void> Function() open,
) async {
  unawaited(open());
  await _until(tester, () => page.zeta != null, 'controller');
  final z = page.zeta!;
  z.notices.listen((n) => _step('notice ${n.kind}: ${n.message}'));
  await _until(
    tester,
    () => z.state != TomZetaOfficeState.checking,
    'cache check',
  );
  if (z.state == TomZetaOfficeState.needsDownload) {
    _step('download prompt: ${z.downloadSize} bytes');
    await tester.tap(find.byKey(const ValueKey('zeta-download')));
    await _until(
      tester,
      () =>
          z.state != TomZetaOfficeState.downloading &&
          z.state != TomZetaOfficeState.needsDownload,
      'download',
      seconds: 900,
    );
  }
  await _until(
    tester,
    () =>
        z.state == TomZetaOfficeState.open ||
        z.state == TomZetaOfficeState.failed,
    'document (status ${z.statusText})',
    seconds: 240,
  );
  if (z.state == TomZetaOfficeState.failed) {
    fail('ZetaOffice failed: ${z.error}');
  }
  _step('open: ${z.kind} ${z.product}, cache reused ${z.cacheReused}');
  return z;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installExampleTexts);
  // The [ZO] trail in the log.
  kZetaOfficeDebug = true;
  // `--dart-define=ZETA_SAMPLES=deck.pptx` runs one sample.
  const only = String.fromEnvironment('ZETA_SAMPLES');
  final samples = only.isEmpty
      ? ['report.docx', 'sheet.xlsx', 'deck.pptx']
      : only.split(',');

  testWidgets('ZO-IT: DOCX, XLSX and PPTX edited, saved and reopened in '
      'ZetaOffice', (tester) async {
    await tester.pumpWidget(const ZetaOfficeExampleApp());
    final page = tester.state<ZetaOfficeExamplePageState>(
      find.byType(ZetaOfficeExamplePage),
    );

    var first = true;
    for (final sample in samples) {
      _step('--- $sample');
      final marker = 'ZETA${sample.split('.').first.toUpperCase()}MARK';
      var z = await _open(tester, page, () => page.openSample(sample));
      if (!first) expect(z.cacheReused, isTrue, reason: '$sample: cache');
      first = false;
      final path = page.filePath!;
      expect(await _zipText(tester, path), isNot(contains(marker)));

      await _drive(tester, z.editForTest(marker), 'edit');
      await _until(tester, () => z.isDirty, 'dirty', seconds: 60);
      final outcome = await _drive(tester, z.save(), 'save', seconds: 180);
      _step('save: $outcome');
      expect(outcome.name, 'saved', reason: '$sample: save');
      await _until(tester, () => !z.isDirty, 'clean after save');
      expect(
        await _zipText(tester, path),
        contains(marker),
        reason: '$sample: the file holds the change',
      );

      z = await _open(tester, page, page.reopen);
      expect(z.cacheReused, isTrue, reason: '$sample: reopen uses the cache');
      final text = await _drive(tester, z.readForTest(), 'read');
      expect(text, contains(marker), reason: '$sample: reopened with it');
      _step('$sample ok');
    }
    await _drive(tester, page.zeta!.close(), 'close');
  }, timeout: const Timeout(Duration(minutes: 40)));

  testWidgets('ZO-IT-2: a save ZetaOffice cannot do (letter.docx as DOCX) is '
      'reported and leaves the document dirty and the file as it was', (
    tester,
  ) async {
    if (only.isNotEmpty && !only.contains('letter.docx')) return;
    await tester.pumpWidget(const ZetaOfficeExampleApp());
    final page = tester.state<ZetaOfficeExamplePageState>(
      find.byType(ZetaOfficeExamplePage),
    );
    final z = await _open(tester, page, () => page.openSample('letter.docx'));
    final path = page.filePath!;
    final before = File(path).readAsBytesSync();
    await _drive(tester, z.editForTest('ZETALETTERMARK'), 'edit');
    await _until(tester, () => z.isDirty, 'dirty', seconds: 60);
    final outcome = await _drive(tester, z.save(), 'save', seconds: 180);
    _step('letter save: $outcome');
    expect(outcome.name, 'failed');
    await tester.pump();
    expect(z.isDirty, isTrue, reason: 'still dirty');
    expect(File(path).readAsBytesSync(), before, reason: 'file untouched');
    await _drive(tester, z.close(), 'close');
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('ZO-IT-3: a document switched read-only refuses what a user '
      'tries, keeps its unsaved changes and saves them once it is editable '
      'again', (tester) async {
    await tester.pumpWidget(const ZetaOfficeExampleApp());
    final page = tester.state<ZetaOfficeExamplePageState>(
      find.byType(ZetaOfficeExamplePage),
    );
    // `--dart-define=ZETA_SNAPSHOTS=<folder>` keeps a picture of each
    // read-only document (LibreOffice's read-only bar).
    const snapshots = String.fromEnvironment('ZETA_SNAPSHOTS');
    for (final sample in samples) {
      // The sheet is switched without unsaved changes (the copy route).
      final dirty = sample != 'sheet.xlsx';
      _step('--- read-only $sample (unsaved changes: $dirty)');
      final first = 'ZETARO${sample.split('.').first.toUpperCase()}ONE';
      final second = 'ZETARO${sample.split('.').first.toUpperCase()}TWO';
      final z = await _open(tester, page, () => page.openSample(sample));
      final path = page.filePath!;
      if (dirty) {
        await _drive(tester, z.editForTest(first), 'edit');
        await _until(tester, () => z.isDirty, 'dirty', seconds: 60);
      }

      z.setReadOnly(true);
      await _until(
        tester,
        () => z.isLoadedReadOnly && !z.isSwitchingReadOnly,
        'read-only',
        seconds: 120,
      );
      expect(z.isDirty, dirty, reason: '$sample: unsaved changes kept');
      if (dirty) {
        expect(await _drive(tester, z.readForTest(), 'read'), contains(first));
      }
      final probe = await _drive(tester, z.probeReadOnlyForTest(), 'probe');
      _step('probe: $probe');
      expect(probe['readOnly'], isTrue, reason: '$sample: no Edit Document');
      expect(probe['unchanged'], isTrue, reason: '$sample: nothing edited');
      final results = probe['results'] as Map? ?? const {};
      for (final command in ['.uno:RunMacro', '.uno:Save', '.uno:SaveAs']) {
        expect(results[command], 'refused', reason: '$sample: $command');
      }
      for (final command in ['.uno:Copy', '.uno:SearchDialog']) {
        expect(results[command], 'offered', reason: '$sample: $command');
      }
      if (snapshots.isNotEmpty) {
        await tester.pump(const Duration(seconds: 2));
        final png = await _drive(tester, z.snapshotForTest(), 'snapshot');
        if (png != null) {
          File('$snapshots/read_only_$sample.png').writeAsBytesSync(png);
        }
      }
      final refused = await _drive(tester, z.save(), 'save');
      expect(refused.name, 'refused', reason: '$sample: no save');

      z.setReadOnly(false);
      await _until(
        tester,
        () => !z.isLoadedReadOnly && !z.isSwitchingReadOnly,
        'editable',
        seconds: 120,
      );
      expect(z.isDirty, dirty, reason: '$sample: still unsaved');
      await _drive(tester, z.editForTest(second), 'edit');
      await _until(tester, () => z.isDirty, 'dirty', seconds: 60);
      final outcome = await _drive(tester, z.save(), 'save', seconds: 180);
      expect(outcome.name, 'saved', reason: '$sample: save');
      final saved = await _zipText(tester, path);
      expect(saved, contains(second), reason: '$sample: the new change');
      if (dirty) {
        expect(saved, contains(first), reason: '$sample: the kept change');
      }
      _step('read-only $sample ok');
    }
    await _drive(tester, page.zeta!.close(), 'close');
  }, timeout: const Timeout(Duration(minutes: 30)));
}
