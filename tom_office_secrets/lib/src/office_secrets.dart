// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tom_office_passwords/tom_office_passwords.dart';
import 'package:tom_secrets_client/admin.dart'
    show
        TomSecretsIntegrations,
        TomSecretsSystemInstall,
        TomSecretsUserInstall,
        tomSecretsOfficeHelperName;
import 'package:tom_secrets_client/tom_secrets_client.dart'
    show tomSecretsFileKey;

/// The name the password prompt and the save bar give the place a file's
/// password is kept in (the product's name, not translated).
const String tomSecretsOfficeContainer = 'Tom Secrets Manager';

/// How long [TomSecretsOfficePasswords] waits for the helper by default:
/// the helper's own wait for an answer (`timeoutMs`), an unlock or an
/// approval included.
const Duration tomSecretsOfficeDefaultTimeout = Duration(seconds: 20);

/// Where [TomSecretsOfficePasswords] keeps the files the user answered
/// *Never for this file* for (their keys, `tom-file:sha256:<hex>`): the
/// application's device state, never the vault. An application adapts its
/// own state store; [TomSecretsOfficeMemoryNeverStore] keeps them in memory.
abstract interface class TomSecretsOfficeNeverStore {
  /// The keys kept.
  Future<Set<String>> read();

  /// Keeps [keys] in place of what was kept.
  Future<void> write(Set<String> keys);
}

/// A [TomSecretsOfficeNeverStore] in memory (tests, an application that
/// keeps nothing across restarts).
class TomSecretsOfficeMemoryNeverStore implements TomSecretsOfficeNeverStore {
  /// A store holding [keys].
  TomSecretsOfficeMemoryNeverStore([Iterable<String> keys = const []])
    : _keys = {...keys};

  final Set<String> _keys;

  @override
  Future<Set<String>> read() async => {..._keys};

  @override
  Future<void> write(Set<String> keys) async {
    _keys
      ..clear()
      ..addAll(keys);
  }
}

/// The office editor's password host over the Tom Secrets Manager, the way
/// its browser extension works for web logins: it fills a password the
/// manager holds for a file without asking, and offers to save a password
/// the user typed after it opened the file ([offersAfterOpen]); the manager
/// app takes the proposal, and the user confirms it there.
///
/// A file is named by its key, `tom-file:sha256:<hex>` of its bytes as
/// [bytesOf] reads them. Every exchange runs `tsm`'s helper
/// `office-credential-tsm` beside the installed `tsm` (one JSON object on
/// standard input):
///
/// - [passwordFor]: `get {key, name, toModify, timeoutMs}`; the password it
///   prints, or `null` (no service, nothing matching, a refusal, the wait
///   over) and the editor asks the user;
/// - [remember]: `store {key, name, password, toModify}`, a proposal to the
///   manager app;
/// - [saved]: `update {from, to}`, the key moved from the one read when the
///   file was opened to that of the bytes saved.
///
/// [placeOf] names [tomSecretsOfficeContainer] for every file whose key it
/// read (the editor asks [passwordFor] before the prompt and before the save
/// offer), unless the user answered *Never for this file* ([neverFor], kept
/// in [neverStore]) or no helper is installed. A password that did not fit
/// is forgotten nowhere ([passwordFitted]): the user types the right one,
/// and *Save* proposes it.
class TomSecretsOfficePasswords
    implements TomOfficePasswords, TomOfficePasswordKeeper {
  /// The host over the helper beside [tsmExecutable] (default: the `tsm` of
  /// this machine's install, [installedTsm]); [bytesOf] reads a document's
  /// bytes (`null`: it cannot be read, nothing is offered), [neverStore]
  /// keeps the never list. [environment] is the helper's (default this
  /// process's), [timeout] the longest wait for it, [nameOf] a document's
  /// file name (default the last segment of its URI or path).
  TomSecretsOfficePasswords({
    required this.bytesOf,
    required this.neverStore,
    String? tsmExecutable,
    Map<String, String>? environment,
    this.timeout = tomSecretsOfficeDefaultTimeout,
    String Function(String documentId)? nameOf,
  }) : environment = environment ?? Platform.environment,
       _tsm = tsmExecutable ?? installedTsm(),
       _nameOf = nameOf ?? fileNameOf;

  /// Reads a document's bytes, or `null`.
  final Future<Uint8List?> Function(String documentId) bytesOf;

  /// Where the never list is kept.
  final TomSecretsOfficeNeverStore neverStore;

  /// The environment the helper runs with.
  final Map<String, String> environment;

  /// The longest wait for an answer of the helper.
  final Duration timeout;

  final String? _tsm;
  final String Function(String documentId) _nameOf;

  /// Each document's key, read when its password was asked for (or after a
  /// save).
  final _keys = <String, String>{};

  /// The never list, once read from [neverStore].
  Set<String>? _never;

  /// The `tsm` of this machine's install (the system install's, else this
  /// user's), or `null`: no service is installed.
  static String? installedTsm() =>
      TomSecretsSystemInstall.read()?.tsmExecutable ??
      TomSecretsUserInstall.read()?.tsmExecutable;

  /// The last segment of [documentId], a URI or a path.
  static String fileNameOf(String documentId) {
    final uri = Uri.tryParse(documentId);
    final segments = uri != null && uri.hasScheme
        ? uri.pathSegments.where((s) => s.isNotEmpty)
        : documentId.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty);
    return segments.isEmpty ? documentId : segments.last;
  }

  /// `office-credential-tsm` beside the `tsm` (a link `tsm integrations
  /// install office` made), or the one a package put on `PATH` for it;
  /// `null` when neither is there.
  String? get helper {
    final tsm = _tsm;
    if (tsm == null) return null;
    final integrations = TomSecretsIntegrations(
      home: environment['HOME'] ?? environment['USERPROFILE'] ?? '',
      tsmExecutable: tsm,
      path: environment['PATH'],
    );
    for (final candidate in [
      integrations.helperLinkOf(tomSecretsOfficeHelperName),
      integrations.packagedHelperOf(tomSecretsOfficeHelperName),
    ]) {
      if (candidate != null && File(candidate).existsSync()) return candidate;
    }
    return null;
  }

  @override
  Future<String?> passwordFor(String document, {required bool toModify}) async {
    await _readNever();
    final key = await _readKey(document);
    if (key == null) return null;
    final answer = await _run('get', {
      'key': key,
      'name': _nameOf(document),
      'toModify': toModify,
      'timeoutMs': timeout.inMilliseconds,
    });
    final password = answer?['password'];
    return password is String ? password : null;
  }

  /// Nothing is forgotten: a password that did not fit stays in the vault
  /// until the user types the right one and *Save* proposes it.
  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) {}

  @override
  TomOfficePasswordPlace? placeOf(String document) {
    final key = _keys[document];
    if (key == null || (_never?.contains(key) ?? false) || helper == null) {
      return null;
    }
    return TomOfficePasswordPlace(
      headline: _nameOf(document),
      container: tomSecretsOfficeContainer,
    );
  }

  /// A password manager's way: the save bar after the open.
  @override
  bool get offersAfterOpen => true;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async {
    final key = _keys[document] ?? await _readKey(document);
    if (key == null) return;
    await _run('store', {
      'key': key,
      'name': _nameOf(document),
      'password': password,
      'toModify': toModify,
    });
  }

  @override
  Future<void> neverFor(String document) async {
    final key = _keys[document] ?? await _readKey(document);
    if (key == null) return;
    final never = await _readNever();
    if (never.add(key)) await neverStore.write({...never});
  }

  @override
  Future<void> saved(String document) async {
    final from = _keys[document];
    final to = await _readKey(document);
    if (from == null || to == null || from == to) return;
    await _run('update', {'from': from, 'to': to});
    final never = await _readNever();
    if (never.remove(from)) {
      never.add(to);
      await neverStore.write({...never});
    }
  }

  /// Reads [document]'s bytes and keeps its key; `null` when they cannot be
  /// read.
  Future<String?> _readKey(String document) async {
    Uint8List? bytes;
    try {
      bytes = await bytesOf(document);
    } on Object {
      bytes = null;
    }
    if (bytes == null) return null;
    return _keys[document] = tomSecretsFileKey(bytes);
  }

  Future<Set<String>> _readNever() async {
    final known = _never;
    if (known != null) return known;
    Set<String> read;
    try {
      read = await neverStore.read();
    } on Object {
      read = <String>{};
    }
    return _never ??= {...read};
  }

  /// Runs the helper with [action] and [request] on its standard input;
  /// its answer (a JSON object), or `null` when it printed none, failed,
  /// is not installed or did not end within [timeout] and a grace second
  /// (then it is killed).
  Future<Map<String, Object?>?> _run(
    String action,
    Map<String, Object?> request,
  ) async {
    final executable = helper;
    if (executable == null) return null;
    Process process;
    try {
      process = await Process.start(
        executable,
        [action],
        environment: environment,
        includeParentEnvironment: false,
      );
    } on ProcessException {
      return null;
    }
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.drain<void>();
    process.stdin.write(jsonEncode(request));
    unawaited(process.stdin.close().catchError((Object _) {}));
    int code;
    try {
      code = await process.exitCode.timeout(
        timeout + const Duration(seconds: 1),
      );
    } on TimeoutException {
      process.kill();
      await err.catchError((Object _) {});
      return null;
    }
    await err;
    if (code != 0) return null;
    final text = (await out).trim();
    if (text.isEmpty) return null;
    try {
      final answer = jsonDecode(text);
      return answer is Map ? answer.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }
}
