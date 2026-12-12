// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The editor against the real helper from the binaries layer
/// (`$TOM_BINARY_PATH/<platform>/tom_office_host`) and the installed
/// LibreOffice. Tagged `libreoffice`; skipped where either or the sample set
/// is missing.
///
/// `TOM_OFFICE_SAMPLES`: the sample set's `files/` (default: the tom_forge
/// quest's `office_and_pdf_integration_prototype/samples/files`).
@Tags(['libreoffice'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_office_editor/io.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_office_protocol/tom_office_protocol.dart';

final _samples =
    Platform.environment['TOM_OFFICE_SAMPLES'] ??
    p.normalize(
      '${Directory.current.path}/../../../_ai/quests/tom_forge/ideas/'
      'office_and_pdf_integration_prototype/samples/files',
    );

class _Host implements TomOfficeEditorHost {
  _Host(this.filePath, this.helper);

  @override
  final String filePath;

  @override
  String get name => p.basename(filePath);

  @override
  final TomBinaryFiles files = TomBinaryFileAccess();

  @override
  final TomOfficeHelperLauncher helper;

  final notices = <String>[];

  @override
  void notice(BuildContext context, String message, {required String kind}) =>
      notices.add('$kind: $message');

  @override
  void openLink(String url) {}

  @override
  void historyChanged() {}

  @override
  Future<String?> pickImage() async => null;
}

/// A launcher that keeps the channels it starts, so a test can kill one.
class _Recording implements TomOfficeHelperLauncher {
  _Recording(this.inner);

  final TomOfficeHelperLauncher inner;
  final channels = <TomOfficeHelperChannel>[];

  @override
  LibreOfficeInstallation get installation => inner.installation;

  @override
  Future<TomOfficeHelperChannel> start({required String documentPath}) async {
    final channel = await inner.start(documentPath: documentPath);
    channels.add(channel);
    return channel;
  }
}

class _Passwords implements TomOfficePasswords {
  _Passwords(this.password);

  final String password;
  final results = <bool>[];

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => password;

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) => results.add(fitted);
}

/// Whether the file at [path] is an encrypted (OLE compound) document.
bool _encrypted(String path) {
  final bytes = File(path).readAsBytesSync();
  return bytes.length > 4 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0;
}

/// Calc and Impress documents and `.uno:SaveAs` do not return on Windows
/// yet (LibreOfficeKit's thread model there).
const _windowsGap =
    'Calc/Impress loads and .uno:SaveAs hang on Windows '
    '(tom_forge todo officewin1_allb-calc-impress-load-hang-windows)';

/// Waits (in real time) until [done] holds.
Future<void> _until(
  bool Function() done,
  String what, {
  int seconds = 90,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('no $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// What the saved file holds, from its XML parts.
String _contents(String path) {
  final ext = p.extension(path);
  final part = switch (ext) {
    '.docx' => 'word/document.xml',
    '.xlsx' => 'xl/sharedStrings.xml',
    '.pptx' => 'ppt/slides/slide1.xml',
    _ => throw ArgumentError(ext),
  };
  return Process.runSync('unzip', ['-p', path, part]).stdout as String;
}

void main() {
  final helper = TomOfficeProcessLauncher.findHelper();
  late LibreOfficeInstallation installation;
  late Directory scratch;

  setUpAll(() async {
    installation = await TomLibreOfficeDetector(useSpotlight: false).detect();
  });

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('office-editor-it-');
  });

  tearDown(() {
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  });

  String? skip() {
    if (helper == null) return 'no tom_office_host in \$TOM_BINARY_PATH';
    if (!File('$_samples/report.docx').existsSync()) {
      return 'the sample set is not at $_samples';
    }
    return null;
  }

  for (final (sample, marker) in [
    ('letter.docx', 'OEDOCX'),
    ('sheet.xlsx', 'OEXLSX'),
    ('deck.pptx', 'OEPPTX'),
  ]) {
    testWidgets('OE-IT-${p.extension(sample).substring(1).toUpperCase()}: '
        '$sample opens, renders, takes typing, saves and reopens', (
      tester,
    ) async {
      final reason = skip();
      if (reason != null) {
        markTestSkipped(reason);
        return;
      }
      if (!installation.isUsable) {
        markTestSkipped('LibreOffice: $installation');
        return;
      }
      if (Platform.isWindows && p.extension(sample) != '.docx') {
        markTestSkipped(_windowsGap);
        return;
      }
      await tester.runAsync(() async {
        final path = File(
          '$_samples/$sample',
        ).copySync(p.join(scratch.path, sample)).path;
        final launcher = TomOfficeProcessLauncher(
          installation: installation,
          helperExecutable: helper!,
          workRoot: p.join(scratch.path, 'office-host'),
        );
        final host = _Host(path, launcher);
        final c = TomOfficeEditorController(host: host);
        await c.open();
        await _until(
          () => c.state == TomOfficeEditorState.open,
          'open (${c.state} ${c.error})',
          seconds: 120,
        );
        // The first tiles.
        final visible = {
          for (var col = 0; col < 3; col++)
            for (var row = 0; row < 3; row++)
              TileKey(c.tilePart, 100, col, row),
        };
        c.showTiles(visible, zoom: 100, devicePixelRatio: 1);
        await _until(
          () => visible.every((k) => c.tiles.peek(k) != null),
          'tiles',
        );
        // Into editable text.
        switch (c.docType) {
          case OfficeDocType.spreadsheet:
            c.mouse(OfficeMouseEventType.down, 500, 4500);
            c.mouse(OfficeMouseEventType.up, 500, 4500);
          case OfficeDocType.presentation:
            c.key(VclKey.tab); // the first shape
            c.key(VclKey.enter); // its text
          default:
            break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        c.typeText('$marker ');
        if (c.docType == OfficeDocType.spreadsheet) c.key(VclKey.enter);
        if (c.docType == OfficeDocType.presentation) c.key(VclKey.escape);
        await _until(() => c.isDirty, 'ModifiedStatus=true');
        // The visible tiles were asked for again after the input.
        await _until(
          () => visible.every((k) => !(c.tiles.peek(k)?.stale ?? true)),
          'repainted tiles',
        );
        expect(await c.save(), TomOfficeSaveOutcome.saved);
        expect(c.isDirty, isFalse);
        expect(_contents(path), contains(marker));
        expect(
          scratch.listSync().map((e) => p.basename(e.path)),
          isNot(contains(startsWith('.$sample.tom-save'))),
        );
        await c.close();
        // Reopened: the saved file loads.
        final again = TomOfficeEditorController(host: host);
        await again.open();
        await _until(
          () => again.state == TomOfficeEditorState.open,
          'reopen (${again.state} ${again.error})',
          seconds: 120,
        );
        expect(again.isReadOnly, isFalse);
        await again.close();
        expect(host.notices, isEmpty);
        c.dispose();
        again.dispose();
      });
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets('OE-IT-IME: text committed by the input method is inserted', (
    tester,
  ) async {
    final reason = skip();
    if (reason != null) {
      markTestSkipped(reason);
      return;
    }
    if (!installation.isUsable) {
      markTestSkipped('LibreOffice: $installation');
      return;
    }
    await tester.runAsync(() async {
      final path = File(
        '$_samples/letter.docx',
      ).copySync(p.join(scratch.path, 'letter.docx')).path;
      final host = _Host(
        path,
        TomOfficeProcessLauncher(
          installation: installation,
          helperExecutable: helper!,
          workRoot: p.join(scratch.path, 'office-host'),
        ),
      );
      final c = TomOfficeEditorController(host: host);
      await c.open();
      await _until(() => c.state == TomOfficeEditorState.open, 'open');
      c.key(VclKey.home | VclKey.mod1);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      // A plain commit, and a composition committed.
      c.commitText('OEIMEPLAIN ');
      c.compose('OEIME');
      c.commitText('OEIMECOMPOSED ');
      await _until(() => c.isDirty, 'ModifiedStatus=true');
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      final body = _contents(path);
      expect(body, contains('OEIMEPLAIN'));
      expect(body, contains('OEIMECOMPOSED'));
      await c.close();
      c.dispose();
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  /// The launcher of a helper against the installed LibreOffice.
  TomOfficeProcessLauncher launcher() => TomOfficeProcessLauncher(
    installation: installation,
    helperExecutable: helper!,
    workRoot: p.join(scratch.path, 'office-host'),
  );

  String? skipAll() {
    final reason = skip();
    if (reason != null) return reason;
    if (!installation.isUsable) return 'LibreOffice: $installation';
    return null;
  }

  Future<void> typeInto(TomOfficeEditorController c, String marker) async {
    c.key(VclKey.home | VclKey.mod1);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    c.typeText('$marker ');
    await _until(() => c.isDirty, 'ModifiedStatus=true');
  }

  testWidgets('OE-IT-STORE: a DOCX in an in-memory file system (no local '
      'path) opens from a working copy, takes typing and is saved back '
      'through the file system', (tester) async {
    final reason = skipAll();
    if (reason != null) {
      markTestSkipped(reason);
      return;
    }
    await tester.runAsync(() async {
      final fs = TomMemoryFileSystem(root: Uri.parse('memory:/'));
      final uri = fs.uriOf('letter.docx');
      await fs.write(uri, File('$_samples/letter.docx').readAsBytesSync());
      final device = TomOfficeDeviceFolder(p.join(scratch.path, 'device'));
      final host = _Host('letter.docx', launcher());
      final c = TomOfficeEditorController(
        host: host,
        storage: TomOfficeStorage(fileSystem: fs, uri: uri),
        deviceFiles: device,
      );
      await c.open();
      await _until(
        () => c.state == TomOfficeEditorState.open,
        'open (${c.state} ${c.error})',
        seconds: 120,
      );
      expect(c.usesWorkingCopy, isTrue);
      await typeInto(c, 'OESTORE');
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      final saved = p.join(scratch.path, 'saved.docx');
      File(saved).writeAsBytesSync((await fs.read(uri)).bytes);
      expect(_contents(saved), contains('OESTORE'));
      expect(c.revision, (await fs.read(uri)).revision);
      await c.close();
      expect(
        Directory(p.join(scratch.path, 'device')).existsSync() &&
            Directory(p.join(scratch.path, 'device')).listSync().isNotEmpty,
        isFalse,
        reason: 'the working copy is removed',
      );
      c.dispose();
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('OE-IT-RECOVER: a killed helper leaves the recovery copy, '
      'which is offered, restored and saved', (tester) async {
    final reason = skipAll();
    if (reason != null) {
      markTestSkipped(reason);
      return;
    }
    await tester.runAsync(() async {
      final path = File(
        '$_samples/letter.docx',
      ).copySync(p.join(scratch.path, 'letter.docx')).path;
      final recording = _Recording(launcher());
      final host = _Host(path, recording);
      final device = TomOfficeDeviceFolder(p.join(scratch.path, 'device'));
      final c = TomOfficeEditorController(host: host, deviceFiles: device);
      await c.open();
      await _until(
        () => c.state == TomOfficeEditorState.open,
        'open (${c.state} ${c.error})',
        seconds: 120,
      );
      await typeInto(c, 'OERECOVER');
      expect(await c.writeRecovery(), isTrue);
      expect(c.isDirty, isTrue, reason: 'the copy left the document modified');
      final copy = (await device.recoveryCopy(c.documentId))!;
      expect(_contents(copy.path), contains('OERECOVER'));
      expect(_contents(path), isNot(contains('OERECOVER')));

      recording.channels.last.kill();
      await _until(
        () => c.state == TomOfficeEditorState.stopped && c.recovery != null,
        'the recovery offer (${c.state})',
      );
      await c.restoreRecovery();
      await _until(
        () => c.state == TomOfficeEditorState.open,
        'restored (${c.state} ${c.error})',
        seconds: 120,
      );
      expect(c.isDirty, isTrue);
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      expect(_contents(path), contains('OERECOVER'));
      expect(await device.recoveryCopy(c.documentId), isNull);
      await c.close();
      c.dispose();
    });
  }, timeout: const Timeout(Duration(minutes: 4)));

  testWidgets('OE-IT-PASSWORD: a password the host supplies opens a '
      'protected DOCX without asking', (tester) async {
    final reason = skipAll();
    if (reason != null) {
      markTestSkipped(reason);
      return;
    }
    if (Platform.isWindows) {
      markTestSkipped(_windowsGap);
      return;
    }
    await tester.runAsync(() async {
      // Make the protected sample with LibreOffice's own Save As.
      final source = File(
        '$_samples/letter.docx',
      ).copySync(p.join(scratch.path, 'letter.docx')).path;
      final protected = p.join(scratch.path, 'protected.docx');
      final maker = await launcher().start(documentPath: source);
      final events = StreamIterator(maker.events);
      Future<T> next<T extends OfficeHelperEvent>([
        bool Function(T)? where,
      ]) async {
        while (await events.moveNext().timeout(const Duration(minutes: 2))) {
          final e = events.current;
          if (e is T && (where == null || where(e))) return e;
        }
        throw StateError('the helper ended');
      }

      await next<OfficeHello>();
      maker.send(OfficeOpen(path: source, language: 'en-US'));
      await next<OfficeOpened>();
      maker.send(
        OfficeUno(
          id: 1,
          command: '.uno:SaveAs',
          args: jsonEncode({
            'URL': {'type': 'string', 'value': Uri.file(protected).toString()},
            'FilterName': {'type': 'string', 'value': 'MS Word 2007 XML'},
            'Password': {'type': 'string', 'value': 'tomsecret'},
          }),
        ),
      );
      await next<OfficeCallback>(
        (c) =>
            c.type == 'UNO_COMMAND_RESULT' && c.payload.contains('.uno:SaveAs'),
      );
      await maker.close();
      expect(_encrypted(protected), isTrue);

      final passwords = _Passwords('tomsecret');
      final host = _Host(protected, launcher());
      final c = TomOfficeEditorController(host: host, passwords: passwords);
      await c.open();
      await _until(
        () =>
            c.state == TomOfficeEditorState.open ||
            c.state == TomOfficeEditorState.password ||
            c.state == TomOfficeEditorState.failed,
        'open (${c.state} ${c.error})',
        seconds: 120,
      );
      expect(c.state, TomOfficeEditorState.open);
      expect(passwords.results, [true]);
      expect(c.isPasswordProtected, isTrue);
      await c.close();
      c.dispose();
    });
  }, timeout: const Timeout(Duration(minutes: 4)));
}
