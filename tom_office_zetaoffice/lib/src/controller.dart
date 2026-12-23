// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_office_editor/tom_office_editor.dart'
    show TomOfficeEditorHost, TomOfficeNotice, TomOfficeSaveOutcome;

import 'files.dart';
import 'trail.dart';
import 'zetaoffice_scope.dart';

/// A text of the package by its id and parameters, resolved where it is
/// handed to the user; a parameter may be a reference itself. The literal
/// form carries a runtime text (ZetaOffice's own status line) nothing looks
/// up.
@immutable
final class _ZText {
  const _ZText(this.id, {this.params = const {}}) : literal = null;

  const _ZText.literal(String text)
    : id = '',
      params = const {},
      literal = text;

  final String id;
  final Map<String, Object?> params;
  final String? literal;

  String resolve(TomTexts texts) =>
      literal ??
      texts.text(
        id,
        params: {
          for (final MapEntry(:key, :value) in params.entries)
            key: value is _ZText ? value.resolve(texts) : value,
        },
      );
}

/// ZetaOffice's error [message] in words a user understands: the known
/// failures named, anything else as ZetaOffice said it.
_ZText _reasonText(String message) {
  if (message.contains('Maximum call stack size exceeded')) {
    return const _ZText('reasons.stackMessage.text');
  }
  final text = message.trim();
  return text.isEmpty
      ? const _ZText('reasons.noReasonMessage.text')
      : _ZText(
          'reasons.reportedMessage.text',
          params: {'message': text.endsWith('.') ? text : '$text.'},
        );
}

/// ZetaOffice's error [message] in words a user understands, read in
/// [texts] (default: the package's scope at the root).
String zetaOfficeReason(String message, [TomTexts? texts]) =>
    _reasonText(message).resolve(texts ?? TomTexts(tomOfficeZetaOfficeScope));

/// Where a ZetaOffice tab is.
enum TomZetaOfficeState {
  /// The cache is being checked.
  checking,

  /// The files are not cached (or damaged): the tab offers the download.
  needsDownload,

  /// The files are downloading.
  downloading,

  /// ZetaOffice is starting in the webview (up to three minutes).
  starting,

  /// The document is shown.
  open,

  /// A save runs.
  saving,

  /// Another ZetaOffice tab is open: one at a time.
  busy,

  /// The webview's content process was killed: the document is gone.
  processGone,

  /// Something failed ([TomZetaOfficeController.error]).
  failed,

  /// Closed.
  closed,
}

/// What a ZetaOffice tab drives: the download, the start, saving, undo,
/// redo and the dirty state, through the same host as the native editor
/// (`TomOfficeEditorHost`: the file, its access, notices, history changes).
class TomZetaOfficeController extends ChangeNotifier {
  /// A controller for [host]'s document, with ZetaOffice's [files], served
  /// by [serving]. [startTimeout] is how long the start may take (WebKit's
  /// WebAssembly compilation stalled for about a minute in the spike);
  /// [saveTimeout] how long a save may.
  ///
  /// [storage] is the storage hook, as the native office editor takes it:
  /// the file of the application's file system the document is read from
  /// and saved to (without it, [TomOfficeEditorHost.filePath] through
  /// [TomOfficeEditorHost.files]). [fileDownload] hands the file to the user
  /// as a download (a browser's): offered when ZetaOffice is declined or
  /// fails ([downloadFile]); none, nothing is offered.
  TomZetaOfficeController({
    required this.host,
    required this.files,
    required this.serving,
    this.storage,
    this.fileDownload,
    this.startTimeout = const Duration(minutes: 3),
    this.saveTimeout = const Duration(minutes: 2),
  }) : texts = TomTexts(tomOfficeZetaOfficeScopeFor(TomScope.current));

  /// The texts of the tab (its errors, notices and status line), read under
  /// the scope the controller was constructed in when the package is mounted
  /// there, else under its scope at the root.
  final TomTexts texts;

  /// The application.
  final TomOfficeEditorHost host;

  /// The storage hook, or `null`: the host's file path.
  final TomDocumentStorage? storage;

  /// The path the document is read from and saved to, by [documentFiles]'
  /// rules.
  late final String filePath = storage?.filePath ?? host.filePath;

  /// The save rules for [filePath]: the host's for a file on this machine,
  /// the file system's for any other ([TomBinaryFileBytes]).
  late final TomBinaryFiles documentFiles =
      storage?.binaryFiles(host.files) ?? host.files;

  /// The document's name.
  String get name => storage?.name ?? host.name;

  /// Hands the file's bytes to the user as a download of [name], or `null`.
  final Future<void> Function(String name, Uint8List bytes)? fileDownload;

  /// ZetaOffice's files.
  final TomZetaOfficeFiles files;

  /// The tab's local server.
  final TomZetaOfficeServing serving;

  /// How long ZetaOffice may take to show the document.
  final Duration startTimeout;

  /// How long a save may take.
  final Duration saveTimeout;

  /// The open ZetaOffice tab of the process: one at a time.
  static TomZetaOfficeController? _active;

  TomZetaOfficeState _state = TomZetaOfficeState.checking;

  /// Where the tab is.
  TomZetaOfficeState get state => _state;

  /// The cache's state when checked.
  TomZetaOfficeCacheStatus? get cacheStatus => _cache;
  TomZetaOfficeCacheStatus? _cache;

  /// Whether the cache was ready without a download (a second open).
  bool get cacheReused => _cacheReused;
  bool _cacheReused = false;

  /// The bytes the download fetches.
  int get downloadSize => _downloadSize;
  int _downloadSize = kZetaOfficeDownloadBytes;

  /// Bytes received while downloading.
  int get downloadReceived => _received;
  int _received = 0;

  /// The page's last status line (Emscripten's progress, the start's steps).
  String get statusText => _status.resolve(texts);
  _ZText _status = const _ZText.literal('');

  /// When the start began.
  DateTime? get startedAt => _startedAt;
  DateTime? _startedAt;

  /// What went wrong ([TomZetaOfficeState.failed]).
  String? get error => _error?.resolve(texts);
  _ZText? _error;

  /// `text`, `spreadsheet` or `presentation`, once loaded.
  String? get kind => _kind;
  String? _kind;

  /// ZetaOffice's product name and version, once loaded.
  String? get product => _product;
  String? _product;

  /// Whether the document has changes not saved to the file: the
  /// document's modified flag, kept set after a save that did not reach the
  /// file.
  bool get isDirty => _dirty || _unsaved;
  bool _dirty = false;
  bool _unsaved = false;

  /// ZetaOffice's undo is possible.
  bool get canUndo => _canUndo;
  bool _canUndo = false;

  /// ZetaOffice's redo is possible.
  bool get canRedo => _canRedo;
  bool _canRedo = false;

  /// The file changed on disk: a save did not overwrite it.
  bool get conflict => _conflict;
  bool _conflict = false;

  /// The page's address, once serving.
  Uri? get pageUri => _page;
  Uri? _page;

  /// Whether the document is held read-only at the host's request
  /// ([setReadOnly]): save, undo and redo are refused, and ZetaOffice shows
  /// the document read-only (LibreOffice refuses every edit and greys out
  /// its editing commands, without *Edit Document*). Selecting, copying,
  /// finding, scrolling and zooming work.
  bool get isReadOnly => _readOnly;
  bool _readOnly = false;

  /// Whether the document ZetaOffice shows is loaded read-only (LibreOffice's
  /// own state, as the page last reported it).
  bool get isLoadedReadOnly => _loadedReadOnly;
  bool _loadedReadOnly = false;

  /// The mode the page was last asked to switch the document to, until it
  /// reports the document loaded again.
  bool? _switchingTo;

  final _notices = StreamController<TomOfficeNotice>.broadcast();

  /// Notices to show; the view hands them to the host.
  Stream<TomOfficeNotice> get notices => _notices.stream;

  TomZetaOfficeChannel? _channel;
  StreamSubscription<Map<String, Object?>>? _sub;
  TomFileRevision? _revision;
  Timer? _startTimer;
  Completer<TomOfficeSaveOutcome>? _saving;
  Completer<String?>? _copying;
  Completer<String>? _reading;
  TomOfficeSaveOutcome? _written;
  String? _copyPath;

  void _set(TomZetaOfficeState next) {
    if (_state == next) return;
    zetaTrail('state ${_state.name} -> ${next.name}');
    _state = next;
    notifyListeners();
  }

  /// Hands [message] to the view, resolved now: the view shows it at once.
  void _notice(_ZText message, {String kind = 'info'}) {
    if (!_notices.isClosed) {
      _notices.add(TomOfficeNotice(message.resolve(texts), kind: kind));
    }
  }

  void _fail(_ZText message) {
    _error = message;
    _startTimer?.cancel();
    _set(TomZetaOfficeState.failed);
  }

  // ---------------------------------------------------------- the files

  /// Checks the cache: ready starts ZetaOffice, otherwise the tab offers the
  /// download with its size.
  Future<void> prepare() async {
    final other = _active;
    if (other != null &&
        other != this &&
        other._state != TomZetaOfficeState.closed) {
      _set(TomZetaOfficeState.busy);
      return;
    }
    _set(TomZetaOfficeState.checking);
    try {
      _cache = await files.status();
      zetaTrail('cache ${_cache!.state.name} ${_cache!.reason ?? ''}');
      if (_cache!.state == TomZetaOfficeCacheState.ready) {
        _cacheReused = true;
        await start();
        return;
      }
      _downloadSize = await files.downloadSize();
      _set(TomZetaOfficeState.needsDownload);
    } catch (e, s) {
      zetaReport(e, s, 'checking the ZetaOffice cache');
      _fail(_ZText('errors.checkFailedMessage.text', params: {'error': '$e'}));
    }
  }

  /// Downloads the files after the user confirmed, then starts.
  Future<void> download() async {
    if (_state != TomZetaOfficeState.needsDownload) return;
    _received = 0;
    _set(TomZetaOfficeState.downloading);
    try {
      await files.download(
        progress: (received, total) {
          _received = received;
          _downloadSize = total;
          notifyListeners();
        },
      );
      _cache = await files.status();
      if (_cache!.state != TomZetaOfficeCacheState.ready) {
        _fail(
          _ZText(
            'errors.incompleteMessage.text',
            params: {'reason': _cache!.reason},
          ),
        );
        return;
      }
      await start();
    } catch (e, s) {
      zetaReport(e, s, 'downloading ZetaOffice');
      _fail(
        _ZText('errors.downloadFailedMessage.text', params: {'error': '$e'}),
      );
    }
  }

  // ---------------------------------------------------------- the start

  /// Serves the page and the document and loads the page into the webview
  /// once it is attached.
  Future<void> start() async {
    final other = _active;
    if (other != null &&
        other != this &&
        other._state != TomZetaOfficeState.closed) {
      _set(TomZetaOfficeState.busy);
      return;
    }
    _active = this;
    _error = null;
    _status = const _ZText.literal('');
    _conflict = false;
    _unsaved = false;
    _dirty = _canUndo = _canRedo = false;
    _loadedReadOnly = false;
    _switchingTo = null;
    _mismatchAccepted = false;
    try {
      _revision = await documentFiles.revisionOf(filePath);
      if (_revision == null) {
        _fail(_ZText('errors.missingFileMessage.text', params: {'name': name}));
        return;
      }
      _page = await serving.start(
        documentPath: filePath,
        name: name,
        access: documentFiles,
        files: files,
        onSave: _receiveSave,
        onSaveCopy: _receiveCopy,
      );
      // Asked before the start: the page loads it read-only at once.
      if (_readOnly) {
        _page = _page!.replace(
          queryParameters: {..._page!.queryParameters, 'readOnly': '1'},
        );
      }
      _startedAt = DateTime.now();
      _startTimer?.cancel();
      _startTimer = Timer(startTimeout, () {
        if (_state == TomZetaOfficeState.starting) {
          _fail(
            _ZText(
              'errors.startTimeoutMessage.text',
              params: {'minutes': startTimeout.inMinutes},
            ),
          );
        }
      });
      _set(TomZetaOfficeState.starting);
      final channel = _channel;
      if (channel != null) await channel.load(_page!);
    } catch (e, s) {
      zetaReport(e, s, 'starting ZetaOffice');
      _fail(_ZText('errors.startFailedMessage.text', params: {'error': '$e'}));
    }
  }

  /// Attaches the webview's channel; loads the page when it is served.
  Future<void> attach(TomZetaOfficeChannel channel) async {
    unawaited(_sub?.cancel());
    _channel = channel;
    _sub = channel.messages.listen(_onMessage);
    final page = _page;
    if (page != null && _state == TomZetaOfficeState.starting) {
      await channel.load(page);
    }
  }

  /// Lets go of [channel] when it is the attached one (its webview left the
  /// tree): nothing is sent to it again, and the next start waits for the
  /// channel [attach] gives.
  void detach(TomZetaOfficeChannel channel) {
    if (!identical(_channel, channel)) return;
    unawaited(_sub?.cancel());
    _sub = null;
    _channel = null;
  }

  void _onMessage(Map<String, Object?> m) {
    if (!_pageMessages.isClosed) _pageMessages.add(m);
    final type = m['type'];
    if (type != 'trail' && type != 'status') zetaTrail('<- $type');
    switch (type) {
      case 'status':
        _status = _ZText.literal('${m['text'] ?? ''}');
        notifyListeners();
      case 'trail':
        zetaTrail('page: ${m['text']}');
      case 'ready':
        _status = const _ZText('status.runningMessage.text');
        notifyListeners();
      case 'loaded':
        _kind = m['kind'] as String?;
        _product = m['product'] as String?;
        _startTimer?.cancel();
        final elapsed = DateTime.now().difference(_startedAt ?? DateTime.now());
        zetaTrail('loaded $_kind in ${elapsed.inMilliseconds} ms ($_product)');
        if (_product != null && _product!.trim().isNotEmpty) {
          unawaited(files.recordProduct(_product!.trim()));
        }
        _onLoadedMode(m);
        _set(TomZetaOfficeState.open);
        notifyListeners();
        _syncReadOnly();
      case 'modified':
        final dirty = m['value'] == true;
        if (dirty) _unsaved = false;
        if (dirty != _dirty) {
          _dirty = dirty;
          notifyListeners();
          host.historyChanged();
        }
      case 'history':
        final undo = m['canUndo'] == true;
        final redo = m['canRedo'] == true;
        if (undo != _canUndo || redo != _canRedo) {
          _canUndo = undo;
          _canRedo = redo;
          notifyListeners();
          host.historyChanged();
        }
      case 'saved':
        unawaited(_takeSaved(m));
      case 'text':
        _reading?.complete('${m['text'] ?? ''}');
        _reading = null;
      case 'processGone':
        // Not the page's: the channel says the webview's content process
        // ended (the system killed it, or it crashed).
        contentProcessGone();
      case 'error':
        final code = '${m['code'] ?? ''}';
        final message = '${m['message'] ?? ''}';
        zetaTrail('page error $code');
        if (_crashCodes.contains(code)) {
          _crashed(code, message);
        } else if (code == 'setReadOnlyFailed') {
          // The document stays as it was; the guards still hold a
          // read-only request.
          _switchingTo = null;
          _notice(
            _readOnly
                ? _ZText(
                    'notices.readOnlySwitchFailedMessage.text',
                    params: {'name': name, 'error': message},
                  )
                : _ZText(
                    'notices.editingSwitchFailedMessage.text',
                    params: {'name': name, 'error': message},
                  ),
            kind: 'error',
          );
          notifyListeners();
        } else if (_state == TomZetaOfficeState.starting) {
          _fail(switch (code) {
            'notIsolated' => _ZText(
              'errors.notIsolatedMessage.text',
              params: {'error': message},
            ),
            'scriptFailed' => _ZText(
              'errors.scriptFailedMessage.text',
              params: {'folder': files.folder, 'error': message},
            ),
            // The document itself: as the LibreOfficeKit route says it.
            // The page's own reasons are readable; ZetaOffice's stack
            // failure is put in words.
            'loadFailed' => _ZText(
              'errors.openFailedMessage.text',
              params: {
                'name': name,
                'reason': message.contains('Maximum call stack size exceeded')
                    ? _reasonText(message)
                    : message,
              },
            ),
            _ => _ZText(
              'errors.couldNotStartMessage.text',
              params: {'error': message},
            ),
          });
        } else {
          _notice(_ZText.literal(message), kind: 'error');
        }
    }
  }

  /// The page's codes for ZetaOffice ending in use: WebAssembly aborted,
  /// memory ran out, an uncaught error ended its threads.
  static const _crashCodes = {'aborted', 'outOfMemory', 'crashed'};

  /// ZetaOffice ended while the document was shown (or starting): the
  /// document is gone with it, the tab says why and offers the download.
  void _crashed(String code, String message) {
    if (_state == TomZetaOfficeState.closed) return;
    final wasDirty = isDirty || _canUndo;
    _dirty = _unsaved = _canUndo = _canRedo = false;
    _switchingTo = null;
    final saving = _saving;
    _saving = null;
    if (saving != null && !saving.isCompleted) {
      saving.complete(TomOfficeSaveOutcome.failed);
    }
    _fail(switch (code) {
      'outOfMemory' => _ZText(
        'errors.outOfMemoryMessage.text',
        params: {'name': name},
      ),
      _ => _ZText(
        'errors.stoppedMessage.text',
        params: {'name': name, 'reason': _reasonText(message)},
      ),
    });
    if (wasDirty) host.historyChanged();
  }

  /// Whether the tab can hand the file to the user as a download (the
  /// fallback when ZetaOffice is declined or fails).
  bool get offersDownload => fileDownload != null;

  /// Hands the file, as it is in the file system, to the user as a download
  /// ([fileDownload]). False when no download is offered or the file cannot
  /// be read as bytes.
  Future<bool> downloadFile() async {
    final download = fileDownload;
    final access = documentFiles;
    if (download == null || access is! TomBinaryFileBytes) return false;
    try {
      final bytes = await access.readBytes(filePath);
      if (bytes == null) {
        _notice(
          _ZText('errors.missingFileMessage.text', params: {'name': name}),
          kind: 'error',
        );
        return false;
      }
      zetaTrail('download offered: ${bytes.length} bytes');
      await download(name, bytes);
      return true;
    } catch (e, s) {
      zetaReport(e, s, 'downloading the file');
      _notice(
        _ZText(
          'notices.fileDownloadFailedMessage.text',
          params: {'name': name, 'error': '$e'},
        ),
        kind: 'error',
      );
      return false;
    }
  }

  /// A `saved` message: the bytes it carries as a blob are taken first
  /// (a browser), then the message is acted on as a POSTed save's.
  Future<void> _takeSaved(Map<String, Object?> m) async {
    try {
      await serving.takeSaved(m);
      _onSaved(m);
    } catch (e, s) {
      zetaReport(e, s, 'taking the saved bytes');
      _onSaved({...m, 'ok': false, 'error': '$e'});
    }
  }

  // ---------------------------------------------------------- read-only

  /// Holds the document read-only ([readOnly] true) or lets it be edited
  /// again, at the host's request (the user's authorization grades the
  /// editor `read`). An open document is loaded again in the asked mode
  /// from a copy in the page's memory, its unsaved changes kept (they are
  /// saved once it is editable again); a starting one opens in it.
  void setReadOnly(bool readOnly) {
    if (readOnly == _readOnly) return;
    _readOnly = readOnly;
    zetaTrail('read-only ${readOnly ? 'on' : 'off'}');
    notifyListeners();
    host.historyChanged();
    _syncReadOnly();
  }

  /// Whether the page is switching the document between read-only and
  /// editing.
  bool get isSwitchingReadOnly => _switchingTo != null;

  void _onLoadedMode(Map<String, Object?> m) {
    _loadedReadOnly = m['readOnly'] == true;
    if (m['unsaved'] == true && !_unsaved) {
      // The changes came along in the copy; read-only, LibreOffice may not
      // keep the document's modified flag.
      _unsaved = true;
      host.historyChanged();
    }
    final asked = _switchingTo;
    _switchingTo = null;
    if (asked != null && asked != _loadedReadOnly) {
      zetaTrail('the page could not switch the document');
      _notice(
        asked
            ? _ZText(
                'notices.readOnlyNotSwitchedMessage.text',
                params: {'name': name},
              )
            : _ZText(
                'notices.editingNotSwitchedMessage.text',
                params: {'name': name},
              ),
        kind: 'error',
      );
      // Not asked again: the request stays held by the guards.
      _mismatchAccepted = true;
    }
  }

  bool _mismatchAccepted = false;

  /// Asks the page for the requested mode when the open document is in the
  /// other one.
  void _syncReadOnly() {
    if (_state != TomZetaOfficeState.open || _switchingTo != null) return;
    if (_loadedReadOnly == _readOnly) {
      _mismatchAccepted = false;
      return;
    }
    if (_mismatchAccepted) return;
    final channel = _channel;
    if (channel == null) return;
    _switchingTo = _readOnly;
    zetaTrail('switching to ${_readOnly ? 'read-only' : 'editing'}');
    notifyListeners();
    unawaited(channel.call('setReadOnly', [_readOnly]));
  }

  // ------------------------------------------------------------- saving

  /// Saves: ZetaOffice stores the document in place in its own format
  /// (`store()`, which clears the modified flag), the page posts the bytes,
  /// and they replace the file while it is the one read. A failed or
  /// timed-out save is reported and leaves the document dirty. Refused
  /// while the document is read-only ([isReadOnly]) or being switched.
  Future<TomOfficeSaveOutcome> save() async {
    if (_state != TomZetaOfficeState.open ||
        _readOnly ||
        _switchingTo != null) {
      return TomOfficeSaveOutcome.refused;
    }
    final channel = _channel;
    if (channel == null) return TomOfficeSaveOutcome.refused;
    _set(TomZetaOfficeState.saving);
    final done = _saving = Completer<TomOfficeSaveOutcome>();
    _written = null;
    zetaTrail('save: store()');
    await channel.call('save');
    final outcome = await done.future.timeout(
      saveTimeout,
      onTimeout: () {
        zetaTrail('save timed out');
        _notice(
          _ZText(
            'notices.saveTimeoutMessage.text',
            params: {'name': name, 'seconds': saveTimeout.inSeconds},
          ),
          kind: 'error',
        );
        return TomOfficeSaveOutcome.failed;
      },
    );
    _saving = null;
    if (outcome != TomOfficeSaveOutcome.saved) {
      // store() may have cleared the flag: the file does not have it.
      _unsaved = true;
      host.historyChanged();
    }
    if (_state == TomZetaOfficeState.saving) _set(TomZetaOfficeState.open);
    notifyListeners();
    return outcome;
  }

  Future<void> _receiveSave(Uint8List bytes) async {
    zetaTrail('save: ${bytes.length} bytes received');
    try {
      final result = await documentFiles.save(filePath, bytes, _revision);
      if (result.replaced) {
        _revision = result.revision;
        _conflict = false;
        _written = TomOfficeSaveOutcome.saved;
      } else {
        _conflict = true;
        _written = TomOfficeSaveOutcome.conflict;
      }
    } catch (e, s) {
      zetaReport(e, s, 'writing the saved bytes');
      _written = TomOfficeSaveOutcome.failed;
      rethrow;
    }
  }

  void _onSaved(Map<String, Object?> m) {
    final copy = m['copy'] == true;
    final ok = m['ok'] == true;
    if (copy) {
      final exporting = _exporting;
      if (exporting != null && !ok) {
        _exporting = null;
        _exportErrorForTest = '${m['error'] ?? 'no reason given'}';
        exporting.complete(null);
        return;
      }
      if (exporting != null) return; // the bytes complete it
      final waiting = _copying;
      _copying = null;
      if (!ok) {
        _notice(
          _ZText(
            'notices.copyFailedMessage.text',
            params: {'reason': _reasonText('${m['error']}')},
          ),
          kind: 'error',
        );
      }
      waiting?.complete(ok ? _copyPath : null);
      return;
    }
    final waiting = _saving;
    if (waiting == null || waiting.isCompleted) return;
    if (!ok) {
      zetaTrail('save failed in ZetaOffice');
      _notice(
        _ZText(
          'notices.saveFailedMessage.text',
          params: {'name': name, 'reason': _reasonText('${m['error']}')},
        ),
        kind: 'error',
      );
      waiting.complete(TomOfficeSaveOutcome.failed);
      return;
    }
    final written = _written ?? TomOfficeSaveOutcome.failed;
    if (written == TomOfficeSaveOutcome.saved) {
      _unsaved = false;
      zetaTrail('save: written');
    } else if (written == TomOfficeSaveOutcome.conflict) {
      _notice(
        _ZText('notices.conflictMessage.text', params: {'name': name}),
        kind: 'warning',
      );
    }
    waiting.complete(written);
  }

  /// *Keep mine* after a conflict: saves again over whatever is on disk.
  Future<TomOfficeSaveOutcome> keepMine() async {
    if (!_conflict) return TomOfficeSaveOutcome.refused;
    _revision = await documentFiles.revisionOf(filePath);
    return save();
  }

  /// *Save as copy*: `storeToURL` in the file's own format (the modified
  /// flag stays set) to `<name> (copy).<ext>` beside the file; returns its
  /// path, or `null` when it failed.
  Future<String?> saveAsCopy() async {
    final channel = _channel;
    if (channel == null ||
        (_state != TomZetaOfficeState.open &&
            _state != TomZetaOfficeState.saving)) {
      return null;
    }
    final done = _copying = Completer<String?>();
    _copyPath = null;
    await channel.call('saveCopy');
    return done.future.timeout(
      saveTimeout,
      onTimeout: () {
        _notice(
          const _ZText('notices.copyNoAnswerMessage.text'),
          kind: 'error',
        );
        return null;
      },
    );
  }

  Future<void> _receiveCopy(Uint8List bytes) async {
    final exporting = _exporting;
    if (exporting != null) {
      _exporting = null;
      exporting.complete(bytes);
      return;
    }
    final temporary = await documentFiles.temporaryTarget(filePath);
    final written = await documentFiles.save(
      temporary,
      bytes,
      await documentFiles.revisionOf(temporary),
    );
    if (!written.replaced) throw StateError('the copy could not be written');
    _copyPath = await documentFiles.keepAsCopy(temporary, filePath);
    zetaTrail('save as copy: written');
  }

  // ------------------------------------------------------------ history

  /// ZetaOffice's undo (`.uno:Undo`); none while read-only.
  Future<void> undo() async {
    if (_state == TomZetaOfficeState.open && !_readOnly) {
      await _channel?.call('undo');
    }
  }

  /// ZetaOffice's redo (`.uno:Redo`); none while read-only.
  Future<void> redo() async {
    if (_state == TomZetaOfficeState.open && !_readOnly) {
      await _channel?.call('redo');
    }
  }

  // ---------------------------------------------------- external changes

  /// Compares the file on disk with the revision read (the host calls it
  /// when the window regains focus): a clean document reloads, a dirty one
  /// is marked in conflict.
  Future<void> checkExternal() async {
    if (_state != TomZetaOfficeState.open) return;
    final now = await documentFiles.revisionOf(filePath);
    final read = _revision;
    if (now == null || read == null || now.sameContent(read)) return;
    if (isDirty) {
      _conflict = true;
      notifyListeners();
      return;
    }
    _notice(_ZText('notices.reloadedMessage.text', params: {'name': name}));
    await reload();
  }

  /// Starts again from the file on disk.
  Future<void> reload() async {
    await serving.stop();
    _page = null;
    await start();
  }

  // ------------------------------------------------- the content process

  /// The webview's content process was killed (memory pressure): the
  /// document is gone; the tab says so.
  void contentProcessGone() {
    if (_state == TomZetaOfficeState.closed) return;
    zetaTrail('content process terminated');
    _startTimer?.cancel();
    final wasDirty = isDirty || _canUndo;
    _dirty = _unsaved = _canUndo = _canRedo = false;
    _switchingTo = null;
    _set(TomZetaOfficeState.processGone);
    _notice(
      _ZText('notices.processGoneMessage.text', params: {'name': name}),
      kind: 'warning',
    );
    if (wasDirty) host.historyChanged();
  }

  // --------------------------------------------------------- test hooks

  /// Test hook: inserts [text] at the start of the document through UNO.
  Future<void> editForTest(String text) async => _channel?.call('edit', [text]);

  /// Test hook: the document as a PDF exported by ZetaOffice (`storeToURL`
  /// with the kind's PDF filter); null when it failed or did not answer in
  /// [saveTimeout]. The evaluation compares ZetaOffice's rendering with it.
  Future<Uint8List?> exportPdfForTest() async {
    final channel = _channel;
    if (channel == null || _state != TomZetaOfficeState.open) return null;
    _exportErrorForTest = null;
    final done = _exporting = Completer<Uint8List?>();
    await channel.call('exportPdf');
    return done.future.timeout(
      saveTimeout,
      onTimeout: () {
        _exporting = null;
        _exportErrorForTest = 'no answer in ${saveTimeout.inSeconds} s';
        return null;
      },
    );
  }

  Completer<Uint8List?>? _exporting;
  String? _exportErrorForTest;

  /// Test hook: why the last [exportPdfForTest] gave null (ZetaOffice's
  /// error, or that it did not answer), or null after one that exported.
  String? get exportErrorForTest => _exportErrorForTest;

  final _pageMessages = StreamController<Map<String, Object?>>.broadcast();

  /// Test hook: every message the page sends, as it arrives (the
  /// evaluation's measuring scripts answer through it).
  Stream<Map<String, Object?>> get pageMessagesForTest => _pageMessages.stream;

  /// Test hook: the page as the webview shows it (PNG), or null.
  Future<Uint8List?> snapshotForTest() async => _channel?.snapshot();

  /// Test hook: runs [source] in the page.
  Future<void> runInPageForTest(String source) async =>
      _channel?.call('run', [source]);

  /// Test hook: tries what a user of a read-only document could through
  /// ZetaOffice's dispatcher (*Edit Document*, typing, deleting, *Replace
  /// All*) and answers what the document is then: `readOnly` (LibreOffice
  /// still holds it read-only), `modified`, `unchanged` (its text) and
  /// `results` (each command's outcome).
  Future<Map<String, Object?>> probeReadOnlyForTest() async {
    final answer = pageMessagesForTest.firstWhere((m) => m['type'] == 'probe');
    await _channel?.call('probeReadOnly');
    return answer.timeout(const Duration(seconds: 30));
  }

  /// Test hook: the document's text (a text document's body, a sheet's A1,
  /// a slide's first shape).
  Future<String> readForTest() async {
    final done = _reading = Completer<String>();
    await _channel?.call('read');
    return done.future.timeout(const Duration(seconds: 30));
  }

  /// Ends the tab.
  Future<void> close() async {
    _startTimer?.cancel();
    unawaited(_sub?.cancel());
    _sub = null;
    _channel = null;
    await serving.stop();
    if (_active == this) _active = null;
    _set(TomZetaOfficeState.closed);
  }

  @override
  void dispose() {
    if (_state != TomZetaOfficeState.closed) unawaited(close());
    unawaited(_notices.close());
    unawaited(_pageMessages.close());
    super.dispose();
  }
}
