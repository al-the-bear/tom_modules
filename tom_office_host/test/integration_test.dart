// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The helper against a real LibreOffice: `dart run bin/tom_office_host.dart`
/// serving protocol 1. Tagged `libreoffice`; skipped where LibreOffice or the
/// sample set is missing.
///
/// - `TOM_LIBREOFFICE_PROGRAM`: the program folder (default: where TDF's
///   installer puts it — `/Applications/LibreOffice.app/Contents/Frameworks`,
///   the newest `/opt/libreoffice*/program`, `C:\Program Files\LibreOffice\program`).
/// - `TOM_OFFICE_SAMPLES`: the sample set's `files/` (default: the tom_forge
///   quest's `office_and_pdf_integration_prototype/samples/files`).
@Tags(['libreoffice'])
@Timeout(Duration(minutes: 5))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_office_protocol/tom_office_protocol.dart';

final _program =
    Platform.environment['TOM_LIBREOFFICE_PROGRAM'] ?? _defaultProgram();

String _defaultProgram() {
  if (Platform.isWindows) return r'C:\Program Files\LibreOffice\program';
  if (Platform.isLinux) {
    final opt = Directory('/opt').existsSync()
        ? (Directory('/opt')
              .listSync()
              .whereType<Directory>()
              .map((d) => '${d.path}/program')
              .where((p) => p.contains('libreoffice'))
              .where((p) => File('$p/libmergedlo.so').existsSync())
              .toList()
            ..sort())
        : const <String>[];
    return opt.isNotEmpty ? opt.last : '/usr/lib/libreoffice/program';
  }
  return '/Applications/LibreOffice.app/Contents/Frameworks';
}

final _samples =
    Platform.environment['TOM_OFFICE_SAMPLES'] ??
    '${Directory.current.path}/../../../_ai/quests/tom_forge/ideas/'
        'office_and_pdf_integration_prototype/samples/files';

String? get _skip {
  if (![
    'libmergedlo.dylib',
    'libmergedlo.so',
    'mergedlo.dll',
  ].any((f) => File('$_program${Platform.pathSeparator}$f').existsSync())) {
    return 'LibreOffice is not installed at $_program';
  }
  if (!File('$_samples/letter.docx').existsSync()) {
    return 'the sample set is not at $_samples';
  }
  return null;
}

const _codec = OfficeProtocolCodec();

/// One helper process and what it sent.
class Helper {
  Helper._(this.process, this.profile) {
    process.stdout.listen((chunk) {
      for (final m in reader.add(chunk)) {
        received.add(m);
        _arrived.add(m);
      }
    });
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(log.add);
  }

  static Future<Helper> start(Directory scratch) async {
    final profile = scratch.createTempSync('profile-');
    final process = await Process.start(Platform.resolvedExecutable, [
      'run',
      'bin/tom_office_host.dart',
      '--program',
      _program,
      '--profile',
      profile.uri.toString(),
      '--protocol',
      '$kOfficeProtocolVersion',
    ]);
    return Helper._(process, profile);
  }

  final Process process;
  final Directory profile;
  final reader = OfficeFrameReader(_codec);
  final received = <OfficeMessage>[];
  final _arrived = StreamController<OfficeMessage>.broadcast(sync: true);
  final log = <String>[];
  var _ids = 100;

  int get nextId => _ids++;

  void send(OfficeHelperCommand m) => process.stdin.add(_codec.encode(m));

  Future<T> next<T extends OfficeMessage>({
    bool Function(T m)? where,
    Duration timeout = const Duration(seconds: 60),
  }) {
    bool ok(OfficeMessage m) => m is T && (where == null || where(m));
    final seen = received.where(ok);
    if (seen.isNotEmpty) {
      final m = seen.first;
      received.remove(m);
      return Future.value(m as T);
    }
    return _arrived.stream
        .firstWhere(ok)
        .then((m) {
          received.remove(m);
          return m as T;
        })
        .timeout(
          timeout,
          onTimeout: () => throw TimeoutException(
            'no ${T.toString()} in $timeout; stderr:\n${log.join('\n')}',
          ),
        );
  }

  Future<OfficeOpened> open(String path) async {
    final hello = await next<OfficeHello>(timeout: const Duration(minutes: 2));
    OfficeProtocolCodec.checkHello(hello);
    send(OfficeOpen(path: path, language: 'en-US'));
    return next<OfficeOpened>();
  }

  Future<OfficeTile> tile() async {
    final id = nextId;
    send(
      OfficeRenderTile(
        id: id,
        part: 0,
        x: 0,
        y: 0,
        w: 7680,
        h: 7680,
        pxW: 512,
        pxH: 512,
      ),
    );
    return next<OfficeTile>(where: (t) => t.id == id);
  }

  /// Types [text] and waits until LibreOffice reports the document
  /// modified. (`INVALIDATE_TILES` does not follow edits: first spike,
  /// item 4.)
  Future<void> typeText(String text) async {
    received.removeWhere((m) => m is OfficeCallback);
    for (final rune in text.runes) {
      send(
        OfficeKey(type: OfficeKeyEventType.down, charCode: rune, keyCode: 0),
      );
      send(OfficeKey(type: OfficeKeyEventType.up, charCode: rune, keyCode: 0));
    }
    await next<OfficeCallback>(
      where: (c) => c.payload == '.uno:ModifiedStatus=true',
    );
  }

  Future<OfficeSaved> save(
    String target, {
    String format = '',
    bool keepPassword = true,
    bool takeOwnership = true,
  }) async {
    final id = nextId;
    send(
      OfficeSave(
        id: id,
        targetPath: target,
        format: format,
        keepPassword: keepPassword,
        takeOwnership: takeOwnership,
      ),
    );
    return next<OfficeSaved>(where: (s) => s.id == id);
  }

  Future<int> close() async {
    send(const OfficeClose());
    await next<OfficeClosed>();
    return process.exitCode.timeout(const Duration(seconds: 30));
  }
}

/// The share of pixels that differ from the tile's most common one.
double _ink(List<int> px) {
  final counts = <int, int>{};
  for (var i = 0; i + 3 < px.length; i += 4) {
    final v = px[i] | px[i + 1] << 8 | px[i + 2] << 16;
    counts[v] = (counts[v] ?? 0) + 1;
  }
  final n = px.length ~/ 4;
  final top = counts.values.fold(0, (a, b) => a > b ? a : b);
  return n == 0 ? 0 : (n - top) / n;
}

int _diff(List<int> a, List<int> b) {
  var d = 0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) d++;
  }
  return d;
}

/// The text of a DOCX's body (`unzip -p`).
String _docxText(String path) =>
    Process.runSync('unzip', ['-p', path, 'word/document.xml']).stdout
        as String;

/// Whether [path] is an OLE compound file (an encrypted OOXML document).
bool _encrypted(String path) {
  final head = File(path).openSync()..setPositionSync(0);
  final bytes = head.readSync(4);
  head.closeSync();
  return bytes.length == 4 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0;
}

void main() {
  late Directory scratch;
  final helpers = <Helper>[];

  setUp(() {
    // On Windows the profile lies under the system's temporary folder:
    // inside this package's .dart_tool its path is so deep that
    // LibreOffice's profile files pass MAX_PATH, and lok_init_2 never
    // returns.
    final base = Platform.isWindows
        ? Directory.systemTemp
        : (Directory('.dart_tool/test_scratch').absolute
            ..createSync(recursive: true));
    scratch = base.createTempSync('integration-');
  });

  tearDown(() async {
    for (final h in helpers) {
      if (Platform.isWindows) {
        // `dart run` starts the helper as a child VM, which killing the
        // parent leaves running (holding the profile and the hook's DLL).
        Process.runSync('taskkill', ['/T', '/F', '/PID', '${h.process.pid}']);
      } else {
        h.process.kill(ProcessSignal.sigkill);
      }
    }
    helpers.clear();
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  });

  Future<Helper> start() async {
    final h = await Helper.start(scratch);
    helpers.add(h);
    return h;
  }

  String copy(String name) =>
      File('$_samples/$name').copySync('${scratch.path}/$name').path;

  test(
    'OFFICE-HOST-LO-1: a DOCX opens, renders, takes typing and saves',
    () async {
      final h = await start();
      final path = copy('letter.docx');
      final opened = await h.open(path);
      expect(opened.docType, OfficeDocType.text);
      expect(opened.readOnly, isFalse);
      expect(opened.width, greaterThan(0));

      final before = await h.tile();
      expect(before.pixels.length, 512 * 512 * 4);
      expect(_ink(before.pixels), greaterThan(0.005), reason: 'a blank tile');

      await h.typeText('TOMHOSTTYPED ');
      final after = await h.tile();
      expect(_diff(before.pixels, after.pixels), greaterThan(0));

      final target = '${scratch.path}/.letter.docx.tom-save-1';
      h.received.removeWhere((m) => m is OfficeCallback);
      final saved = await h.save(target);
      expect(saved.ok, isTrue, reason: '${saved.error}');
      expect(_docxText(target), contains('TOMHOSTTYPED'));
      await h.next<OfficeCallback>(
        where: (c) => c.payload == '.uno:ModifiedStatus=false',
      );

      h.send(OfficePing(id: 7));
      expect((await h.next<OfficePong>()).id, 7);
      expect(await h.close(), 0);
      if (Platform.isWindows) {
        // LibreOffice holds files in the profile until the process is gone:
        // the starter (TomOfficeProcessLauncher) removes it after the exit.
        h.profile.deleteSync(recursive: true);
      } else {
        expect(h.profile.existsSync(), isFalse, reason: 'profile not deleted');
      }
    },
    skip: _skip,
  );

  test('OFFICE-HOST-LO-6: a copy (takeOwnership false) holds the edits and '
      'leaves the document modified', () async {
    final h = await start();
    await h.open(copy('letter.docx'));
    await h.typeText('TOMHOSTCOPY ');
    final recovery = '${scratch.path}/recovery/letter.docx';
    Directory('${scratch.path}/recovery').createSync();
    h.received.removeWhere((m) => m is OfficeCallback);
    final saved = await h.save(recovery, takeOwnership: false);
    expect(saved.ok, isTrue, reason: '${saved.error}');
    expect(_docxText(recovery), contains('TOMHOSTCOPY'));
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(
      h.received.whereType<OfficeCallback>().where(
        (c) => c.payload == '.uno:ModifiedStatus=false',
      ),
      isEmpty,
      reason: 'the copy took the document over',
    );
    expect(await h.close(), 0);
  }, skip: _skip);

  test('OFFICE-HOST-LO-2: a dialog opens as a window that paints, takes '
      'input and closes', () async {
    final h = await start();
    await h.open(copy('sheet.xlsx'));
    h.send(OfficeUno(id: h.nextId, command: '.uno:FormatCellDialog', args: ''));
    final w = await h.next<OfficeWindowOpened>(
      where: (w) => w.kind == 'dialog',
    );
    expect(w.width, greaterThan(100));
    expect(w.height, greaterThan(100));

    // The loop stays free while LibreOffice runs the dialog.
    h.send(OfficePing(id: 8));
    await h.next<OfficePong>();

    // On Windows LibreOffice shows the dialog itself (LibreOfficeKit paints
    // no window there): reported native, and closed like any other.
    expect(w.native, Platform.isWindows);
    if (w.native) {
      h.send(OfficeWindowClose(windowId: w.windowId));
      await h.next<OfficeWindowChanged>(
        where: (c) => c.windowId == w.windowId && c.action == 'close',
      );
      expect(await h.close(), 0);
      return;
    }

    // Painted until it shows (a dialog may still be laid out when it opens).
    late OfficeWindowPixels px;
    for (var attempt = 0; attempt < 20; attempt++) {
      final id = h.nextId;
      h.send(
        OfficePaintWindow(
          id: id,
          windowId: w.windowId,
          x: 0,
          y: 0,
          w: w.width,
          h: w.height,
        ),
      );
      px = await h.next<OfficeWindowPixels>(where: (p) => p.id == id);
      if (_ink(px.pixels) > 0.01) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(px.pixels.length, w.width * w.height * 4);
    expect(_ink(px.pixels), greaterThan(0.01), reason: 'a blank dialog');

    h.send(
      OfficeWindowKey(
        windowId: w.windowId,
        type: OfficeKeyEventType.down,
        charCode: 0,
        keyCode: 1282, // KEY_TAB
      ),
    );
    h.send(
      OfficeWindowKey(
        windowId: w.windowId,
        type: OfficeKeyEventType.up,
        charCode: 0,
        keyCode: 1282,
      ),
    );
    h.send(OfficeWindowClose(windowId: w.windowId));
    await h.next<OfficeWindowChanged>(
      where: (c) => c.windowId == w.windowId && c.action == 'close',
    );
    expect(await h.close(), 0);
  }, skip: _skip);

  test('OFFICE-HOST-LO-3: a password-protected DOCX asks, refuses a wrong '
      'password, opens with the right one and stays encrypted on save; '
      'keepPassword false writes it unencrypted', () async {
    // Make the protected copy with LibreOffice's own Save As.
    final maker = await start();
    await maker.open(copy('letter.docx'));
    final protected = '${scratch.path}/protected.docx';
    maker.send(
      OfficeUno(
        id: maker.nextId,
        command: '.uno:SaveAs',
        args: jsonEncode({
          'URL': {'type': 'string', 'value': Uri.file(protected).toString()},
          'FilterName': {'type': 'string', 'value': 'MS Word 2007 XML'},
          'Password': {'type': 'string', 'value': 'tomsecret'},
        }),
      ),
    );
    await maker.next<OfficeCallback>(
      where: (c) =>
          c.type == 'UNO_COMMAND_RESULT' && c.payload.contains('.uno:SaveAs'),
    );
    expect(await maker.close(), 0);
    expect(_encrypted(protected), isTrue, reason: 'the copy is not encrypted');

    final h = await start();
    await h.next<OfficeHello>(timeout: const Duration(minutes: 2));
    h.send(OfficeOpen(path: protected, language: 'en-US'));
    expect((await h.next<OfficePasswordNeeded>()).toModify, isFalse);
    h.send(const OfficePassword(password: 'wrong'));
    expect((await h.next<OfficePasswordNeeded>()).toModify, isFalse);
    h.send(const OfficePassword(password: 'tomsecret'));
    expect((await h.next<OfficeOpened>()).docType, OfficeDocType.text);

    await h.typeText('ENCRYPTEDEDIT ');
    final target = '${scratch.path}/.protected.docx.tom-save-1';
    final saved = await h.save(target);
    expect(saved.ok, isTrue, reason: '${saved.error}');
    expect(_encrypted(target), isTrue, reason: 'the save dropped encryption');
    // The unencrypted copy the user may choose instead.
    final plain = '${scratch.path}/.protected.docx.tom-save-2';
    final copied = await h.save(plain, keepPassword: false);
    expect(copied.ok, isTrue, reason: '${copied.error}');
    expect(_encrypted(plain), isFalse, reason: 'the copy is still encrypted');
    // The editor's recovery copy: .uno:SaveACopy keeps the password.
    await h.typeText('RECOVERYEDIT ');
    final recovery = '${scratch.path}/recovery.docx';
    h.received.removeWhere((m) => m is OfficeCallback);
    final kept = await h.save(recovery, takeOwnership: false);
    expect(kept.ok, isTrue, reason: '${kept.error}');
    expect(_encrypted(recovery), isTrue, reason: 'the copy lost encryption');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(
      h.received.whereType<OfficeCallback>().where(
        (c) => c.payload == '.uno:ModifiedStatus=false',
      ),
      isEmpty,
      reason: 'the copy took the document over',
    );
    expect(h.log.join('\n'), isNot(contains('tomsecret')));
    expect(await h.close(), 0);
  }, skip: _skip);

  test('OFFICE-HOST-LO-4: a CSV file opens with its filter options and saves '
      'with others', () async {
    final csv = File('${scratch.path}/data.csv')
      ..writeAsStringSync('name;amount\nAnna;1,5\nBob;2\n');
    final h = await Helper.start(scratch);
    final hello = await h.next<OfficeHello>(
      timeout: const Duration(minutes: 2),
    );
    OfficeProtocolCodec.checkHello(hello);
    h.send(
      OfficeOpen(
        path: csv.path,
        language: 'en-US',
        filterOptions: '59,34,76,1',
      ),
    );
    final opened = await h.next<OfficeOpened>();
    expect(opened.docType, OfficeDocType.spreadsheet);
    final target = '${scratch.path}/.data.csv.tom-save-1';
    final id = h.nextId;
    h.send(
      OfficeSave(
        id: id,
        targetPath: target,
        format: 'csv',
        filterOptions: '44,34,76,1,,0,false',
      ),
    );
    final saved = await h.next<OfficeSaved>(where: (s) => s.id == id);
    expect(saved.ok, isTrue, reason: '${saved.error}');
    expect(
      // LibreOffice ends CSV lines with the platform's line end.
      File(target).readAsStringSync().replaceAll('\r\n', '\n'),
      'name,amount\nAnna,"1,5"\nBob,2\n',
      reason: 'the semicolons were read as separators, the commas written',
    );
    expect(await h.close(), 0);
  }, skip: _skip);

  /// Waits [pause], then for a ping's answer, so that what LibreOffice did
  /// after the commands sent before has arrived.
  Future<void> settle(
    Helper h, {
    Duration pause = const Duration(seconds: 2),
  }) async {
    await Future<void>.delayed(pause);
    final id = h.nextId;
    h.send(OfficePing(id: id));
    await h.next<OfficePong>(where: (p) => p.id == id);
  }

  /// Saves to a scratch file (LibreOffice reports the document unmodified
  /// then), runs [act] and answers whether LibreOffice reported it modified.
  var resets = 0;
  Future<bool> modifies(Helper h, void Function() act) async {
    final reset = await h.save('${scratch.path}/reset-${resets++}.fodt');
    expect(reset.ok, isTrue, reason: '${reset.error}');
    await settle(h, pause: const Duration(milliseconds: 500));
    h.received.removeWhere((m) => m is OfficeCallback);
    act();
    await settle(h, pause: const Duration(seconds: 3));
    return h.received.whereType<OfficeCallback>().any(
      (c) => c.payload == '.uno:ModifiedStatus=true',
    );
  }

  test('OFFICE-HOST-LO-5: viewReadOnly makes LibreOffice refuse typed text '
      'and editing comes back with false; a click on a check-box content '
      'control still toggles it (what setViewReadOnly does not cover in '
      '26.8.3.1, _agent_guidelines/build.md)', () async {
    // A text document whose first character is a check-box content control.
    final path = '${scratch.path}/checkbox.fodt';
    File(path).writeAsStringSync(
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<office:document '
      'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
      'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
      'xmlns:loext="urn:org:documentfoundation:names:experimental:office:'
      'xmlns:loext:1.0" office:version="1.3" '
      'office:mimetype="application/vnd.oasis.opendocument.text">'
      '<office:body><office:text><text:p><loext:content-control '
      'loext:checkbox="true" loext:checked="false" '
      'loext:checked-state="\u2612" loext:unchecked-state="\u2610">\u2610'
      '</loext:content-control> Accept</text:p><text:p>Body text.</text:p>'
      '</office:text></office:body></office:document>',
    );
    void type(Helper h) {
      for (final type in OfficeKeyEventType.values) {
        h.send(OfficeKey(type: type, charCode: 0x58, keyCode: 0));
      }
    }

    // The check box's middle: the text area starts at 1418 twips (2.5 cm
    // margins) and the box is about 215 × 275 twips.
    void clickBox(Helper h) {
      for (final type in [OfficeMouseEventType.down, OfficeMouseEventType.up]) {
        h.send(OfficeMouse(type: type, x: 1518, y: 1556));
      }
    }

    final h = await start();
    await h.open(path);
    await settle(h);
    h.send(const OfficeViewReadOnly(readOnly: true));
    expect(await modifies(h, () => type(h)), isFalse, reason: 'typed text');
    expect(h.received.whereType<OfficeError>(), isEmpty);
    expect(
      await modifies(h, () => clickBox(h)),
      isTrue,
      reason:
          'LibreOffice now refuses the click on a read-only view: update '
          'build.md and Forge\'s ui_authorization.md',
    );
    h.send(const OfficeViewReadOnly(readOnly: false));
    // Out of the check box (its text takes no typing): Ctrl+End.
    for (final type in OfficeKeyEventType.values) {
      h.send(OfficeKey(type: type, charCode: 0, keyCode: 1029 | 0x2000));
    }
    expect(await modifies(h, () => type(h)), isTrue, reason: 'editable again');
    expect(await h.close(), 0);
  }, skip: _skip);
}
