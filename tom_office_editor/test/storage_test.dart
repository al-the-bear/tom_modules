// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The storage hook (a file of an application's file system, a working copy
/// when it has no local path), the recovery copy, the host's password and
/// the untested-version notice, against the fake helper.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_office_editor/testing.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_office_protocol/tom_office_protocol.dart';

import 'support.dart';

/// A host whose document lives in its own in-memory file system, with no
/// local path; the fake helper's saves go to the fake device.
class _Setup {
  _Setup({
    String content = 'original',
    String? password,
    bool passwordToModify = false,
    String version = kLibreOfficeMinimumVersion,
  }) {
    fs = TomMemoryFileSystem(root: Uri.parse('memory:/'));
    host = TestHost(
      helper: FakeOfficeHelperLauncher(
        installation: LibreOfficeInstallation(
          state: LibreOfficeState.found,
          bundlePath: '/Applications/LibreOffice.app',
          version: version,
        ),
        channelFor: () => FakeOfficeHelperChannel(
          onSave: _save,
          password: password,
          passwordToModify: passwordToModify,
        ),
      ),
    );
    uri = fs.uriOf('shared/report.docx');
    storage = TomDocumentStorage(fileSystem: fs, uri: uri);
    _content = content;
  }

  late final TomMemoryFileSystem fs;
  late final TestHost host;
  late final Uri uri;
  late final TomDocumentStorage storage;
  final device = FakeOfficeDeviceFiles();
  late final String _content;

  /// What the fake helper writes on a save.
  String savedText = 'saved by LibreOffice';

  Future<void> seed() async {
    await fs.create(fs.uriOf('shared'), directory: true);
    await fs.writeText(uri, _content);
  }

  Future<bool> _save(OfficeSave save) async {
    device.write(save.targetPath, utf8.encode(savedText));
    return true;
  }

  Future<String> text() => fs.readText(uri);

  String deviceText(String path) => utf8.decode(device.files[path]!);
}

class _Passwords implements TomOfficePasswords {
  _Passwords(this.password);

  final String? password;
  final asked = <bool>[];
  final results = <(bool, bool)>[];

  @override
  Future<String?> passwordFor(String document, {required bool toModify}) async {
    asked.add(toModify);
    return password;
  }

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) => results.add((toModify, fitted));
}

/// A host that keeps passwords where the file belongs (webwork 07_woneb17),
/// or, with [offersAfterOpen], a password manager that offers after the open
/// (webwork wwtsm1).
class _Keeper extends _Passwords implements TomOfficePasswordKeeper {
  _Keeper(super.password, {this.place = _place, this.offersAfterOpen = false});

  static const _place = TomOfficePasswordPlace(
    headline: 'Budget',
    container: 'plans.webwork.kdbx',
  );

  final TomOfficePasswordPlace? place;
  final remembered = <(String, bool)>[];
  final never = <String>[];
  final saves = <String>[];

  @override
  final bool offersAfterOpen;

  @override
  TomOfficePasswordPlace? placeOf(String document) => place;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async => remembered.add((password, toModify));

  @override
  Future<void> neverFor(String document) async => never.add(document);

  @override
  Future<void> saved(String document) async => saves.add(document);
}

void _dirty(FakeOfficeHelperChannel channel) =>
    channel.callback('STATE_CHANGED', '.uno:ModifiedStatus=true');

void main() {
  setUp(TomOfficeEditorController.resetUntestedNotices);

  group('OFFICE-STORAGE the storage hook', () {
    testWidgets('OE-STORE-1: a file without a local path opens from a '
        'working copy, saves back through the file system with the revision '
        'read, and the working copy goes on close', (tester) async {
      final s = _Setup();
      await s.seed();
      final read = (await s.fs.read(s.uri)).revision;
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      expect(c.state, TomOfficeEditorState.open);
      expect(c.usesWorkingCopy, isTrue);
      expect(c.revision, read);
      final working = s.device.workingCopy(c.documentId)!;
      expect(s.deviceText(working), 'original');
      expect(s.host.helper.documents.single, working);
      final channel = s.host.helper.last;
      expect(channel.sentOf<OfficeOpen>().single.path, working);

      _dirty(channel);
      await tester.pump();
      final outcome = await c.save();
      await settle(tester);
      expect(outcome, TomOfficeSaveOutcome.saved);
      final save = channel.sentOf<OfficeSave>().single;
      expect(save.targetPath, startsWith('/device/'));
      expect(await s.text(), 'saved by LibreOffice');
      expect(c.revision, (await s.fs.read(s.uri)).revision);
      expect(c.isDirty, isFalse);
      expect((await s.fs.list(s.fs.uriOf('shared'))).map((e) => e.name), [
        'report.docx',
      ], reason: 'no temporary left in the file system');
      expect(
        s.device.files.keys.where((k) => k.contains('/save-')),
        isEmpty,
        reason: 'the save target is deleted',
      );

      await closeEditor(tester, c);
      expect(s.device.workingCopy(c.documentId), isNull);
    });

    testWidgets('OE-STORE-2: a write the file system refuses is a conflict; '
        'keep mine writes, take theirs reopens their file', (tester) async {
      final s = _Setup();
      await s.seed();
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      final channel = s.host.helper.last;
      _dirty(channel);
      await s.fs.writeText(s.uri, 'theirs');
      expect(await c.save(), TomOfficeSaveOutcome.conflict);
      await settle(tester);
      expect(c.conflict, isNotNull);
      expect(await s.text(), 'theirs', reason: 'nothing written over theirs');
      expect(find.byKey(const ValueKey('office-keep-mine')), findsOneWidget);
      expect(find.byKey(const ValueKey('office-take-theirs')), findsOneWidget);
      expect(await c.keepMine(), TomOfficeSaveOutcome.saved);
      expect(await s.text(), 'saved by LibreOffice');
      expect(c.conflict, isNull);

      // Their change again; this time theirs is taken.
      _dirty(channel);
      await s.fs.writeText(s.uri, 'theirs again');
      expect(await c.save(), TomOfficeSaveOutcome.conflict);
      await tester.tap(find.byKey(const ValueKey('office-take-theirs')));
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(s.host.helper.channels, hasLength(2));
      expect(s.deviceText(s.device.workingCopy(c.documentId)!), 'theirs again');
      expect(await s.text(), 'theirs again');
      expect((await s.fs.list(s.fs.uriOf('shared'))).map((e) => e.name), [
        'report.docx',
      ]);
      await closeEditor(tester, c);
    });

    testWidgets('OE-STORE-3: a file with a local path needs no copy: the '
        'helper opens the path and the host\'s save rules save it', (
      tester,
    ) async {
      final host = TestHost();
      final device = FakeOfficeDeviceFiles();
      final c = await openEditor(
        tester,
        host,
        storage: TomDocumentStorage(
          fileSystem: host.fs,
          uri: host.fs.uriOf('/docs/report.docx'),
          localPath: '/docs/report.docx',
        ),
        deviceFiles: device,
      );
      expect(c.usesWorkingCopy, isFalse);
      expect(host.helper.documents.single, '/docs/report.docx');
      expect(device.files, isEmpty);
      _dirty(host.helper.last);
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      expect(await host.text(), 'saved by LibreOffice');
      await closeEditor(tester, c);
    });

    testWidgets('OE-STORE-4: without device files a file without a local '
        'path does not open, and says why', (tester) async {
      final s = _Setup();
      await s.seed();
      final c = await openEditor(tester, s.host, storage: s.storage);
      expect(c.state, TomOfficeEditorState.failed);
      expect(c.error, contains('working copy'));
      expect(s.host.helper.channels, isEmpty);
      await closeEditor(tester, c);
    });
  });

  group('OFFICE-RECOVERY the recovery copy', () {
    testWidgets('OE-RECOVER-1: unsaved changes are written as a recovery '
        'copy without taking ownership; after a crash it is offered and '
        'restored, and a save writes it and removes it', (tester) async {
      final s = _Setup();
      await s.seed();
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      final channel = s.host.helper.last;
      expect(await c.writeRecovery(), isFalse, reason: 'nothing unsaved');
      _dirty(channel);
      await tester.pump();
      s.savedText = 'my unsaved changes';
      expect(await c.writeRecovery(), isTrue);
      final save = channel.sentOf<OfficeSave>().single;
      expect(save.takeOwnership, isFalse);
      final copy = (await s.device.recoveryCopy(c.documentId))!;
      expect(s.deviceText(copy.path), 'my unsaved changes');
      expect(c.isDirty, isTrue, reason: 'the document stays modified');
      expect(await s.text(), 'original');

      channel.crash();
      await settle(tester);
      expect(c.state, TomOfficeEditorState.stopped);
      expect(c.recovery?.path, copy.path);
      expect(
        find.byKey(const ValueKey('office-stopped-restore')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('office-stopped-restore')));
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      final reopened = s.host.helper.last;
      final opened = reopened.sentOf<OfficeOpen>().single.path;
      expect(s.deviceText(opened), 'my unsaved changes');
      expect(c.isDirty, isTrue, reason: 'the file lacks the restored changes');
      expect(c.recovery, isNull);

      s.savedText = 'restored and saved';
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      expect(await s.text(), 'restored and saved');
      expect(c.isDirty, isFalse);
      expect(await s.device.recoveryCopy(c.documentId), isNull);
      await closeEditor(tester, c);
    });

    testWidgets('OE-RECOVER-2: the next open offers a recovery copy left '
        'behind; Discard removes it; close keeps one only when asked', (
      tester,
    ) async {
      final s = _Setup();
      await s.seed();
      final first = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      _dirty(s.host.helper.last);
      await tester.pump();
      expect(await first.writeRecovery(), isTrue);
      await first.close(keepRecovery: true);
      await tester.pumpWidget(const SizedBox());
      first.dispose();
      expect(await s.device.recoveryCopy(first.documentId), isNotNull);

      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      expect(c.recovery, isNotNull);
      expect(find.byKey(const ValueKey('office-recovery')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('office-recovery-discard')));
      await settle(tester);
      expect(c.recovery, isNull);
      expect(find.byKey(const ValueKey('office-recovery')), findsNothing);
      expect(await s.device.recoveryCopy(c.documentId), isNull);

      // A copy written now goes with an orderly close.
      _dirty(s.host.helper.last);
      await tester.pump();
      expect(await c.writeRecovery(), isTrue);
      await closeEditor(tester, c);
      expect(await s.device.recoveryCopy(c.documentId), isNull);
    });

    testWidgets('OE-RECOVER-3: the timer writes the copy every interval '
        'while the document has unsaved changes', (tester) async {
      final s = _Setup();
      await s.seed();
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
        recoveryInterval: const Duration(milliseconds: 500),
      );
      final channel = s.host.helper.last;
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);
      expect(channel.sentOf<OfficeSave>(), isEmpty, reason: 'not dirty');
      _dirty(channel);
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);
      expect(channel.sentOf<OfficeSave>(), isNotEmpty);
      expect(
        channel.sentOf<OfficeSave>().every((save) => !save.takeOwnership),
        isTrue,
      );
      expect(await s.device.recoveryCopy(c.documentId), isNotNull);
      await closeEditor(tester, c);
    });

    testWidgets('OE-RECOVER-4: a local file gets a recovery copy too; '
        '*Reopen without them* discards it', (tester) async {
      final device = FakeOfficeDeviceFiles();
      late final TestHost host;
      host = TestHost(
        helper: FakeOfficeHelperLauncher(
          channelFor: () => FakeOfficeHelperChannel(
            onSave: (save) async {
              if (!save.targetPath.startsWith('/device/')) {
                return host.write(save);
              }
              device.write(save.targetPath, utf8.encode('kept'));
              return true;
            },
          ),
        ),
      );
      final c = await openEditor(tester, host, deviceFiles: device);
      final channel = host.helper.last;
      _dirty(channel);
      await tester.pump();
      expect(await c.writeRecovery(), isTrue);
      expect(await host.text(), 'original', reason: 'the file is untouched');
      channel.crash();
      await settle(tester);
      expect(c.recovery, isNotNull);
      await tester.tap(find.text('Reopen without them'));
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(c.isDirty, isFalse);
      expect(await device.recoveryCopy(c.documentId), isNull);
      expect(host.helper.documents.last, '/docs/report.docx');
      await closeEditor(tester, c);
    });
  });

  group('OFFICE-PASSWORD the host\'s password', () {
    testWidgets('OE-HOSTPW-1: a supplied password that fits opens without '
        'asking, and the host is told', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final passwords = _Passwords('secret');
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
        passwords: passwords,
      );
      expect(c.state, TomOfficeEditorState.open);
      expect(passwords.asked, [false]);
      expect(passwords.results, [(false, true)]);
      expect(find.byKey(const ValueKey('office-password-field')), findsNothing);
      expect(c.isPasswordProtected, isTrue);
      expect(c.typedPasswords, isEmpty);
      await closeEditor(tester, c);
    });

    testWidgets('OE-HOSTPW-2: a supplied password that does not fit is '
        'reported; the user is asked, from the first attempt, and the typed '
        'password is the host\'s to read', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final passwords = _Passwords('wrong');
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
        passwords: passwords,
      );
      expect(passwords.results, [(false, false)]);
      expect(c.state, TomOfficeEditorState.password);
      expect(c.passwordRequest!.attempt, 1);
      c.answerPassword('secret');
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(c.typedPasswords.single.password, 'secret');
      expect(c.typedPasswords.single.toModify, isFalse);
      expect(c.typedPasswords.single.toString(), isNot(contains('secret')));
      expect(passwords.asked, [false], reason: 'the host is asked once');
      await closeEditor(tester, c);
    });

    testWidgets('OE-HOSTPW-3: a host without a password leaves it to the '
        'user; a wrong typed password is not kept', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final passwords = _Passwords(null);
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
        passwords: passwords,
      );
      expect(passwords.asked, [false]);
      expect(passwords.results, isEmpty);
      expect(c.state, TomOfficeEditorState.password);
      c.answerPassword('nope');
      await settle(tester);
      expect(c.passwordRequest!.attempt, 2);
      c.answerPassword('secret');
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(c.typedPasswords.map((t) => t.password), ['secret']);
      await closeEditor(tester, c);
    });

    testWidgets('OE-HOSTPW-4: a password to modify comes from the host too', (
      tester,
    ) async {
      final s = _Setup(password: 'secret', passwordToModify: true);
      await s.seed();
      final passwords = _Passwords('secret');
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
        passwords: passwords,
      );
      expect(c.state, TomOfficeEditorState.open);
      expect(passwords.asked, [true]);
      expect(passwords.results, [(true, true)]);
      await closeEditor(tester, c);
    });
  });

  group('OFFICE-KEEP a host that remembers the password', () {
    Future<TomOfficeEditorController> open(
      WidgetTester tester,
      _Setup s,
      TomOfficePasswords passwords,
    ) => openEditor(
      tester,
      s.host,
      storage: s.storage,
      deviceFiles: s.device,
      passwords: passwords,
    );

    testWidgets('OE-KEEP-1: the prompt names the file\'s place and offers '
        '*Remember in this document*; ticked, the password that opened the '
        'file is remembered', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null);
      final c = await open(tester, s, keeper);
      expect(c.state, TomOfficeEditorState.password);
      expect(c.passwordRequest!.place, _Keeper._place);
      expect(c.passwordRequest!.rememberedDidNotFit, isFalse);
      expect(find.text('Budget in plans.webwork.kdbx'), findsOneWidget);
      expect(find.text('Remember in this document'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('office-password-field')),
        'nope',
      );
      await tester.tap(find.byKey(const ValueKey('office-password-remember')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('office-password-ok')));
      await settle(tester);
      expect(keeper.remembered, isEmpty, reason: 'a wrong one is not kept');
      expect(c.passwordRequest!.attempt, 2);
      await tester.enterText(
        find.byKey(const ValueKey('office-password-field')),
        'secret',
      );
      await tester.tap(find.byKey(const ValueKey('office-password-ok')));
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(keeper.remembered, [('secret', false)]);
      await closeEditor(tester, c);
    });

    testWidgets('OE-KEEP-2: not ticked, nothing is remembered', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null);
      final c = await open(tester, s, keeper);
      c.answerPassword('secret');
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(keeper.remembered, isEmpty);
      expect(c.typedPasswords.single.password, 'secret');
      await closeEditor(tester, c);
    });

    testWidgets('OE-KEEP-3: a remembered password that does not fit asks '
        'again, says so, and offers to replace it, preset', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper('old');
      final c = await open(tester, s, keeper);
      expect(keeper.results, [(false, false)]);
      expect(c.passwordRequest!.rememberedDidNotFit, isTrue);
      expect(
        find.byKey(const ValueKey('office-password-stale')),
        findsOneWidget,
      );
      expect(find.text('Replace the remembered password'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('office-password-field')),
        'secret',
      );
      await tester.tap(find.byKey(const ValueKey('office-password-ok')));
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(keeper.remembered, [('secret', false)]);
      await closeEditor(tester, c);
    });

    testWidgets('OE-KEEP-4: a host that cannot keep this file\'s password '
        '(no place: a YAML bundle) offers nothing', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null, place: null);
      final c = await open(tester, s, keeper);
      expect(c.passwordRequest!.place, isNull);
      expect(
        find.byKey(const ValueKey('office-password-remember')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('office-password-place')), findsNothing);
      c.answerPassword('secret', remember: true);
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(keeper.remembered, isEmpty);
      await closeEditor(tester, c);
    });
  });

  group('OFFICE-OFFER a keeper that offers to save after the open', () {
    Future<TomOfficeEditorController> open(
      WidgetTester tester,
      _Setup s,
      TomOfficePasswords passwords,
    ) => openEditor(
      tester,
      s.host,
      storage: s.storage,
      deviceFiles: s.device,
      passwords: passwords,
    );

    /// Types [password] into the prompt and opens.
    Future<void> type(WidgetTester tester, String password) async {
      await tester.enterText(
        find.byKey(const ValueKey('office-password-field')),
        password,
      );
      await tester.tap(find.byKey(const ValueKey('office-password-ok')));
      await settle(tester);
    }

    Finder bar() => find.byKey(const ValueKey('office-password-offer'));

    testWidgets('OE-OFFER-1: the prompt names the place without a checkbox; '
        'after the open a bar offers to save the typed password, and *Save* '
        'has the keeper remember it [1229]', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null, offersAfterOpen: true);
      final c = await open(tester, s, keeper);
      expect(c.state, TomOfficeEditorState.password);
      expect(c.passwordRequest!.place, _Keeper._place);
      expect(c.passwordRequest!.offersAfterOpen, isTrue);
      expect(find.text('Budget in plans.webwork.kdbx'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('office-password-remember')),
        findsNothing,
      );
      expect(bar(), findsNothing);

      await type(tester, 'nope');
      expect(c.passwordRequest!.attempt, 2);
      expect(bar(), findsNothing, reason: 'no offer before the open');
      await type(tester, 'secret');
      expect(c.state, TomOfficeEditorState.open);
      expect(c.passwordSaveOffer, _Keeper._place);
      expect(bar(), findsOneWidget);
      expect(
        find.text('Save the password of ${c.host.name} in plans.webwork.kdbx?'),
        findsOneWidget,
      );
      expect(keeper.remembered, isEmpty, reason: 'nothing kept unasked');

      await tester.tap(
        find.byKey(const ValueKey('office-password-offer-save')),
      );
      await settle(tester);
      expect(keeper.remembered, [('secret', false)]);
      expect(keeper.never, isEmpty);
      expect(c.passwordSaveOffer, isNull);
      expect(bar(), findsNothing);
      await closeEditor(tester, c);
    });

    testWidgets('OE-OFFER-2: *Never for this file* tells the keeper and keeps '
        'nothing [1229]', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null, offersAfterOpen: true);
      final c = await open(tester, s, keeper);
      await type(tester, 'secret');
      expect(bar(), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('office-password-offer-never')),
      );
      await settle(tester);
      expect(keeper.never, [c.documentId]);
      expect(keeper.remembered, isEmpty);
      expect(bar(), findsNothing);
      await closeEditor(tester, c);
    });

    testWidgets('OE-OFFER-3: *Not now* closes the bar; the keeper is told '
        'nothing [1229]', (tester) async {
      final s = _Setup(password: 'secret');
      await s.seed();
      final keeper = _Keeper(null, offersAfterOpen: true);
      final c = await open(tester, s, keeper);
      await type(tester, 'secret');
      await tester.tap(
        find.byKey(const ValueKey('office-password-offer-not-now')),
      );
      await settle(tester);
      expect(bar(), findsNothing);
      expect(c.passwordSaveOffer, isNull);
      expect(keeper.remembered, isEmpty);
      expect(keeper.never, isEmpty);
      await closeEditor(tester, c);
    });

    testWidgets('OE-OFFER-4: a typed password to modify is offered too, and '
        '*Remember* asked in the prompt is not taken before *Save* [1229]', (
      tester,
    ) async {
      final s = _Setup(password: 'secret', passwordToModify: true);
      await s.seed();
      final keeper = _Keeper(null, offersAfterOpen: true);
      final c = await open(tester, s, keeper);
      expect(c.passwordRequest!.toModify, isTrue);
      c.answerPassword('secret', remember: true);
      await settle(tester);
      expect(c.state, TomOfficeEditorState.open);
      expect(keeper.remembered, isEmpty);
      await c.savePasswords();
      expect(keeper.remembered, [('secret', true)]);
      await closeEditor(tester, c);
    });

    testWidgets('OE-OFFER-5: no bar for a keeper that offers in the prompt, '
        'for the host\'s own password, or without a place [1229]', (
      tester,
    ) async {
      final s = _Setup(password: 'secret');
      await s.seed();

      final inPrompt = _Keeper(null);
      final c1 = await open(tester, s, inPrompt);
      expect(c1.passwordRequest!.offersAfterOpen, isFalse);
      c1.answerPassword('secret');
      await settle(tester);
      expect(c1.state, TomOfficeEditorState.open);
      expect(c1.passwordSaveOffer, isNull);
      expect(bar(), findsNothing);
      await closeEditor(tester, c1);

      final hostPassword = _Keeper('secret', offersAfterOpen: true);
      final c2 = await open(tester, s, hostPassword);
      expect(c2.state, TomOfficeEditorState.open);
      expect(c2.typedPasswords, isEmpty);
      expect(c2.passwordSaveOffer, isNull);
      expect(bar(), findsNothing);
      await closeEditor(tester, c2);

      final noPlace = _Keeper(null, place: null, offersAfterOpen: true);
      final c3 = await open(tester, s, noPlace);
      expect(c3.passwordRequest!.offersAfterOpen, isFalse);
      c3.answerPassword('secret');
      await settle(tester);
      expect(c3.state, TomOfficeEditorState.open);
      expect(c3.passwordSaveOffer, isNull);
      expect(bar(), findsNothing);
      await closeEditor(tester, c3);
    });

    testWidgets('OE-SAVED-1: a keeper is told once a save of the document '
        'has been written, not for a save that failed [1229]', (tester) async {
      final s = _Setup();
      await s.seed();
      final keeper = _Keeper(null);
      final c = await open(tester, s, keeper);
      expect(c.state, TomOfficeEditorState.open);
      final channel = s.host.helper.last;
      _dirty(channel);
      await s.fs.writeText(s.uri, 'theirs');
      expect(await c.save(), TomOfficeSaveOutcome.conflict);
      await settle(tester);
      expect(keeper.saves, isEmpty, reason: 'a conflict wrote nothing');

      expect(await c.keepMine(), TomOfficeSaveOutcome.saved);
      await settle(tester);
      expect(keeper.saves, [c.documentId]);

      _dirty(channel);
      await tester.pump();
      expect(await c.save(), TomOfficeSaveOutcome.saved);
      await settle(tester);
      expect(keeper.saves, [c.documentId, c.documentId]);
      await closeEditor(tester, c);
    });
  });

  group('OFFICE-UNTESTED the untested-version notice', () {
    testWidgets('OE-UNTESTED-1: a LibreOffice newer than the tested version '
        'is used with a notice, shown in the first tab of that version only', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final s = _Setup(version: '99.1.0.0');
      await s.seed();
      final c = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      expect(c.untestedNotice, contains('99.1.0.0'));
      expect(c.untestedNotice, contains('has not been tested'));
      expect(
        find.byKey(const ValueKey('office-untested-version')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('office-untested-version-dismiss')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('office-untested-version')),
        findsNothing,
      );
      await closeEditor(tester, c);

      final again = await openEditor(
        tester,
        s.host,
        storage: s.storage,
        deviceFiles: s.device,
      );
      expect(again.untestedNotice, isNull);
      await closeEditor(tester, again);

      final tested = _Setup();
      await tested.seed();
      final c3 = await openEditor(
        tester,
        tested.host,
        storage: tested.storage,
        deviceFiles: tested.device,
      );
      expect(c3.untestedNotice, isNull);
      await closeEditor(tester, c3);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
