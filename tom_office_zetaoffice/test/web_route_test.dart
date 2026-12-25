// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The web route's controller side against fakes (FQ-4 (b)): the storage
/// hook, saves handed back as blobs, ZetaOffice ending in use, the file's
/// download as the fallback, the browser's wording of the prompt. The route
/// itself in Chrome: `example/integration_test/web_zetaoffice_test.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_office_zetaoffice/testing.dart';
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';

import 'support.dart';

class _Tab {
  _Tab({bool download = true, bool browser = true})
    : files = FakeZetaOfficeFiles(keptByBrowser: browser) {
    controller = TomZetaOfficeController(
      host: host,
      storage: TomDocumentStorage(fileSystem: fs, uri: uri),
      files: files,
      serving: serving,
      fileDownload: download
          ? (name, bytes) async => downloads.add((name, bytes))
          : null,
      saveTimeout: const Duration(seconds: 5),
    );
  }

  /// The host's own file system and path: never used with a storage.
  final host = TestHost(filePath: '/host/unused.docx');
  final fs = TomMemoryFileSystem(root: Uri.parse('memory:/'));
  late final Uri uri = fs.uriOf('docs/report.docx');
  final FakeZetaOfficeFiles files;
  final serving = FakeZetaOfficeServing();
  final channel = FakeZetaOfficeChannel();
  final downloads = <(String, Uint8List)>[];
  late final TomZetaOfficeController controller;

  Future<void> pump(WidgetTester tester) async {
    await fs.write(uri, Uint8List.fromList(utf8.encode('original')));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TomZetaOfficeView(
            controller: controller,
            channelForTesting: channel,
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

  Future<void> open(WidgetTester tester) async {
    await settle(tester, controller.download());
    channel
      ..emit({'type': 'ready'})
      ..emit({'type': 'loaded', 'kind': 'text', 'product': 'ZetaOffice'});
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await settle(tester, controller.close());
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  }

  Future<String> text() async => utf8.decode((await fs.read(uri)).bytes);
}

void main() {
  testWidgets('ZO-WEB-1: the browser\'s prompt says the browser loads and '
      'keeps ZetaOffice, with its size and memory, and offers the file '
      'instead', (tester) async {
    final tab = _Tab();
    await tab.pump(tester);
    expect(tab.controller.state, TomZetaOfficeState.needsDownload);
    expect(find.textContaining('keeps it in its cache'), findsOneWidget);
    expect(find.textContaining('about 3 GB of memory'), findsOneWidget);
    expect(find.text('Load ZetaOffice (52.5 MB)'), findsOneWidget);
    expect(tab.serving.starts, 0, reason: 'nothing before the yes');
    await tester.tap(find.text('Download report.docx instead'));
    await tester.pump();
    for (var i = 0; i < 10 && tab.downloads.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(tab.downloads.single.$1, 'report.docx');
    expect(utf8.decode(tab.downloads.single.$2), 'original');
    await tab.close(tester);
  });

  testWidgets('ZO-WEB-2: through the storage hook the document is read and '
      'a save handed back as a blob is written through the file system over '
      'the revision read', (tester) async {
    final tab = _Tab();
    await tab.pump(tester);
    await tab.open(tester);
    final c = tab.controller;
    expect(c.state, TomZetaOfficeState.open);
    expect(c.filePath, 'docs/report.docx');
    expect(c.name, 'report.docx');
    expect(tab.serving.documentPath, 'docs/report.docx');
    expect(tab.serving.access, isA<TomFileSystemBinaryFiles>());
    tab.channel.onCall = (function, args) {
      if (function != 'save') return;
      tab.serving.blobs['blob:saved-1'] = utf8.encode('saved in the browser');
      tab.channel.emit({
        'type': 'saved',
        'ok': true,
        'copy': false,
        'blob': 'blob:saved-1',
      });
    };
    late TomOfficeSaveOutcome outcome;
    await tab.settle(tester, c.save().then((o) => outcome = o));
    expect(outcome, TomOfficeSaveOutcome.saved);
    expect(await tab.text(), 'saved in the browser');
    expect(tab.serving.taken.single['blob'], 'blob:saved-1');
    expect(
      await tab.host.text(),
      'original',
      reason: "the host's own file is not touched",
    );
    await tab.close(tester);
  });

  testWidgets('ZO-WEB-3: ZetaOffice ending in use fails the tab with the '
      'reason, drops the unsaved state and offers the file', (tester) async {
    for (final (code, says) in [
      ('crashed', 'ZetaOffice stopped while showing report.docx'),
      ('aborted', 'ZetaOffice stopped while showing report.docx'),
      ('outOfMemory', 'ran out of memory on report.docx'),
    ]) {
      final tab = _Tab();
      await tab.pump(tester);
      await tab.open(tester);
      tab.channel.emit({'type': 'modified', 'value': true});
      await tester.pump();
      expect(tab.controller.isDirty, isTrue);
      tab.channel.emit({
        'type': 'error',
        'code': code,
        'message': 'RuntimeError: unreachable',
      });
      await tester.pump();
      expect(tab.controller.state, TomZetaOfficeState.failed, reason: code);
      expect(tab.controller.error, contains(says), reason: code);
      expect(tab.controller.isDirty, isFalse);
      await tester.pump();
      expect(find.text('Download report.docx'), findsOneWidget);
      await tester.tap(find.text('Download report.docx'));
      for (var i = 0; i < 10 && tab.downloads.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(tab.downloads.single.$1, 'report.docx', reason: code);
      await tab.close(tester);
    }
  });

  testWidgets('ZO-WEB-4: ZetaOffice that cannot be loaded or is not '
      'isolated fails the start with what to do; no download without a '
      'host that offers one', (tester) async {
    final tab = _Tab(download: false);
    await tab.pump(tester);
    await tab.settle(tester, tab.controller.download());
    tab.channel.emit({
      'type': 'error',
      'code': 'notIsolated',
      'message': 'crossOriginIsolated is false',
    });
    await tester.pump();
    expect(tab.controller.state, TomZetaOfficeState.failed);
    expect(tab.controller.error, contains('Cross-Origin-Embedder-Policy'));
    await tester.pump();
    expect(tab.controller.offersDownload, isFalse);
    expect(find.textContaining('Download report.docx'), findsNothing);
    expect(await tab.controller.downloadFile(), isFalse);
    await tab.close(tester);

    final second = _Tab();
    await second.pump(tester);
    await second.settle(tester, second.controller.download());
    second.channel.emit({
      'type': 'error',
      'code': 'scriptFailed',
      'message': 'soffice.js did not load',
    });
    await tester.pump();
    expect(second.controller.error, contains('could not be loaded from'));
    await tester.pump();
    expect(find.text('Download report.docx'), findsOneWidget);
    await second.close(tester);
  });
}
