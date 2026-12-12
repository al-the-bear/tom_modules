// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The device folder of working and recovery copies, on the real file
/// system, and the storage of a local file system's file.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tom_file_system/io.dart';
import 'package:tom_office_editor/io.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  late Directory temp;
  late TomOfficeDeviceFolder folder;
  const doc = 'memory:/shared/report.docx';

  setUp(() {
    temp = Directory.systemTemp.createTempSync('tom_office_device_');
    folder = TomOfficeDeviceFolder(temp.path);
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test('OE-DEVICE-1: the working copy and save targets live in the '
      'document\'s folder and go with removeWorkingCopy', () async {
    final working = await folder.writeWorkingCopy(
      doc,
      'report.docx',
      _bytes('original'),
    );
    expect(p.basename(working), 'report.docx');
    expect(File(working).readAsStringSync(), 'original');
    final again = await folder.writeWorkingCopy(
      doc,
      'report.docx',
      _bytes('theirs'),
    );
    expect(again, working);
    expect(File(again).readAsStringSync(), 'theirs');

    final target = await folder.saveTarget(doc, 'report.docx');
    final second = await folder.saveTarget(doc, 'report.docx');
    expect(second, isNot(target));
    expect(p.basename(target), 'report.docx');
    File(target).writeAsStringSync('saved');
    expect(utf8.decode(await folder.readBytes(target)), 'saved');
    await folder.delete(target);
    expect(Directory(p.dirname(target)).existsSync(), isFalse);

    await folder.removeWorkingCopy(doc);
    expect(File(working).existsSync(), isFalse);
    expect(temp.listSync(), isEmpty, reason: 'an empty folder goes too');
  });

  test('OE-DEVICE-2: a recovery copy is staged, committed over the last one, '
      'found and removed', () async {
    expect(await folder.recoveryCopy(doc), isNull);
    var target = await folder.recoveryTarget(doc, 'report.docx');
    File(target).writeAsStringSync('first');
    expect(await folder.recoveryCopy(doc), isNull, reason: 'not committed yet');
    await folder.commitRecovery(doc);
    var copy = (await folder.recoveryCopy(doc))!;
    expect(File(copy.path).readAsStringSync(), 'first');

    target = await folder.recoveryTarget(doc, 'report.docx');
    File(target).writeAsStringSync('second');
    expect(File(copy.path).readAsStringSync(), 'first', reason: 'kept');
    await folder.commitRecovery(doc);
    copy = (await folder.recoveryCopy(doc))!;
    expect(File(copy.path).readAsStringSync(), 'second');

    // A new folder object (the next session) finds it.
    final next = TomOfficeDeviceFolder(temp.path);
    expect((await next.recoveryCopy(doc))!.path, copy.path);
    expect(await next.recoveryCopy('memory:/other.docx'), isNull);

    await next.removeRecovery(doc);
    expect(await next.recoveryCopy(doc), isNull);
    expect(temp.listSync(), isEmpty);
  });

  test('OE-DEVICE-3: each document has its own folder, its id recorded', () {
    final a = TomOfficeDeviceFolder.documentKey(doc);
    final b = TomOfficeDeviceFolder.documentKey('memory:/shared/other.docx');
    expect(a, hasLength(16));
    expect(a, isNot(b));
    expect(TomOfficeDeviceFolder.documentKey(doc), a);
  });

  test('OE-DEVICE-4: a local file system\'s file has its local path; '
      'another file system\'s has none', () {
    final local = TomLocalFileSystem(temp.path);
    final uri = local.uriOf('a.docx');
    final storage = tomDocumentStorageOf(local, uri)!;
    expect(storage.localPath, p.join(temp.path, 'a.docx'));
    expect(storage.needsWorkingCopy, isFalse);

    final memory = TomMemoryFileSystem();
    final other = tomDocumentStorageOf(memory, memory.uriOf('a.docx'))!;
    expect(other.localPath, isNull);
    expect(other.needsWorkingCopy, isTrue);
    expect(other.path, 'a.docx');
  });
}
