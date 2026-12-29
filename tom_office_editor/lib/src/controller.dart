// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_office_protocol/tom_office_protocol.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import 'callbacks.dart';
import 'helper/helper_channel.dart';
import 'host.dart';
import 'office_editor_texts.dart';
import 'office_editor_trail.dart';
import 'storage/office_storage.dart';
import 'tiles/tile_cache.dart';

/// Where the editor is.
enum TomOfficeEditorState {
  /// Not started yet.
  idle,

  /// Detection did not answer `found`: the editor never starts a helper and
  /// the view shows detection's state.
  unavailable,

  /// The helper is starting or loading the document.
  opening,

  /// The document asks for a password ([TomOfficeEditorController.passwordRequest]).
  password,

  /// The document is shown.
  open,

  /// A save is running.
  saving,

  /// The helper crashed or hung; the document is gone (DPLH-2).
  stopped,

  /// The document could not be opened ([TomOfficeEditorController.error]).
  failed,

  /// Closed by [TomOfficeEditorController.close].
  closed,
}

/// Why a document is read-only.
enum TomOfficeReadOnlyReason {
  /// The host asked for it.
  host,

  /// The user's authorization grades the editor below `full`
  /// ([TomOfficeEditorController.setAuthorizationReadOnly]).
  notPermitted,

  /// The file cannot be written (permissions, a read-only volume).
  notWritable,

  /// Another LibreOffice holds its lock file.
  locked,

  /// The user cancelled the password to modify.
  passwordToModify,

  /// The file is password-protected (DPOE-3: read-only, *Save as copy*).
  passwordProtected,
}

/// A save that found the file on disk changed, or the file changed while it
/// was open.
@immutable
final class TomOfficeConflict {
  /// A conflict from its parts.
  const TomOfficeConflict({this.temporary, this.deleted = false});

  /// The temporary file the save wrote (kept for *keep mine* and *save as
  /// copy*); `null` when the conflict was found by
  /// [TomOfficeEditorController.checkExternal] before any save.
  final String? temporary;

  /// Whether the file is gone.
  final bool deleted;
}

/// The editor's current password question.
@immutable
final class TomOfficePasswordRequest {
  /// A request from its parts.
  const TomOfficePasswordRequest({
    required this.toModify,
    this.attempt = 1,
    this.place,
    this.rememberedDidNotFit = false,
    this.offersAfterOpen = false,
  });

  /// The password to modify (the cancel choice opens read-only), or the
  /// password to open.
  final bool toModify;

  /// The how-many-th time it is asked (a wrong password asks again, up to
  /// three times).
  final int attempt;

  /// Where the file is kept, when the host can remember its password
  /// ([TomOfficePasswordKeeper]): the prompt names it and offers *Remember in
  /// this document*; null: it offers nothing.
  final TomOfficePasswordPlace? place;

  /// Whether the password the host remembered was tried and did not fit: the
  /// prompt says so and offers to replace it.
  final bool rememberedDidNotFit;

  /// Whether the keeper of [place] offers to keep the password after the
  /// document opened ([TomOfficePasswordKeeper.offersAfterOpen]): the prompt
  /// names the place but offers no checkbox, and
  /// [TomOfficeEditorController.passwordSaveOffer] asks once it opened.
  final bool offersAfterOpen;
}

/// How a save ended.
enum TomOfficeSaveOutcome {
  /// Written and the original replaced.
  saved,

  /// The original changed on disk; [TomOfficeEditorController.conflict] is
  /// set and the temporary file kept.
  conflict,

  /// The helper or the file access failed; the original is untouched.
  failed,

  /// Nothing to do: no document, read-only, or a save already running.
  refused,
}

/// A notice the editor wants shown; the view hands it to
/// [TomOfficeEditorHost.notice].
@immutable
final class TomOfficeNotice {
  /// A notice from its parts.
  const TomOfficeNotice(this.message, {this.kind = 'info'});

  /// The text, in the words of the controller's scope (resolved when the
  /// notice is handed out).
  final String message;

  /// `info`, `warning` or `error`.
  final String kind;
}

/// Decodes a tile's pixels into an image.
typedef TomOfficeImageDecoder = Future<ui.Image> Function(
  Uint8List pixels,
  int width,
  int height,
  OfficePixelFormat format,
);

/// [ui.decodeImageFromPixels] for a tile.
Future<ui.Image> decodeOfficeTile(
  Uint8List pixels,
  int width,
  int height,
  OfficePixelFormat format,
) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    format == OfficePixelFormat.bgra
        ? ui.PixelFormat.bgra8888
        : ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

/// The zoom steps in percent (*fit width* is computed by the view).
const kOfficeZoomSteps = [50, 75, 100, 125, 150, 200, 300];

/// The edge of a tile in logical pixels.
const kOfficeTileSize = 256;

/// Twips per logical pixel at 100 % (1440 twips per inch, 96 px per inch).
const kTwipsPerPixel = 15.0;

/// The import options a CSV file opens with: comma, double quote, UTF-8,
/// from line 1 (LibreOfficeKit shows no import dialog).
const kCsvImportOptions = '44,34,76,1';

/// The export options a CSV file is saved with: the same, and token 7
/// (*quote all text cells*) off, so a round trip keeps the file's quoting.
const kCsvExportOptions = '44,34,76,1,,0,false';

/// What a host drives: open, save, undo, redo, the dirty state, external
/// changes. The view ([TomOfficeEditor]) draws it and forwards input to it.
class TomOfficeEditorController extends ChangeNotifier {
  /// A controller for [host]'s document. [readOnly] opens it read-only
  /// (the host's request; [setReadOnly] changes it). [pingInterval] and
  /// [hangTimeout] detect a hung helper; [decoder] turns tiles into images
  /// (tests may pass their own).
  ///
  /// [storage] is the storage hook: the file of the application's file
  /// system the document is read from and saved to (without it,
  /// [TomOfficeEditorHost.filePath] through [TomOfficeEditorHost.files]).
  /// [deviceFiles] keeps the working copy of a file without a local path
  /// and the recovery copy, written every [recoveryInterval] while the
  /// document has unsaved changes. [passwords] may supply a protected
  /// file's password.
  TomOfficeEditorController({
    required this.host,
    this.storage,
    this.deviceFiles,
    this.passwords,
    this.recoveryInterval = const Duration(minutes: 1),
    bool readOnly = false,
    this.language = 'en-US',
    this.pingInterval = const Duration(seconds: 5),
    this.hangTimeout = const Duration(seconds: 20),
    this.inputRepaintDelay = const Duration(milliseconds: 100),
    TomOfficeImageDecoder? decoder,
    TileCache? cache,
  }) : _hostReadOnly = readOnly,
       _decoder = decoder ?? decodeOfficeTile,
       tiles = cache ?? TileCache();

  /// The controller's words: `tom_office_editor`'s texts under the scope it
  /// was constructed in (the package's own at the root when that is no
  /// scope the package is mounted under).
  final TomTexts texts = TomTexts(tomOfficeEditorScopeFor(TomScope.current));

  /// The application.
  final TomOfficeEditorHost host;

  /// The storage hook, or `null`: the host's file path.
  final TomDocumentStorage? storage;

  /// The editor's files on this machine (working and recovery copies), or
  /// `null`: no working copy and no recovery copy.
  final TomOfficeDeviceFiles? deviceFiles;

  /// The host's passwords, or `null`: the user is asked.
  final TomOfficePasswords? passwords;

  /// How often the recovery copy is written while the document has unsaved
  /// changes.
  final Duration recoveryInterval;

  /// The load options' language.
  final String language;

  /// How often an open helper is pinged.
  final Duration pingInterval;

  /// How long a ping may go unanswered before the helper counts as hung.
  final Duration hangTimeout;

  /// How long after its own input the editor waits for a callback before it
  /// repaints the visible tiles anyway (LibreOffice 26.8.3.1 sends no
  /// `INVALIDATE_TILES` for edits; first spike, item 4).
  final Duration inputRepaintDelay;

  /// The cached tiles.
  final TileCache tiles;

  final TomOfficeImageDecoder _decoder;
  bool _hostReadOnly;

  /// Whether the document was loaded read-only (what `open` asked
  /// LibreOffice for): the host's request when the helper said hello.
  bool _loadedReadOnly = false;

  /// Whether LibreOffice holds the document read-only itself: loaded so at
  /// the host's request, or read-only on its own (`opened.readOnly`).
  bool _libreOfficeReadOnly = false;

  /// The part to show again once a reload for [setReadOnly] has opened the
  /// document.
  int? _reopenPart;

  TomOfficeHelperChannel? _channel;
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _closing = false;
  int _nextId = 1;

  // ---------------------------------------------------------------- state

  TomOfficeEditorState _state = TomOfficeEditorState.idle;

  /// Where the editor is.
  TomOfficeEditorState get state => _state;

  /// Detection's answer, once [open] ran.
  LibreOfficeInstallation? get installation => _installation;
  LibreOfficeInstallation? _installation;

  /// Why the document could not be opened ([TomOfficeEditorState.failed]),
  /// in the words of [texts].
  String? get error => _error?.resolve(texts);
  TomOfficeText? _error;

  /// Why the helper stopped ([TomOfficeEditorState.stopped]).
  String? get stopReason => _stopReason;
  String? _stopReason;

  /// The `hello` of the running helper.
  OfficeHello? get hello => _hello;
  OfficeHello? _hello;

  /// The document's type.
  OfficeDocType get docType => _docType;
  OfficeDocType _docType = OfficeDocType.other;

  /// The number of parts (sheets, slides, pages).
  int get parts => _parts;
  int _parts = 1;

  /// The parts' names.
  List<String> get partNames => _partNames;
  List<String> _partNames = const [];

  /// The part shown.
  int get currentPart => _currentPart;
  int _currentPart = 0;

  /// Whether the view offers a part switcher: spreadsheets and
  /// presentations with more than one part. A text document's parts are
  /// its pages, all on one surface.
  bool get hasPartSwitcher =>
      _parts > 1 &&
      (_docType == OfficeDocType.spreadsheet ||
          _docType == OfficeDocType.presentation ||
          _docType == OfficeDocType.drawing);

  /// The part tiles are rendered from: 0 for a text document, else
  /// [currentPart].
  int get tilePart => _docType == OfficeDocType.text ? 0 : _currentPart;

  /// The document's size in twips (the current part's).
  ({int width, int height}) get documentSize => _size;
  ({int width, int height}) _size = (width: 0, height: 0);

  /// Whether the document is read-only, and why: the host's request first,
  /// else the document's own reason.
  TomOfficeReadOnlyReason? get readOnlyReason => _hostReadOnly
      ? TomOfficeReadOnlyReason.host
      : _authorizationReadOnly
      ? TomOfficeReadOnlyReason.notPermitted
      : _readOnlyReason;

  /// The document's own reason, found when it opened.
  TomOfficeReadOnlyReason? _readOnlyReason;

  /// Whether the document is read-only.
  bool get isReadOnly => readOnlyReason != null;

  /// Whether the document is read-only while LibreOffice holds it writable:
  /// it had unsaved changes when [setReadOnly] came, or it was opened with a
  /// password or from a file that is not writable. Only the editor's guards
  /// keep it as it is, so besides dropping input they close LibreOffice's
  /// windows (dialogs such as Find & Replace, a cell's list), drop the
  /// input to them, refuse the commands that open one, drop drags that
  /// could move content (see [mouse]) and offer find through the editor's
  /// own find bar ([findText]). The helper is asked to set LibreOffice's
  /// view read-only too (`viewReadOnly`, LibreOfficeKit's
  /// `setViewReadOnly`), a second layer under the guards: LibreOffice
  /// 26.8.3.1 then refuses typed text, but not a click on a form field or
  /// a content control's check box, which still toggles it. That gap is
  /// accepted: a plain click goes through so that placing the cursor,
  /// following a link and selecting a shape keep working.
  bool get isGuardedReadOnly => isReadOnly && !_libreOfficeReadOnly;

  /// What the helper was last asked: LibreOffice's view read-only. False
  /// for a new helper.
  bool _viewReadOnly = false;

  /// False once this LibreOffice answered that it has no `setViewReadOnly`;
  /// the editor's guards then hold the document alone.
  bool _viewReadOnlyAvailable = true;

  /// Asks the helper for LibreOffice's view read-only while the document is
  /// [isGuardedReadOnly], and editable again when it no longer is.
  void _syncViewReadOnly() {
    if (_state != TomOfficeEditorState.open ||
        _closing ||
        _channel == null ||
        !_viewReadOnlyAvailable) {
      return;
    }
    final readOnly = isGuardedReadOnly;
    if (readOnly == _viewReadOnly) return;
    _viewReadOnly = readOnly;
    _send(OfficeViewReadOnly(readOnly: readOnly));
  }

  /// Whether the host asks for the document read-only.
  bool get readOnlyRequested => _hostReadOnly;

  /// Whether the user's authorization holds the document read-only
  /// ([setAuthorizationReadOnly]).
  bool get authorizationReadOnly => _authorizationReadOnly;
  bool _authorizationReadOnly = false;

  /// Whether the document is to be loaded read-only: the host asks for it
  /// or the user's authorization does.
  bool get _requestedReadOnly => _hostReadOnly || _authorizationReadOnly;

  /// The user's authorization grades the editor (`editor.officeEditor`)
  /// below `full`, or no longer does: [TomOfficeEditor] calls it from its
  /// grade. The document is held as with [setReadOnly], beside the host's
  /// request; its reason is [TomOfficeReadOnlyReason.notPermitted] unless
  /// the host asks too.
  void setAuthorizationReadOnly(bool readOnly) {
    if (readOnly == _authorizationReadOnly) return;
    officeTrail('authorization read-only: $readOnly');
    _authorizationReadOnly = readOnly;
    _heldPress = null;
    _closeWindowsWhileGuarded();
    notifyListeners();
    _loadInRequestedMode();
    _syncViewReadOnly();
  }

  /// The host asks for the document read-only, or no longer does (Forge:
  /// the user's authorization grades the editor `read`). The edit guards
  /// follow at once. An open document without unsaved changes is loaded
  /// again in that mode, so LibreOffice itself refuses edits (its dialogs,
  /// dragging text) or takes them again; the part shown stays. One with
  /// unsaved changes stays loaded as it is and is held by the editor's
  /// guards ([isGuardedReadOnly]) and LibreOffice's view is set read-only:
  /// its input is dropped, LibreOffice's windows are closed, saving is
  /// refused, and its changes are there again when the request ends.
  void setReadOnly(bool readOnly) {
    if (readOnly == _hostReadOnly) return;
    officeTrail('host read-only: $readOnly');
    _hostReadOnly = readOnly;
    _heldPress = null;
    _closeWindowsWhileGuarded();
    notifyListeners();
    _loadInRequestedMode();
    _syncViewReadOnly();
  }

  /// Loads the open document again when it was loaded in another read-only
  /// mode than the host asks for and has no unsaved changes.
  void _loadInRequestedMode() {
    if (_state != TomOfficeEditorState.open ||
        _channel == null ||
        _loadedReadOnly == _requestedReadOnly ||
        _dirty) {
      return;
    }
    officeTrail(
      'reloading ${_requestedReadOnly ? 'read-only' : 'for editing'}',
    );
    _reopenPart = _currentPart;
    unawaited(_restart());
  }

  /// Who holds the lock file, when another LibreOffice does.
  String? get lockedBy => _lockedBy;
  String? _lockedBy;

  /// Whether the document was opened with a password.
  bool get isPasswordProtected => _openedWithPassword;
  bool _openedWithPassword = false;

  /// The current password question ([TomOfficeEditorState.password]).
  TomOfficePasswordRequest? get passwordRequest => _passwordRequest;
  TomOfficePasswordRequest? _passwordRequest;

  /// The open conflict with the file on disk.
  TomOfficeConflict? get conflict => _conflict;
  TomOfficeConflict? _conflict;

  /// Whether the file was deleted while open; the next save recreates it.
  bool get fileDeleted => _fileDeleted;
  bool _fileDeleted = false;

  /// The revision the document was read at, or last saved at.
  TomFileRevision? get revision => _revision;
  TomFileRevision? _revision;

  /// `.uno:ModifiedStatus`, or a restored recovery copy not saved yet.
  bool get isDirty => _dirty || _restoredUnsaved;
  bool _dirty = false;

  /// Whether the document is a restored recovery copy that was not saved
  /// yet: LibreOffice reads it as unmodified, the file is not.
  bool _restoredUnsaved = false;

  /// `.uno:Undo` enabled.
  bool get canUndo => _canUndo;
  bool _canUndo = false;

  /// `.uno:Redo` enabled.
  bool get canRedo => _canRedo;
  bool _canRedo = false;

  // ------------------------------------------------------------- storage

  /// The path the save rules ([_files]) take: the host's file, the
  /// storage's local path, or its path in the file system.
  late String _path;

  /// The save rules over [_path].
  late TomBinaryFiles _files;

  /// The path LibreOffice opens: [_path], the working copy, or a restored
  /// recovery copy.
  String? _helperPath;

  /// Whether the file could be written when it was read: taken before the
  /// helper opens it, since LibreOffice on Windows holds an open document
  /// with a sharing lock that makes it look unwritable.
  bool _writable = false;

  /// Whether the document is a working copy of a file without a local path.
  bool get usesWorkingCopy => _workingCopy;
  bool _workingCopy = false;

  /// The file's name, for the device files.
  String get _fileName => storage?.name ?? host.name;

  /// The id [deviceFiles] and [passwords] know the document by.
  String get documentId =>
      storage?.documentId ?? Uri.file(host.filePath).toString();

  /// The recovery copy of unsaved changes found on open or after the helper
  /// stopped; the view offers to restore it.
  TomOfficeRecoveryCopy? get recovery => _recovery;
  TomOfficeRecoveryCopy? _recovery;

  /// The recovery copy to open instead of the file ([restoreRecovery]).
  TomOfficeRecoveryCopy? _restoring;

  Timer? _recoveryTimer;
  bool _recoveryWriting = false;

  /// The *untested version* notice of the LibreOffice in use, shown in the
  /// first editor that opens with that version, in the words of [texts];
  /// `null` once dismissed or when the version is the tested one.
  String? get untestedNotice => _untestedNotice?.resolve(texts);
  TomOfficeText? _untestedNotice;

  /// The LibreOffice versions whose notice was shown in this process.
  static final _untestedNoticesShown = <String>{};

  /// Dismisses [untestedNotice].
  void dismissUntestedNotice() {
    if (_untestedNotice == null) return;
    _untestedNotice = null;
    notifyListeners();
  }

  /// The other `STATE_CHANGED` values by command (`.uno:Bold` → `true`).
  Map<String, String> get commandStates => Map.unmodifiable(_states);
  final _states = <String, String>{};

  /// Progress of a load or a long save, 0–100; `null` when none runs.
  int? get progress => _progress;
  int? _progress;

  /// The caret, in twips, or `null`.
  OfficeTwipRect? get cursor => _cursorVisible ? _cursor : null;
  OfficeTwipRect? _cursor;
  bool _cursorVisible = true;

  /// The text selection's rectangles.
  List<OfficeTwipRect> get selection => _selection;
  List<OfficeTwipRect> _selection = const [];

  /// The selection's start and end handles.
  OfficeTwipRect? get selectionStart => _selectionStart;
  OfficeTwipRect? _selectionStart;

  /// See [selectionStart].
  OfficeTwipRect? get selectionEnd => _selectionEnd;
  OfficeTwipRect? _selectionEnd;

  /// A selected shape's frame.
  OfficeTwipRect? get graphicSelection => _graphic;
  OfficeTwipRect? _graphic;

  /// The spreadsheet's cell cursor.
  OfficeCellCursor? get cellCursor => _cellCursor;
  OfficeCellCursor? _cellCursor;

  /// The spreadsheet cell's content (`CELL_FORMULA`).
  String get cellFormula => _cellFormula;
  String _cellFormula = '';

  /// The cell's address (`CELL_ADDRESS`).
  String get cellAddress => _cellAddress;
  String _cellAddress = '';

  /// LibreOffice's pointer name (`MOUSE_POINTER`): `text`, `hand`, ….
  String get mousePointer => _mousePointer;
  String _mousePointer = 'default';

  /// The context menu LibreOffice asks to show, or `null`.
  List<OfficeContextMenuEntry>? get contextMenu => _contextMenu;
  List<OfficeContextMenuEntry>? _contextMenu;

  /// Dismisses [contextMenu] (the view showed it).
  void contextMenuShown() => _contextMenu = null;

  final _notices = StreamController<TomOfficeNotice>.broadcast();

  /// Notices to show; the view hands them to the host.
  Stream<TomOfficeNotice> get notices => _notices.stream;

  /// Counts tile arrivals: the view repaints on it.
  final ValueNotifier<int> tileRevision = ValueNotifier(0);

  void _setState(TomOfficeEditorState next) {
    if (_state == next) return;
    officeTrail('state ${_state.name} -> ${next.name}');
    _state = next;
    notifyListeners();
  }

  void _notice(TomOfficeText message, {String kind = 'info'}) {
    officeTrail('notice $kind');
    if (!_notices.isClosed) {
      _notices.add(TomOfficeNotice(message.resolve(texts), kind: kind));
    }
  }

  // -------------------------------------------------------------- opening

  /// Whether the file is a CSV file (opened and saved with explicit filter
  /// options, DPOE-2).
  bool get isCsv =>
      (storage?.name ?? host.filePath).toLowerCase().endsWith('.csv');

  int _reopenBudget = 1;

  /// Opens the document: detection must be `found`; the file is read (a
  /// working copy written when it has no local path) and its revision
  /// taken, a helper started, `open` sent after its `hello`. A recovery copy
  /// left by an earlier session is offered ([recovery]).
  Future<void> open() async {
    _installation = host.helper.installation;
    if (!_installation!.isUsable) {
      officeTrail('detection ${_installation!.state.name}: not starting');
      _setState(TomOfficeEditorState.unavailable);
      return;
    }
    _checkUntestedVersion(_installation!);
    _closing = false;
    _error = null;
    _stopReason = null;
    _hangReason = null;
    _conflict = null;
    _fileDeleted = false;
    _passwordRequest = null;
    _openedWithPassword = false;
    _hostPassword = null;
    _hostPasswordTried.clear();
    _typedPending = null;
    _typedPasswords = null;
    _passwordSaveOffer = null;
    _restoredUnsaved = false;
    _readOnlyReason = null;
    _resetView();
    _setState(TomOfficeEditorState.opening);
    try {
      if (!await _readDocument()) return;
      final restoring = _restoring;
      if (restoring == null) {
        await _findRecovery();
      } else {
        // A working copy of it: the recovery copy itself is replaced by the
        // next one while the document is open.
        final device = deviceFiles!;
        _helperPath = await device.writeWorkingCopy(
          documentId,
          _fileName,
          await device.readBytes(restoring.path),
        );
        officeTrail('opening the recovery copy');
      }
      final channel = await host.helper.start(documentPath: _helperPath!);
      if (_closing) {
        unawaited(channel.close());
        return;
      }
      _channel = channel;
      _subscriptions
        ..add(channel.events.listen(_onEvent, onError: _onStreamError))
        ..add(channel.log.listen((line) => officeTrail('helper: $line')));
      unawaited(channel.exit.then(_onExit));
    } catch (e, s) {
      officeReport(e, s, 'starting the helper');
      _fail(
        TomOfficeText(
          'errors.startFailedMessage.text',
          params: {'error': '$e'},
        ),
      );
    }
  }

  /// Sets [untestedNotice] for [installation]'s version, the first time an
  /// editor of this process opens with it.
  void _checkUntestedVersion(LibreOfficeInstallation installation) {
    final version = installation.version;
    if (version == null || _untestedNoticesShown.contains(version)) return;
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.macOS => TomToolPlatform.macos,
      TargetPlatform.linux => TomToolPlatform.linux,
      TargetPlatform.windows => TomToolPlatform.windows,
      _ => null,
    };
    if (platform == null) return;
    final tool = TomLibreOfficeTool.standard;
    if (tool.versionStatus(version, platform) !=
        TomVersionStatus.newerUntested) {
      return;
    }
    _untestedNoticesShown.add(version);
    _untestedNotice = TomOfficeText(
      'untested.untestedVersionText.label',
      params: {'version': version, 'tested': tool.minimumVersion(platform)},
    );
  }

  /// Forgets which versions' notice was shown (tests).
  @visibleForTesting
  static void resetUntestedNotices() => _untestedNoticesShown.clear();

  /// Resolves the storage, takes the revision and, for a file without a
  /// local path, writes the working copy. False when the open failed.
  Future<bool> _readDocument() async {
    final storage = this.storage;
    _workingCopy = storage != null && storage.needsWorkingCopy;
    if (storage == null || !storage.needsWorkingCopy) {
      _path = storage?.localPath ?? host.filePath;
      _files = host.files;
      _helperPath = _path;
      _revision = await _files.revisionOf(_path);
      if (_revision == null) {
        _fail(
          TomOfficeText(
            'errors.missingFileMessage.text',
            params: {'name': host.name},
          ),
        );
        return false;
      }
      _writable = await _files.isWritable(_path);
      return true;
    }
    final device = deviceFiles;
    if (device == null) {
      _fail(
        TomOfficeText(
          'errors.noWorkingCopyMessage.text',
          params: {'name': host.name},
        ),
      );
      return false;
    }
    _path = storage.path;
    _files = TomFileSystemBinaryFiles(storage.fileSystem);
    if (!await storage.fileSystem.exists(storage.uri)) {
      _fail(
        TomOfficeText(
          'errors.missingFileMessage.text',
          params: {'name': host.name},
        ),
      );
      return false;
    }
    final content = await storage.fileSystem.read(storage.uri);
    _revision = content.revision;
    _writable = await _files.isWritable(_path);
    _helperPath = await device.writeWorkingCopy(
      documentId,
      _fileName,
      content.bytes,
    );
    officeTrail('working copy written (${content.bytes.length} bytes)');
    return true;
  }

  void _resetView() {
    tiles.clear();
    _pendingTiles.clear();
    _tileIds.clear();
    _staleSince.clear();
    _askedAt.clear();
    _visible = const {};
    _cursor = null;
    _selection = const [];
    _selectionStart = _selectionEnd = null;
    _graphic = null;
    _cellCursor = null;
    _cellFormula = '';
    _cellAddress = '';
    _contextMenu = null;
    _heldPress = null;
    _findNotFound = false;
    _progress = null;
    _states.clear();
    _fonts = null;
    _styleFamilies = null;
    _lastWindow = null;
    for (final w in _windows.values) {
      w.image?.dispose();
    }
    _windows.clear();
    _windowPaints.clear();
    _dirty = _canUndo = _canRedo = false;
    _viewReadOnly = false;
  }

  void _fail(TomOfficeText message) {
    _error = message;
    _setState(TomOfficeEditorState.failed);
  }

  void _send(OfficeHelperCommand command) {
    final channel = _channel;
    if (channel == null) return;
    switch (command) {
      case OfficeRenderTile():
        _tilesRequested++;
      case OfficePassword():
        officeTrail('-> password <redacted>');
      case OfficeKey(:final type, :final keyCode):
        officeTrail('-> key ${type.name} $keyCode');
      case OfficeTextInput(:final type, :final text):
        officeTrail('-> textInput ${type.name} (${text.length} chars)');
      case OfficePaste(:final mimeType, :final data):
        officeTrail('-> paste $mimeType (${data.length} chars)');
      case OfficeUno(:final id, :final command, :final args):
        // The command, never its arguments (they may hold typed text).
        officeTrail('-> uno #$id $command (${args.length})');
      default:
        officeTrail(
          '-> ${command.messageType.name}'
          '${command is OfficeRequest ? ' #${(command as OfficeRequest).id}' : ''}',
        );
    }
    try {
      channel.send(command);
    } catch (e, s) {
      officeReport(e, s, 'sending ${command.messageType.name}');
    }
  }

  void _onEvent(OfficeHelperEvent event) {
    try {
      _handle(event);
    } catch (e, s) {
      officeReport(e, s, 'handling ${event.messageType.name}');
    }
  }

  void _onStreamError(Object error, StackTrace stack) {
    officeReport(error, stack, 'reading the helper');
    _channel?.kill();
  }

  void _handle(OfficeHelperEvent event) {
    switch (event) {
      case OfficeTile():
        _tilesReceived++;
      case OfficeCallback(:final type, :final payload):
        officeTrail('<- callback $type (${payload.length})');
      default:
        officeTrail('<- ${event.messageType.name}');
    }
    switch (event) {
      case OfficeHello():
        _onHello(event);
      case OfficeOpened():
        unawaited(_onOpened(event));
      case OfficePasswordNeeded(:final toModify):
        _onPasswordNeeded(toModify);
      case OfficeTile():
        unawaited(_onTile(event));
      case OfficeCallback():
        _onCallback(event);
      case OfficeClipboard(:final id, :final data):
        _clipboardWaiters.remove(id)?.complete(data);
      case OfficeSaved(:final id):
        _saveWaiters.remove(id)?.complete(event);
      case OfficeValues(:final id, :final json):
        _valueWaiters.remove(id)?.complete(json);
      case OfficePong(:final id):
        if (id == _pingId) _pingOpen = false;
      case OfficeWindowOpened():
        _onWindowOpened(event);
      case OfficeWindowChanged():
        _onWindowChanged(event);
      case OfficeWindowPixels():
        unawaited(_onWindowPixels(event));
      case OfficeJsDialog(:final json):
        // Only a LibreOffice with JSON dialogs sends it; this one shows
        // its dialogs as windows (no form builder: spike item 8).
        _jsDialogs++;
        officeTrail('jsDialog ${json.length} bytes not shown ($_jsDialogs)');
      case OfficeError(:final id, :final code, :final message):
        _onError(id, code, message);
      case OfficeClosed():
        break;
    }
  }

  void _onHello(OfficeHello hello) {
    try {
      OfficeProtocolCodec.checkHello(hello);
    } on OfficeProtocolVersionMismatch catch (e) {
      _fail(
        TomOfficeText('errors.protocolMessage.text', params: {'error': '$e'}),
      );
      unawaited(_channel?.close());
      return;
    }
    _hello = hello;
    _loadedReadOnly = _requestedReadOnly;
    _send(
      OfficeOpen(
        path: _helperPath!,
        readOnly: _loadedReadOnly,
        language: language,
        filterOptions: isCsv ? kCsvImportOptions : '',
      ),
    );
  }

  Future<void> _onOpened(OfficeOpened opened) async {
    _docType = opened.docType;
    _parts = opened.parts < 1 ? 1 : opened.parts;
    _partNames = opened.partNames;
    _currentPart = opened.currentPart;
    _size = (width: opened.width, height: opened.height);
    _lockedBy = opened.lockedBy;
    _openedWithPassword = _passwordRequest != null;
    final askedToModify = _passwordRequest?.toModify ?? false;
    _passwordRequest = null;
    _passwordOpened();
    _offerToSavePasswords();
    final writable = _writable;
    // The host's request is not the document's own reason: it is
    // [readOnlyReason]'s first, and may end while the document is open.
    _libreOfficeReadOnly = opened.readOnly || _loadedReadOnly;
    _readOnlyReason = switch (true) {
      _ when opened.lockedBy != null => TomOfficeReadOnlyReason.locked,
      _ when askedToModify && opened.readOnly =>
        TomOfficeReadOnlyReason.passwordToModify,
      _ when _openedWithPassword => TomOfficeReadOnlyReason.passwordProtected,
      _ when !writable => TomOfficeReadOnlyReason.notWritable,
      _ when opened.readOnly && !_loadedReadOnly =>
        TomOfficeReadOnlyReason.locked,
      _ => null,
    };
    // The file changed during the load: read it again.
    final now = await _files.revisionOf(_path);
    final before = _revision;
    if (now != null &&
        before != null &&
        !now.sameContent(before) &&
        _reopenBudget > 0) {
      _reopenBudget--;
      officeTrail('file changed during the load: reopening');
      _revision = now;
      await _restart();
      return;
    }
    _revision = now ?? before;
    if (_restoring != null) {
      // The recovery copy is the document now; it stays until a save or a
      // discard, and the file still lacks its changes.
      _restoring = null;
      _recovery = null;
      _restoredUnsaved = true;
      officeTrail('recovery copy restored');
      host.historyChanged();
    }
    _setState(TomOfficeEditorState.open);
    _startPing();
    _startRecovery();
    final part = _reopenPart;
    _reopenPart = null;
    if (part != null) setPart(part);
    notifyListeners();
    // The request changed while the document was loading.
    _loadInRequestedMode();
    _syncViewReadOnly();
  }

  void _onError(int? id, String code, String message) {
    officeTrail('<- error $code');
    if (id != null) {
      _saveWaiters
          .remove(id)
          ?.complete(OfficeSaved(id: id, ok: false, error: '$code: $message'));
      _clipboardWaiters.remove(id)?.completeError(message);
      _valueWaiters.remove(id)?.completeError(message);
      final key = _tileIds.remove(id);
      if (key != null) _pendingTiles.remove(key);
    }
    switch (code) {
      case 'jsonDialogsUnavailable':
        _jsonDialogs = false;
        _dialogMode = TomOfficeDialogMode.window;
        officeTrail('JSON dialogs refused: windows');
        _notice(
          const TomOfficeText('notices.windowDialogsMessage.text'),
          kind: 'warning',
        );
        notifyListeners();
      case 'viewReadOnlyUnavailable':
        // The guards hold the document alone; nothing for the user.
        _viewReadOnlyAvailable = false;
        officeTrail('setViewReadOnly refused: the guards hold alone');
      case 'passwordCancelled':
        _fail(
          TomOfficeText(
            'errors.noPasswordMessage.text',
            params: {'name': host.name},
          ),
        );
      case 'loadFailed':
        _fail(
          TomOfficeText(
            'errors.openFailedMessage.text',
            params: {'name': host.name, 'error': message},
          ),
        );
      default:
        if (_state == TomOfficeEditorState.opening) {
          _fail(
            TomOfficeText(
              'errors.openFailedMessage.text',
              params: {'name': host.name, 'error': message},
            ),
          );
        } else if (id == null) {
          // LibreOffice's own message.
          _notice(TomOfficeText.literal(message), kind: 'error');
        }
    }
  }

  // ----------------------------------------------------------- passwords

  /// The kind of the host's password last sent (`true`: to modify), until
  /// LibreOffice answers whether it fitted.
  bool? _hostPassword;

  /// The kinds the host was asked for since the open.
  final _hostPasswordTried = <bool>{};

  /// The password the user typed last, until it opened the document.
  TomOfficeTypedPassword? _typedPending;

  /// Whether the host is to keep [_typedPending] once it opened the document.
  bool _rememberPending = false;

  /// The host's password of each kind that did not fit since the open.
  final _hostPasswordStale = <bool>{};

  /// The passwords the user typed that opened the document (to open, then
  /// to modify), kept in memory while it is open: the host asks for them to
  /// offer to remember them. Empty when none was typed.
  List<TomOfficeTypedPassword> get typedPasswords =>
      List.unmodifiable(_typedPasswords ?? const <TomOfficeTypedPassword>[]);
  List<TomOfficeTypedPassword>? _typedPasswords;
  set _typedPassword(TomOfficeTypedPassword? typed) =>
      _typedPasswords = typed == null ? null : [...?_typedPasswords, typed];

  /// LibreOffice asks for a password: the host's first (once per kind),
  /// then the user, up to three times.
  void _onPasswordNeeded(bool toModify) {
    // The host's password of this kind was sent and is asked for again: it
    // did not fit.
    if (_hostPassword == toModify) _hostPasswordStale.add(toModify);
    // A password of the other kind was asked before: it fitted.
    _settlePasswords(fittedUnless: toModify);
    final hostPasswords = passwords;
    if (hostPasswords != null && _hostPasswordTried.add(toModify)) {
      unawaited(_askHost(hostPasswords, toModify));
      return;
    }
    final previous = _passwordRequest;
    final attempt = previous == null || previous.toModify != toModify
        ? 1
        : previous.attempt + 1;
    if (attempt > 3) {
      _passwordRequest = null;
      _send(const OfficePassword(password: null));
      return;
    }
    // Why: a keeper is no subtype of the declared type, so the local is an
    // Object for `is` to promote it.
    final Object? keeper = passwords;
    final place = keeper is TomOfficePasswordKeeper
        ? keeper.placeOf(documentId)
        : null;
    _passwordRequest = TomOfficePasswordRequest(
      toModify: toModify,
      attempt: attempt,
      place: place,
      rememberedDidNotFit: _hostPasswordStale.contains(toModify),
      offersAfterOpen:
          place != null &&
          keeper is TomOfficePasswordKeeper &&
          keeper.offersAfterOpen,
    );
    _setState(TomOfficeEditorState.password);
    notifyListeners();
  }

  /// Settles the host's password and the typed one sent last: of another
  /// kind than [fittedUnless] they fitted (LibreOffice moved on), of the
  /// same kind they did not (it asks again). `null`: the document opened.
  void _settlePasswords({required bool? fittedUnless}) {
    final hostKind = _hostPassword;
    if (hostKind != null) {
      _hostPassword = null;
      final fitted = hostKind != fittedUnless;
      officeTrail('host password ${fitted ? 'fitted' : 'did not fit'}');
      passwords?.passwordFitted(documentId, toModify: hostKind, fitted: fitted);
    }
    final typed = _typedPending;
    if (typed != null) {
      _typedPending = null;
      final remember = _rememberPending;
      _rememberPending = false;
      if (typed.toModify != fittedUnless) {
        _typedPassword = typed;
        if (remember) unawaited(_remember(typed));
      }
    }
  }

  /// Has the host keep [typed], which opened the document.
  Future<void> _remember(TomOfficeTypedPassword typed) async {
    // Why: a keeper is no subtype of the declared type, so the local is an
    // Object for `is` to promote it.
    final Object? keeper = passwords;
    if (keeper is! TomOfficePasswordKeeper) return;
    try {
      await keeper.remember(
        documentId,
        password: typed.password,
        toModify: typed.toModify,
      );
      _hostPasswordStale.remove(typed.toModify);
      officeTrail('password remembered by the host');
    } catch (e, s) {
      officeReport(e, s, 'having the host remember the password');
    }
  }

  /// The document opened: every password sent fitted.
  void _passwordOpened() => _settlePasswords(fittedUnless: null);

  /// Where a keeper that [TomOfficePasswordKeeper.offersAfterOpen] offers to
  /// save the passwords the user typed ([typedPasswords]) that opened the
  /// document: the editor shows a bar with *Save* ([savePasswords]), *Never
  /// for this file* ([neverSavePasswords]) and *Not now*
  /// ([dismissPasswordSaveOffer]). `null`: nothing is offered (no password
  /// typed, a keeper that offers in the prompt, or no place for the file).
  TomOfficePasswordPlace? get passwordSaveOffer => _passwordSaveOffer;
  TomOfficePasswordPlace? _passwordSaveOffer;

  /// Sets [passwordSaveOffer] once the document opened with typed passwords
  /// and the keeper that names a place for it offers after the open.
  void _offerToSavePasswords() {
    // Why: a keeper is no subtype of the declared type, so the local is an
    // Object for `is` to promote it.
    final Object? keeper = passwords;
    if (keeper is! TomOfficePasswordKeeper || typedPasswords.isEmpty) return;
    // Read right after the place, as offersAfterOpen asks.
    final place = keeper.placeOf(documentId);
    if (place == null || !keeper.offersAfterOpen) return;
    _passwordSaveOffer = place;
    officeTrail('offering to save the password');
  }

  /// *Save*: the keeper keeps every password the user typed that opened the
  /// document (to open, then to modify).
  Future<void> savePasswords() async {
    if (_passwordSaveOffer == null) return;
    _passwordSaveOffer = null;
    notifyListeners();
    for (final typed in typedPasswords) {
      await _remember(typed);
    }
  }

  /// *Never for this file*: the keeper is told not to offer for this document
  /// again ([TomOfficePasswordKeeper.neverFor]); nothing is kept.
  Future<void> neverSavePasswords() async {
    if (_passwordSaveOffer == null) return;
    _passwordSaveOffer = null;
    notifyListeners();
    final Object? keeper = passwords;
    if (keeper is! TomOfficePasswordKeeper) return;
    try {
      await keeper.neverFor(documentId);
      officeTrail('the host keeps no password for this file');
    } catch (e, s) {
      officeReport(e, s, 'telling the host not to keep the password');
    }
  }

  /// *Not now*: the offer goes; nothing is kept or told.
  void dismissPasswordSaveOffer() {
    if (_passwordSaveOffer == null) return;
    _passwordSaveOffer = null;
    notifyListeners();
  }

  /// Tells a keeper that a save of the document has been written
  /// ([TomOfficePasswordKeeper.saved]); a failure is reported, the save
  /// stands.
  Future<void> _tellSaved() async {
    final Object? keeper = passwords;
    if (keeper is! TomOfficePasswordKeeper) return;
    try {
      await keeper.saved(documentId);
    } catch (e, s) {
      officeReport(e, s, 'telling the host the document was saved');
    }
  }

  /// Asks the host for the password; sends it, or asks the user.
  Future<void> _askHost(TomOfficePasswords hostPasswords, bool toModify) async {
    String? supplied;
    try {
      supplied = await hostPasswords.passwordFor(
        documentId,
        toModify: toModify,
      );
    } catch (e, s) {
      officeReport(e, s, 'asking the host for the password');
    }
    if (_channel == null || _state != TomOfficeEditorState.opening) return;
    if (supplied == null) {
      _onPasswordNeeded(toModify);
      return;
    }
    officeTrail('-> the host\'s password');
    _hostPassword = toModify;
    // Attempt 0: the user's first attempt after it is 1.
    _passwordRequest = TomOfficePasswordRequest(toModify: toModify, attempt: 0);
    _send(OfficePassword(password: supplied));
  }

  /// Answers [passwordRequest] with [password] (kept in memory for
  /// [typedPasswords] once it opened the document, never written by the
  /// editor); `null` cancels: the open fails, or (a password to modify) the
  /// document opens read-only. [remember]: the host keeps the password once
  /// it opened the document (offered when the request has a
  /// [TomOfficePasswordRequest.place] and its keeper does not offer after
  /// the open: then [passwordSaveOffer] asks instead).
  void answerPassword(String? password, {bool remember = false}) {
    if (_state != TomOfficeEditorState.password) return;
    final request = _passwordRequest;
    _typedPending = password == null || request == null
        ? null
        : TomOfficeTypedPassword(
            password: password,
            toModify: request.toModify,
          );
    _rememberPending =
        remember &&
        _typedPending != null &&
        request?.place != null &&
        !request!.offersAfterOpen;
    _setState(TomOfficeEditorState.opening);
    _send(OfficePassword(password: password));
  }

  // ------------------------------------------------------- helper ending

  void _onExit(TomOfficeHelperExit exit) {
    officeTrail(
      'helper exit: $exit${exit.stderrTail.isEmpty ? '' : ' | ${exit.stderrTail}'}',
    );
    _stopPing();
    final wasClosing = _closing;
    _channel = null;
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    // The save's error is shown in the save's notice.
    final failedSave = OfficeSaved(
      id: -1,
      ok: false,
      error: texts.text('notices.helperStoppedMessage.text'),
    );
    for (final w in _saveWaiters.values) {
      w.complete(failedSave);
    }
    _saveWaiters.clear();
    for (final w in _clipboardWaiters.values) {
      w.completeError(StateError('LibreOffice stopped'));
    }
    _clipboardWaiters.clear();
    for (final w in _valueWaiters.values) {
      w.completeError(StateError('LibreOffice stopped'));
    }
    _valueWaiters.clear();
    for (final w in _windows.values) {
      w.image?.dispose();
    }
    _windows.clear();
    _windowPaints.clear();
    _windowPainting.clear();
    _windowDirty.clear();
    windowRevision.value++;
    if (wasClosing) return;
    switch (_state) {
      case TomOfficeEditorState.failed:
      case TomOfficeEditorState.closed:
      case TomOfficeEditorState.unavailable:
        return;
      case TomOfficeEditorState.opening:
      case TomOfficeEditorState.password:
        _fail(
          TomOfficeText(
            'errors.stoppedOpeningMessage.text',
            params: {'name': host.name, 'exit': '$exit'},
          ),
        );
        return;
      default:
        _stopReason = exit.reason ?? 'exit ${exit.code}';
        final wasDirty = isDirty || _canUndo || _canRedo;
        _dirty = _canUndo = _canRedo = false;
        _restoredUnsaved = false;
        _stopRecovery();
        _setState(TomOfficeEditorState.stopped);
        if (wasDirty) host.historyChanged();
        host.historyChanged();
        // The unsaved changes the last recovery copy holds are offered.
        unawaited(_findRecovery());
    }
  }

  // ------------------------------------------------------ recovery copy

  void _startRecovery() {
    _recoveryTimer?.cancel();
    if (deviceFiles == null) return;
    _recoveryTimer = Timer.periodic(
      recoveryInterval,
      (_) => unawaited(writeRecovery()),
    );
  }

  void _stopRecovery() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  /// Writes the recovery copy now when the document has unsaved changes
  /// (the timer calls it every [recoveryInterval]): the helper writes a copy
  /// without taking ownership, so the document stays where it is and
  /// modified. Answers whether a copy was written.
  Future<bool> writeRecovery() async {
    final device = deviceFiles;
    if (device == null ||
        _recoveryWriting ||
        _state != TomOfficeEditorState.open ||
        !isDirty ||
        isReadOnly) {
      return false;
    }
    _recoveryWriting = true;
    try {
      final target = await device.recoveryTarget(documentId, _fileName);
      final saved = await _helperSave(target, takeOwnership: false);
      if (!saved.ok) {
        officeTrail('recovery copy failed: ${saved.error}');
        return false;
      }
      await device.commitRecovery(documentId);
      officeTrail('recovery copy written');
      return true;
    } catch (e, s) {
      officeReport(e, s, 'writing the recovery copy');
      return false;
    } finally {
      _recoveryWriting = false;
    }
  }

  /// Looks for a recovery copy of the document and offers it.
  Future<void> _findRecovery() async {
    final device = deviceFiles;
    if (device == null) return;
    try {
      final copy = await device.recoveryCopy(documentId);
      if (copy == null) return;
      officeTrail('recovery copy found');
      _recovery = copy;
      notifyListeners();
    } catch (e, s) {
      officeReport(e, s, 'looking for the recovery copy');
    }
  }

  Future<void> _removeRecovery() async {
    _recovery = null;
    final device = deviceFiles;
    if (device == null) return;
    try {
      await device.removeRecovery(documentId);
    } catch (e, s) {
      officeReport(e, s, 'removing the recovery copy');
    }
  }

  /// Opens the [recovery] copy in place of the file: the document then has
  /// the unsaved changes, and a save writes them to the file.
  Future<void> restoreRecovery() async {
    final copy = _recovery;
    if (copy == null) return;
    officeTrail('restoring the recovery copy');
    _restoring = copy;
    await _restart();
  }

  /// Discards the [recovery] copy.
  Future<void> discardRecovery() async {
    if (_recovery == null) return;
    officeTrail('recovery copy discarded');
    await _removeRecovery();
    notifyListeners();
  }

  // ---------------------------------------------------------- hang check

  Timer? _pingTimer;
  int _pingId = 0;
  bool _pingOpen = false;
  int _pingTicks = 0;

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(pingInterval, (_) => _ping());
  }

  void _stopPing() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _pingOpen = false;
  }

  void _ping() {
    if (_channel == null) return;
    // A save may block the helper's loop as long as it takes; so may a
    // modal command. Only an idle document is checked.
    if (_state != TomOfficeEditorState.open) return;
    if (_pingOpen) {
      // Counted in ping intervals, not wall time (timers are what a test
      // drives).
      _pingTicks++;
      if (pingInterval * _pingTicks >= hangTimeout) {
        officeTrail('hang: no pong in ${hangTimeout.inSeconds} s');
        _hangReason = TomOfficeText(
          'stopped.hangText.label',
          params: {'seconds': hangTimeout.inSeconds},
        );
        _channel?.kill();
      }
      return;
    }
    _pingId = _nextId++;
    _pingOpen = true;
    _pingTicks = 0;
    _send(OfficePing(id: _pingId));
  }

  TomOfficeText? _hangReason;

  // ----------------------------------------------------------- callbacks

  bool _inputPending = false;
  Timer? _inputTimer;

  /// Records that the editor sent input: the visible tiles are repainted at
  /// the next cursor, state, cell or size callback, or after
  /// [inputRepaintDelay].
  void _markInput() {
    _inputPending = true;
    _inputTimer?.cancel();
    _inputTimer = Timer(inputRepaintDelay, _repaintAfterInput);
  }

  void _repaintAfterInput() {
    if (!_inputPending) return;
    _inputPending = false;
    _inputTimer?.cancel();
    _invalidate(tilePart, null);
  }

  void _invalidate(int? part, OfficeTwipRect? rect) {
    final marked = tiles.invalidate(
      part,
      rect == null ? null : (x: rect.x, y: rect.y, w: rect.w, h: rect.h),
      tileTwips,
    );
    if (marked.isEmpty) return;
    _invalidation++;
    for (final key in marked) {
      _staleSince[key] = _invalidation;
    }
    _requestTiles(_nearestCursorFirst(_visible.where(marked.contains)));
    tileRevision.value++;
  }

  /// [keys] ordered by their distance from the cursor's tile (rows first,
  /// then columns), so that the tile being typed into is rendered, sent and
  /// decoded first and does not wait behind the rest of a repaint. Without
  /// a cursor, in their own order.
  List<TileKey> _nearestCursorFirst(Iterable<TileKey> keys) {
    final list = keys.toList();
    final cursor = _cursor;
    if (cursor == null || list.length < 2) return list;
    int distance(TileKey k) {
      final size = tileTwips(k.zoom);
      final row = (cursor.y / size).floor();
      final column = (cursor.x / size).floor();
      return (k.row - row).abs() * 1000 + (k.column - column).abs();
    }

    list.sort((a, b) => distance(a).compareTo(distance(b)));
    return list;
  }

  void _onCallback(OfficeCallback callback) {
    final payload = callback.payload;
    var changed = true;
    switch (callback.type) {
      case 'INVALIDATE_TILES':
        final inv = parseTileInvalidation(payload);
        final part = _docType == OfficeDocType.text ? null : inv.part;
        _invalidate(part, inv.rect);
        changed = false;
      case 'INVALIDATE_VISIBLE_CURSOR':
        _cursor = parseOfficeRect(payload);
        if (_inputPending) _repaintAfterInput();
      case 'CURSOR_VISIBLE':
        _cursorVisible = payload.trim() == 'true';
      case 'TEXT_SELECTION':
        _selection = parseOfficeRects(payload);
        if (_selection.isEmpty) _selectionStart = _selectionEnd = null;
      case 'TEXT_SELECTION_START':
        _selectionStart = parseOfficeRect(payload);
      case 'TEXT_SELECTION_END':
        _selectionEnd = parseOfficeRect(payload);
      case 'GRAPHIC_SELECTION':
        _graphic = parseOfficeRect(payload);
      case 'CELL_CURSOR':
        _cellCursor = parseCellCursor(payload);
        if (_inputPending) _repaintAfterInput();
      case 'CELL_FORMULA':
        _cellFormula = payload;
      case 'CELL_ADDRESS':
        _cellAddress = payload;
      case 'MOUSE_POINTER':
        _mousePointer = payload.trim();
      case 'DOCUMENT_SIZE_CHANGED':
        final size = parseDocumentSize(payload);
        if (size != null) _size = size;
        if (_inputPending) _repaintAfterInput();
      case 'SET_PART':
        final part = int.tryParse(payload.trim());
        if (part != null && part != _currentPart) {
          _currentPart = part;
        }
      case 'STATE_CHANGED':
        _onState(payload);
        if (_inputPending) _repaintAfterInput();
      case 'CONTEXT_MENU':
        final menu = parseContextMenu(payload);
        _contextMenu = menu.isEmpty ? null : menu;
      case 'HYPERLINK_CLICKED':
        host.openLink(parseHyperlink(payload));
        changed = false;
      case 'STATUS_INDICATOR_START':
        _progress = 0;
      case 'STATUS_INDICATOR_SET_VALUE':
        _progress = int.tryParse(payload.trim()) ?? _progress;
      case 'STATUS_INDICATOR_FINISH':
        _progress = null;
      case 'UNO_COMMAND_RESULT':
        _onUnoResult(payload);
        changed = false;
      case 'SEARCH_NOT_FOUND':
        _findNotFound = true;
      default:
        changed = false;
    }
    if (changed) notifyListeners();
  }

  void _onState(String payload) {
    final state = parseStateChanged(payload);
    if (state == null) return;
    final (:command, :value) = state;
    var history = false;
    switch (command) {
      case '.uno:ModifiedStatus':
        final dirty = value == 'true';
        history = dirty != _dirty;
        _dirty = dirty;
      case '.uno:Undo':
        final can = value != 'disabled';
        history = can != _canUndo;
        _canUndo = can;
      case '.uno:Redo':
        final can = value != 'disabled';
        history = can != _canRedo;
        _canRedo = can;
      default:
        _states[command] = value;
        final pending = _unoPending[command];
        if (pending != null) pending.stateSeen = true;
    }
    if (history) host.historyChanged();
  }

  // -------------------------------------------------------------- tiles

  /// A tile's edge in twips at [zoom] percent.
  double tileTwips(int zoom) => kOfficeTileSize * kTwipsPerPixel * 100 / zoom;

  /// The zoom in percent.
  int get zoom => _zoom;
  int _zoom = 100;

  /// The device pixel ratio tiles are rendered for.
  double get devicePixelRatio => _dpr;
  double _dpr = 1;

  Set<TileKey> _visible = const {};
  final _pendingTiles = <TileKey, int>{};
  final _tileIds = <int, TileKey>{};
  final _tileSent = <int, DateTime>{};

  /// Counts the invalidations; [_staleSince] holds the one a stale tile
  /// dates from, [_askedAt] the one its pending request was sent after. A
  /// request sent after a tile's last invalidation renders it as it is now,
  /// so asking again would only throw that answer away (the view asks for
  /// its tiles on every rebuild).
  int _invalidation = 0;
  final _staleSince = <TileKey, int>{};
  final _askedAt = <TileKey, int>{};
  int _tilesRequested = 0;
  int _tilesReceived = 0;
  Duration _tileLatency = Duration.zero;
  DateTime _tileSummaryAt = DateTime.now();

  /// The view's tiles: requests the missing and stale ones of [visible] and
  /// then of [ring] (one ring around the view), at [zoom] percent for
  /// [devicePixelRatio].
  void showTiles(
    Set<TileKey> visible, {
    Iterable<TileKey> ring = const [],
    required int zoom,
    required double devicePixelRatio,
  }) {
    if (zoom != _zoom || devicePixelRatio != _dpr) {
      _zoom = zoom;
      _dpr = devicePixelRatio;
      // Requests of another zoom are of no use any more.
      _pendingTiles.removeWhere((key, _) => key.zoom != zoom);
    }
    _visible = visible;
    _requestTiles(visible);
    _requestTiles(ring);
    if (visible.isNotEmpty &&
        visible.every((k) => tiles.peek(k) != null && !tiles.peek(k)!.stale)) {
      tiles.dropOtherZooms(zoom);
    }
  }

  void _requestTiles(Iterable<TileKey> keys) {
    if (_channel == null ||
        (_state != TomOfficeEditorState.open &&
            _state != TomOfficeEditorState.saving)) {
      return;
    }
    for (final key in keys) {
      final cached = tiles.peek(key);
      if (cached != null && !cached.stale) continue;
      final old = _pendingTiles[key];
      // A pending request answers a missing tile, and a stale one when it
      // was sent after the tile's last invalidation.
      if (old != null &&
          (cached == null ||
              (_askedAt[key] ?? -1) >= (_staleSince[key] ?? 0))) {
        continue;
      }
      // Invalidated again since: the newer request replaces the pending one.
      if (old != null) _tileIds.remove(old);
      final id = _nextId++;
      _pendingTiles[key] = id;
      _tileIds[id] = key;
      _askedAt[key] = _invalidation;
      _tileSent[id] = DateTime.now();
      final size = tileTwips(key.zoom);
      final px = (kOfficeTileSize * _dpr).round();
      _send(
        OfficeRenderTile(
          id: id,
          part: key.part,
          x: (key.column * size).round(),
          y: (key.row * size).round(),
          w: size.round(),
          h: size.round(),
          pxW: px,
          pxH: px,
        ),
      );
    }
  }

  Future<void> _onTile(OfficeTile tile) async {
    final key = _tileIds.remove(tile.id);
    final sent = _tileSent.remove(tile.id);
    if (sent != null) _tileLatency += DateTime.now().difference(sent);
    _summariseTiles();
    if (key == null) return; // superseded
    if (_pendingTiles[key] == tile.id) {
      _pendingTiles.remove(key);
      _askedAt.remove(key);
      _staleSince.remove(key);
    }
    try {
      final image = await _decoder(
        tile.pixels,
        tile.pxW,
        tile.pxH,
        tile.format,
      );
      if (_state == TomOfficeEditorState.closed) {
        image.dispose();
        return;
      }
      tiles.put(key, image, keep: _visible);
      tileRevision.value++;
    } catch (e, s) {
      officeReport(e, s, 'decoding tile ${tile.id}');
    }
  }

  void _summariseTiles() {
    final now = DateTime.now();
    if (now.difference(_tileSummaryAt) < const Duration(seconds: 1)) return;
    if (kOfficeEditorDebug && _tilesReceived > 0) {
      final avg = _tileLatency.inMicroseconds / _tilesReceived / 1000;
      officeTrail(
        'tiles: $_tilesRequested requested, $_tilesReceived received, '
        '${avg.toStringAsFixed(1)} ms average',
      );
    }
    _tilesRequested = _tilesReceived = 0;
    _tileLatency = Duration.zero;
    _tileSummaryAt = now;
  }

  /// The zoom key of a slide thumbnail in the tile cache: no zoom step uses
  /// it, so the view's zoom changes never drop thumbnails.
  static const thumbnailZoom = -1;

  /// The thumbnail of slide [part] (about [width] pixels wide), or `null`
  /// while it is rendered; requested on first use.
  ui.Image? thumbnail(int part, {int width = 160}) {
    final key = TileKey(part, thumbnailZoom, 0, 0);
    final cached = tiles.peek(key);
    if (cached != null && !cached.stale) return cached.image;
    if (_pendingTiles.containsKey(key) || _channel == null) {
      return cached?.image;
    }
    if (_size.width <= 0 || _size.height <= 0) return null;
    final id = _nextId++;
    _pendingTiles[key] = id;
    _tileIds[id] = key;
    _send(
      OfficeRenderTile(
        id: id,
        part: part,
        x: 0,
        y: 0,
        w: _size.width,
        h: _size.height,
        pxW: (width * _dpr).round(),
        pxH: (width * _dpr * _size.height / _size.width).round(),
      ),
    );
    return cached?.image;
  }

  /// The spreadsheet's row and column headers for the twip area
  /// [area] (`.uno:ViewRowColumnHeaders`), or `null` when LibreOffice gives
  /// none.
  Future<TomOfficeSheetHeaders?> sheetHeaders(OfficeTwipRect area) async {
    if (_docType != OfficeDocType.spreadsheet) return null;
    try {
      final json = await commandValues(
        '.uno:ViewRowColumnHeaders?x=${area.x}&y=${area.y}'
        '&width=${area.w}&height=${area.h}',
      );
      return TomOfficeSheetHeaders.parse(json, zoom: _zoom);
    } catch (_) {
      return null;
    }
  }

  /// Tells LibreOffice what the view shows (after a scroll or a zoom), so
  /// its invalidations and the spreadsheet's extent fit.
  void setView(OfficeTwipRect visibleArea, int zoom) {
    if (_state != TomOfficeEditorState.open) return;
    _send(
      OfficeView(
        part: tilePart,
        visibleArea: OfficeRect(
          visibleArea.x,
          visibleArea.y,
          visibleArea.w,
          visibleArea.h,
        ),
        zoom: zoom / 100,
      ),
    );
  }

  /// Shows part [part] (a sheet, a slide).
  void setPart(int part) {
    if (part == _currentPart || part < 0 || part >= _parts) return;
    _currentPart = part;
    _send(OfficeSetPart(part: part));
    _cellCursor = null;
    _cursor = null;
    _selection = const [];
    notifyListeners();
  }

  // --------------------------------------------------------------- input

  bool get _editable => _state == TomOfficeEditorState.open && !isReadOnly;

  bool get _live =>
      _state == TomOfficeEditorState.open ||
      _state == TomOfficeEditorState.saving;

  /// Whether input that changes the document is taken.
  bool get acceptsEdits => _editable;

  /// Sends a key without text ([keyCode] with its VCL modifier bits).
  /// Editing keys are dropped in a read-only document; navigation keys
  /// still go.
  void key(int keyCode) {
    if (!_live) return;
    if (isReadOnly && !_isNavigation(keyCode)) return;
    _send(
      OfficeKey(type: OfficeKeyEventType.down, charCode: 0, keyCode: keyCode),
    );
    _send(
      OfficeKey(type: OfficeKeyEventType.up, charCode: 0, keyCode: keyCode),
    );
    _markInput();
  }

  static bool _isNavigation(int keyCode) {
    final code = keyCode & 0xfff;
    return (code >= 1024 && code <= 1031) || code == 1281; // arrows … escape
  }

  /// Types [text] as key events, one per character.
  void typeText(String text) {
    if (!_editable || text.isEmpty) return;
    for (final rune in text.runes) {
      _send(
        OfficeKey(type: OfficeKeyEventType.down, charCode: rune, keyCode: 0),
      );
      _send(OfficeKey(type: OfficeKeyEventType.up, charCode: rune, keyCode: 0));
    }
    _markInput();
  }

  /// Composing text of an input method (shown inline by LibreOffice).
  void compose(String text) {
    if (!_editable) return;
    _send(OfficeTextInput(type: OfficeTextInputType.input, text: text));
    _markInput();
  }

  /// Commits an input method's [text]: as the composition, then its end.
  /// LibreOffice 26.8.3.1 inserts the composition at `end` and ignores the
  /// text sent with `end` itself, so text committed without a composition
  /// first would be lost.
  void commitText(String text) {
    if (!_editable) return;
    if (text.isNotEmpty) {
      _send(OfficeTextInput(type: OfficeTextInputType.input, text: text));
    }
    _send(OfficeTextInput(type: OfficeTextInputType.end, text: text));
    _markInput();
  }

  /// A mouse event at [x], [y] twips. A hover move is not input.
  ///
  /// While the document is [isGuardedReadOnly], a press that could start a
  /// drag moving or changing content is held back: one on the text
  /// selection or the selected shape, and one where LibreOffice's pointer
  /// is not a text pointer (a cell in a spreadsheet counts as one). Released
  /// where it was pressed, it goes on as a click; moved, the whole gesture
  /// is dropped. A press on a spreadsheet cell cursor's fill handle is
  /// dropped as a whole. Selecting text or cells by dragging from
  /// elsewhere still works.
  void mouse(
    OfficeMouseEventType type,
    int x,
    int y, {
    int count = 1,
    int buttons = 1,
    int modifiers = 0,
  }) {
    if (!_live) return;
    if (isGuardedReadOnly &&
        _holdsPress(type, x, y, count, buttons, modifiers)) {
      return;
    }
    _sendMouse(type, x, y, count, buttons, modifiers);
  }

  void _sendMouse(
    OfficeMouseEventType type,
    int x,
    int y,
    int count,
    int buttons,
    int modifiers,
  ) {
    _send(
      OfficeMouse(
        type: type,
        x: x,
        y: y,
        count: count,
        buttons: buttons,
        modifiers: modifiers,
      ),
    );
    if (type != OfficeMouseEventType.move || buttons != 0) _markInput();
  }

  /// The press held back in a guarded read-only document ([mouse]).
  _HeldPress? _heldPress;

  /// How far a held press may move, in pixels, and still be a click.
  static const _clickSlop = 4;

  /// How near a press must be to the fill handle or a shape's frame, in
  /// pixels, to count as on it.
  static const _handleReach = 8;

  int _pixelTwips(int pixels) =>
      (pixels * kTwipsPerPixel * 100 / _zoom).round();

  /// Whether [mouse] holds the event back (see there); sends the click of a
  /// held press released in place.
  bool _holdsPress(
    OfficeMouseEventType type,
    int x,
    int y,
    int count,
    int buttons,
    int modifiers,
  ) {
    final held = _heldPress;
    switch (type) {
      case OfficeMouseEventType.down:
        final press = _pressAt(x, y);
        if (press == _Press.drag) return false;
        officeTrail('read-only: press held (${press.name})');
        _heldPress = _HeldPress(
          x: x,
          y: y,
          count: count,
          buttons: buttons,
          modifiers: modifiers,
          clickable: press == _Press.click,
        );
        return true;
      case OfficeMouseEventType.move:
        if (held == null) return false;
        final slop = _pixelTwips(_clickSlop);
        if ((x - held.x).abs() > slop || (y - held.y).abs() > slop) {
          held.moved = true;
        }
        return true;
      case OfficeMouseEventType.up:
        if (held == null) return false;
        _heldPress = null;
        if (held.clickable && !held.moved) {
          for (final event in [
            OfficeMouseEventType.down,
            OfficeMouseEventType.up,
          ]) {
            _sendMouse(
              event,
              held.x,
              held.y,
              held.count,
              held.buttons,
              held.modifiers,
            );
          }
        } else {
          officeTrail('read-only: drag dropped');
        }
        return true;
    }
  }

  /// What a press at [x], [y] twips may do in a guarded read-only document.
  _Press _pressAt(int x, int y) {
    final reach = _pixelTwips(_handleReach);
    final cell = _cellCursor?.rect;
    if (cell != null &&
        (x - (cell.x + cell.w)).abs() <= reach &&
        (y - (cell.y + cell.h)).abs() <= reach) {
      return _Press.none; // the fill handle: a drag or double-click fills
    }
    if (_selection.any((r) => _contains(r, x, y, 0))) return _Press.click;
    final graphic = _graphic;
    if (graphic != null && _contains(graphic, x, y, reach)) {
      return _Press.click;
    }
    return switch (_mousePointer.toLowerCase()) {
      'text' || 'vertical-text' => _Press.drag,
      'default' ||
      'arrow' ||
      'cell' when _docType == OfficeDocType.spreadsheet => _Press.drag,
      _ => _Press.click,
    };
  }

  static bool _contains(OfficeTwipRect r, int x, int y, int reach) =>
      x >= r.x - reach &&
      x <= r.x + r.w + reach &&
      y >= r.y - reach &&
      y <= r.y + r.h + reach;

  /// Drags a text selection handle (`type` 0 start, 1 end) or a shape's
  /// frame to [x], [y] twips.
  void dragSelection(OfficeSelectionKind kind, int type, int x, int y) {
    if (!_live) return;
    if (kind == OfficeSelectionKind.graphic && isReadOnly) return;
    _send(OfficeSelection(kind: kind, type: type, x: x, y: y));
    _markInput();
  }

  final _unoPending = <String, _UnoPending>{};

  /// Runs a UNO command (`.uno:Bold`), with JSON [args]. A command
  /// [allowsCommand] refuses is dropped; Find & Replace opens the editor's
  /// find bar instead while the document is [isGuardedReadOnly].
  void uno(String command, [String args = '']) {
    if (!_live) return;
    if (command == _searchDialog && isGuardedReadOnly) {
      openFindBar();
      return;
    }
    if (!allowsCommand(command)) return;
    _unoPending[command] = _UnoPending();
    _send(OfficeUno(id: _nextId++, command: command, args: args));
    _markInput();
  }

  /// Whether [uno] runs [command] now: every command in an editable
  /// document; in a read-only one only those that change nothing, and
  /// while it is [isGuardedReadOnly] none that opens one of LibreOffice's
  /// dialogs (Find & Replace opens the find bar then). Menus and buttons
  /// grey out what it refuses.
  bool allowsCommand(String command) {
    if (!isReadOnly) return true;
    if (!_readOnlyCommands.contains(command)) return false;
    return !isGuardedReadOnly || !_dialogCommands.contains(command);
  }

  static const _searchDialog = '.uno:SearchDialog';

  /// The read-only commands that open a dialog of LibreOffice's.
  static const _dialogCommands = {'.uno:WordCountDialog'};

  static const _readOnlyCommands = {
    _searchDialog,
    '.uno:WordCountDialog',
    '.uno:ControlCodes',
    '.uno:BrowseView',
    '.uno:PrintLayout',
    '.uno:ToggleSheetGrid',
    '.uno:ViewRowColumnHeaders',
    '.uno:Copy',
    '.uno:SelectAll',
    '.uno:ZoomPlus',
    '.uno:ZoomMinus',
  };

  void _onUnoResult(String payload) {
    final result = parseUnoCommandResult(payload);
    if (result == null) return;
    final command = result.command.startsWith('.uno:')
        ? result.command
        : '.uno:${result.command}';
    final pending = _unoPending.remove(command);
    if (result.success || pending == null) return;
    // Some commands report false although they take effect, as the
    // following STATE_CHANGED shows: the state decides (WD, the ribbon).
    Timer(const Duration(milliseconds: 300), () {
      if (pending.stateSeen) return;
      _notice(
        TomOfficeText(
          'notices.commandFailedMessage.text',
          params: {'command': command.substring(5)},
        ),
        kind: 'warning',
      );
    });
  }

  final _clipboardWaiters = <int, Completer<Map<String, String>>>{};

  /// The selection as text and HTML (`copy` → `clipboard`).
  Future<Map<String, String>> copySelection() {
    if (!_live) return Future.value(const {});
    final id = _nextId++;
    final completer = Completer<Map<String, String>>();
    _clipboardWaiters[id] = completer;
    _send(
      OfficeCopy(
        id: id,
        mimeTypes: const ['text/plain;charset=utf-8', 'text/html'],
      ),
    );
    return completer.future;
  }

  /// Copies, then cuts the selection.
  Future<Map<String, String>> cutSelection() async {
    final data = await copySelection();
    if (_editable) uno('.uno:Cut');
    return data;
  }

  /// Pastes [data] of [mimeType].
  void paste(String mimeType, String data) {
    if (!_editable || data.isEmpty) return;
    _send(OfficePaste(mimeType: mimeType, data: data));
    _markInput();
  }

  final _valueWaiters = <int, Completer<String>>{};

  /// `getCommandValues(command)` as JSON.
  Future<String> commandValues(String command) {
    if (!_live) return Future.error(StateError('not open'));
    final id = _nextId++;
    final completer = Completer<String>();
    _valueWaiters[id] = completer;
    _send(OfficeCommandValues(id: id, command: command));
    return completer.future;
  }

  // ------------------------------------------------------------- history

  // ------------------------------------------------------------ dialogs

  final _windows = <int, TomOfficeWindow>{};
  final _windowPaints = <int, int>{}; // paint id → window id
  final _windowPainting = <int>{};
  final _windowDirty = <int>{};
  int _jsDialogs = 0;

  /// LibreOffice's open windows (dialogs, a combo box's list, tooltips),
  /// in the order they opened.
  List<TomOfficeWindow> get windows => List.unmodifiable(_windows.values);

  /// Counts window changes and paints: the dialog layer repaints on it.
  final ValueNotifier<int> windowRevision = ValueNotifier(0);

  /// How dialogs are shown (DPLH-4); a tab starts with windows.
  TomOfficeDialogMode get dialogMode => _dialogMode;
  TomOfficeDialogMode _dialogMode = TomOfficeDialogMode.window;

  /// Whether this LibreOffice offers JSON dialogs: `null` until asked,
  /// `false` once the helper refused them (LibreOffice's desktop build has
  /// none, spike item 8).
  bool? get jsonDialogsAvailable => _jsonDialogs;
  bool? _jsonDialogs;

  /// The `JSDIALOG` messages received (none from the desktop build).
  int get jsDialogCount => _jsDialogs;

  /// *Dialogs: LibreOffice windows / Forge forms*: sends `dialogMode`. The
  /// helper refuses JSON where LibreOffice has none; the tab then stays with
  /// windows and says so.
  void setDialogMode(TomOfficeDialogMode mode) {
    if (mode == _dialogMode) return;
    officeTrail('dialog mode ${mode.name}');
    _dialogMode = mode;
    _send(
      OfficeDialogModeMessage(
        mode: mode == TomOfficeDialogMode.json
            ? OfficeDialogMode.json
            : OfficeDialogMode.window,
      ),
    );
    notifyListeners();
  }

  void _onWindowOpened(OfficeWindowOpened w) {
    if (isGuardedReadOnly && w.kind != _tooltip) {
      officeTrail('window ${w.windowId} ${w.kind} closed: read-only');
      _send(OfficeWindowClose(windowId: w.windowId));
      _noticeWindowsClosed();
      return;
    }
    _lastWindow = w;
    if (_dialogMode == TomOfficeDialogMode.json) {
      officeTrail('dialog ${w.windowId} came as a window in JSON mode');
    }
    officeTrail('window ${w.windowId} ${w.kind} ${w.width}x${w.height}');
    _windows[w.windowId] = TomOfficeWindow._(
      id: w.windowId,
      kind: w.kind,
      title: w.title,
      width: w.width,
      height: w.height,
      parentId: w.parentId,
      x: w.x ?? 0,
      y: w.y ?? 0,
      native: w.native,
    );
    _paintWindow(w.windowId);
    windowRevision.value++;
    notifyListeners();
  }

  void _onWindowChanged(OfficeWindowChanged c) {
    final w = _windows[c.windowId];
    if (w == null) return;
    w.changes++;
    switch (c.action) {
      case 'invalidate':
        _paintWindow(w.id);
      case 'size_changed':
        if (c.width != null && c.height != null) {
          w.width = c.width!;
          w.height = c.height!;
        }
        _paintWindow(w.id);
      case 'title_changed':
        w.title = c.title ?? w.title;
      case 'cursor_invalidate':
        final r = c.rectangle;
        w.cursor = r == null ? null : OfficeTwipRect(r.x, r.y, r.w, r.h);
      case 'cursor_visible':
        w.cursorVisible = c.visible ?? w.cursorVisible;
      case 'show':
        w.visible = true;
        _paintWindow(w.id);
      case 'hide':
        w.visible = false;
      case 'close':
        officeTrail('window ${w.id} closed');
        _windows.remove(w.id)?.image?.dispose();
        notifyListeners();
      default:
        break;
    }
    windowRevision.value++;
  }

  /// Asks for [windowId]'s pixels; a paint asked while one runs is made
  /// once that one has arrived.
  void _paintWindow(int windowId) {
    final w = _windows[windowId];
    if (w == null || w.native || w.width <= 0 || w.height <= 0) return;
    if (_windowPainting.contains(windowId)) {
      _windowDirty.add(windowId);
      return;
    }
    _windowPainting.add(windowId);
    final id = _nextId++;
    _windowPaints[id] = windowId;
    // At scale 1: the helper's buffer is width × height pixels.
    _send(
      OfficePaintWindow(
        id: id,
        windowId: windowId,
        x: 0,
        y: 0,
        w: w.width,
        h: w.height,
        dpiScale: 1,
      ),
    );
  }

  Future<void> _onWindowPixels(OfficeWindowPixels p) async {
    final windowId = _windowPaints.remove(p.id) ?? p.windowId;
    _windowPainting.remove(windowId);
    final w = _windows[windowId];
    if (w != null && p.pixels.length >= p.w * p.h * 4) {
      try {
        final image = await _decoder(p.pixels, p.w, p.h, p.format);
        final current = _windows[windowId];
        if (current == null) {
          image.dispose();
        } else {
          current.image?.dispose();
          current.image = image;
          windowRevision.value++;
        }
      } catch (e, s) {
        officeReport(e, s, 'decoding window $windowId');
      }
    }
    if (_windowDirty.remove(windowId)) _paintWindow(windowId);
  }

  static const _tooltip = 'tooltip';

  /// In a guarded read-only document ([isGuardedReadOnly]) LibreOffice's
  /// windows other than tooltips are closed: a dialog or a cell's list can
  /// change the document, and which of them change nothing cannot be told
  /// from the outside (Find & Replace finds and replaces).
  void _closeWindowsWhileGuarded() {
    if (!isGuardedReadOnly || !_live) return;
    final open = [
      for (final w in _windows.values)
        if (w.kind != _tooltip) w.id,
    ];
    if (open.isEmpty) return;
    for (final id in open) {
      officeTrail('window $id closed: read-only');
      _send(OfficeWindowClose(windowId: id));
    }
    _noticeWindowsClosed();
  }

  void _noticeWindowsClosed() => _notice(
    TomOfficeText(
      'notices.windowsClosedMessage.text',
      params: {'name': host.name},
    ),
  );

  /// A mouse event at [x], [y] pixels in window [windowId]. Dropped while
  /// the document is [isGuardedReadOnly], as all input to windows is.
  void windowMouse(
    int windowId,
    OfficeMouseEventType type,
    int x,
    int y, {
    int count = 1,
    int buttons = 1,
    int modifiers = 0,
  }) {
    if (!_windows.containsKey(windowId) || isGuardedReadOnly) return;
    _send(
      OfficeWindowMouse(
        windowId: windowId,
        type: type,
        x: x,
        y: y,
        count: count,
        buttons: buttons,
        modifiers: modifiers,
      ),
    );
  }

  /// A key without text ([keyCode] with its VCL modifier bits) in window
  /// [windowId], down and up.
  void windowKey(int windowId, int keyCode, {int charCode = 0}) {
    if (!_windows.containsKey(windowId) || isGuardedReadOnly) return;
    for (final type in OfficeKeyEventType.values) {
      _send(
        OfficeWindowKey(
          windowId: windowId,
          type: type,
          charCode: charCode,
          keyCode: keyCode,
        ),
      );
    }
  }

  /// Text typed into window [windowId]: a key event per character, as
  /// the first spike typed into dialogs (a dialog's field takes no
  /// `windowTextInput` in LibreOffice 26.8.3.1).
  void windowText(int windowId, String text) {
    if (!_windows.containsKey(windowId) || text.isEmpty) return;
    for (final rune in text.runes) {
      windowKey(windowId, 0, charCode: rune);
    }
  }

  /// Closes window [windowId] (its title bar's close button).
  void closeWindow(int windowId) {
    if (!_windows.containsKey(windowId)) return;
    _send(OfficeWindowClose(windowId: windowId));
  }

  // ------------------------------------------------------------ ribbon

  /// The last window LibreOffice opened (a dialog), as the helper sent it.
  OfficeWindowOpened? get lastWindow => _lastWindow;
  OfficeWindowOpened? _lastWindow;

  /// The `STATE_CHANGED` value of [command], or `null` when none came.
  String? stateOf(String command) => _states[command];

  /// Whether [command] is enabled: anything but `disabled` (a command that
  /// never sends a state is always enabled).
  bool isEnabled(String command) => _states[command] != 'disabled';

  /// Whether a toggle [command] is on (`true`).
  bool isChecked(String command) => _states[command] == 'true';

  final _recent = <int>[];

  /// The colours chosen recently, newest first (at most ten).
  List<int> get recentColours => List.unmodifiable(_recent);

  final _lastColours = <String, int>{};

  /// The colour [command]'s split button applies, or [fallback].
  int lastColour(String command, int fallback) =>
      _lastColours[command] ?? fallback;

  /// Applies [colour] (RGB; −1 is *Automatic*) with [command] and its
  /// `long` [argument], and remembers it.
  void applyColour(String command, String argument, int colour) {
    _lastColours[command] = colour;
    if (colour >= 0) {
      _recent
        ..remove(colour)
        ..insert(0, colour);
      if (_recent.length > 10) _recent.removeLast();
    }
    uno(command, '{"$argument":{"type":"long","value":$colour}}');
    notifyListeners();
  }

  Map<String, List<String>>? _fonts;
  Map<String, List<String>>? _styleFamilies;

  /// The fonts and each font's sizes (`getCommandValues('.uno:CharFontName')`),
  /// asked once per document.
  Future<Map<String, List<String>>> fonts() async =>
      _fonts ??= await _valuesMap('.uno:CharFontName');

  /// The style families and their styles
  /// (`getCommandValues('.uno:StyleApply')`).
  Future<Map<String, List<String>>> styles() async =>
      _styleFamilies ??= await _valuesMap('.uno:StyleApply');

  Future<Map<String, List<String>>> _valuesMap(String command) async {
    try {
      final data = jsonDecode(await commandValues(command));
      final values = data is Map ? data['commandValues'] : null;
      if (values is! Map) return const {};
      return {
        for (final MapEntry(:key, :value) in values.entries)
          if (value is List) '$key': [for (final v in value) '$v'],
      };
    } catch (e) {
      officeTrail('values $command: $e');
      return const {};
    }
  }

  /// Opens LibreOffice's Find & Replace (Cmd+F), or the editor's find bar
  /// while the document is [isGuardedReadOnly].
  void find() => uno(_searchDialog);

  /// Whether the editor's find bar shows.
  bool get findBarOpen => _findBarOpen;
  bool _findBarOpen = false;

  /// Whether the last [findText] found nothing (`SEARCH_NOT_FOUND`).
  bool get findNotFound => _findNotFound;
  bool _findNotFound = false;

  /// Shows the editor's find bar.
  void openFindBar() {
    if (_findBarOpen) return;
    _findBarOpen = true;
    notifyListeners();
  }

  /// Hides the editor's find bar.
  void closeFindBar() {
    if (!_findBarOpen) return;
    _findBarOpen = false;
    _findNotFound = false;
    notifyListeners();
  }

  /// Selects the next (or, [backward], the previous) match of [text]:
  /// `.uno:ExecuteSearch` with search command 0, *find*, which changes
  /// nothing; runs in a read-only document too. [uno] does not run
  /// `.uno:ExecuteSearch` for a read-only document, since its other
  /// commands replace.
  void findText(String text, {bool backward = false}) {
    if (!_live || text.isEmpty) return;
    _findNotFound = false;
    _send(
      OfficeUno(
        id: _nextId++,
        command: '.uno:ExecuteSearch',
        args: jsonEncode({
          'SearchItem.SearchString': {'type': 'string', 'value': text},
          'SearchItem.Backward': {'type': 'boolean', 'value': backward},
          'SearchItem.Command': {'type': 'long', 'value': _searchFind},
        }),
      ),
    );
    _markInput();
    notifyListeners();
  }

  /// `SvxSearchCmd::FIND`.
  static const _searchFind = 0;

  /// *Insert image*: the host's file picker, then `.uno:InsertGraphic`.
  Future<void> insertImage() async {
    if (!acceptsEdits) return;
    final path = await host.pickImage();
    if (path == null || path.isEmpty) return;
    uno(
      '.uno:InsertGraphic',
      '{"FileName":{"type":"string","value":"${Uri.file(path)}"}}',
    );
  }

  /// LibreOffice's undo.
  void undo() {
    if (_canUndo && _editable) uno('.uno:Undo');
  }

  /// LibreOffice's redo.
  void redo() {
    if (_canRedo && _editable) uno('.uno:Redo');
  }

  // -------------------------------------------------------------- saving

  final _saveWaiters = <int, Completer<OfficeSaved>>{};

  /// Has the helper write the document to [target], a path of the save
  /// rules ([_files]): of a working copy into a save target on this
  /// machine, whose bytes are then written to [target] through the file
  /// system.
  Future<OfficeSaved> _saveTo(String target, {bool keepPassword = true}) async {
    if (!_workingCopy) return _helperSave(target, keepPassword: keepPassword);
    final device = deviceFiles!;
    final local = await device.saveTarget(documentId, _fileName);
    try {
      final saved = await _helperSave(local, keepPassword: keepPassword);
      if (!saved.ok) return saved;
      final bytes = await device.readBytes(local);
      final fs = storage!.fileSystem;
      await fs.write(fs.uriOf(target), bytes);
      officeTrail('save: written back through the file system');
      return saved;
    } finally {
      await device.delete(local);
    }
  }

  /// Sends `save` to [target], a path on this machine.
  Future<OfficeSaved> _helperSave(
    String target, {
    bool keepPassword = true,
    bool takeOwnership = true,
  }) {
    final id = _nextId++;
    final completer = Completer<OfficeSaved>();
    _saveWaiters[id] = completer;
    officeTrail(
      'save #$id: writing '
      '${takeOwnership ? 'the temporary file' : 'the recovery copy'}'
      '${keepPassword ? '' : ' (without the password)'}',
    );
    _send(
      OfficeSave(
        id: id,
        targetPath: target,
        format: '',
        filterOptions: isCsv ? kCsvExportOptions : '',
        keepPassword: keepPassword,
        takeOwnership: takeOwnership,
      ),
    );
    return completer.future;
  }

  /// Saves: LibreOffice writes a temporary file beside the original, which
  /// replaces it while the file on disk is the one read. A changed file is
  /// a [conflict] instead.
  Future<TomOfficeSaveOutcome> save() => _save(force: false);

  Future<TomOfficeSaveOutcome> _save({required bool force}) async {
    if (_state != TomOfficeEditorState.open) {
      return TomOfficeSaveOutcome.refused;
    }
    if (isReadOnly) {
      _notice(
        TomOfficeText(
          'notices.readOnlySaveMessage.text',
          params: {'name': host.name},
        ),
        kind: 'warning',
      );
      return TomOfficeSaveOutcome.refused;
    }
    _setState(TomOfficeEditorState.saving);
    try {
      final leftovers = await _files.removeTemporaryFiles(_path);
      if (leftovers.isNotEmpty) {
        officeTrail(
          'save: removed ${leftovers.length} leftover temporary file(s)',
        );
      }
      final temporary = await _files.temporaryTarget(_path);
      final saved = await _saveTo(temporary);
      if (!saved.ok) {
        officeTrail('save failed');
        _backToOpen();
        _notice(
          TomOfficeText(
            'notices.saveFailedMessage.text',
            params: {
              'name': host.name,
              'error':
                  saved.error ?? texts.text('notices.unknownErrorMessage.text'),
            },
          ),
          kind: 'error',
        );
        return TomOfficeSaveOutcome.failed;
      }
      officeTrail('save: replacing the original${force ? ' (keep mine)' : ''}');
      final result = await _files.replace(
        _path,
        temporary,
        _fileDeleted ? null : _revision,
        force: force,
      );
      if (!result.replaced) {
        officeTrail('save: conflict');
        _conflict = TomOfficeConflict(
          temporary: temporary,
          deleted: result.revision == null,
        );
        _backToOpen();
        return TomOfficeSaveOutcome.conflict;
      }
      _revision = result.revision;
      _conflict = null;
      _fileDeleted = false;
      final wasDirty = isDirty;
      _dirty = false;
      _restoredUnsaved = false;
      await _removeRecovery();
      await _tellSaved();
      _backToOpen();
      if (wasDirty) host.historyChanged();
      officeTrail('save: done');
      return TomOfficeSaveOutcome.saved;
    } catch (e, s) {
      officeReport(e, s, 'saving');
      _backToOpen();
      _notice(
        TomOfficeText(
          'notices.saveFailedMessage.text',
          params: {'name': host.name, 'error': '$e'},
        ),
        kind: 'error',
      );
      return TomOfficeSaveOutcome.failed;
    }
  }

  void _backToOpen() {
    if (_state == TomOfficeEditorState.saving) {
      _setState(TomOfficeEditorState.open);
      // A read-only request that came during the save.
      _loadInRequestedMode();
      _syncViewReadOnly();
    } else {
      notifyListeners();
    }
  }

  /// *Keep mine*: replaces the file on disk with this document, whatever is
  /// there now.
  Future<TomOfficeSaveOutcome> keepMine() async {
    final c = _conflict;
    if (c == null) return TomOfficeSaveOutcome.refused;
    final temporary = c.temporary;
    if (temporary == null) return _save(force: true);
    try {
      final result = await _files.replace(_path, temporary, null, force: true);
      _revision = result.revision;
      _conflict = null;
      _fileDeleted = false;
      _dirty = false;
      _restoredUnsaved = false;
      await _removeRecovery();
      await _tellSaved();
      notifyListeners();
      host.historyChanged();
      return TomOfficeSaveOutcome.saved;
    } catch (e, s) {
      officeReport(e, s, 'keep mine');
      _notice(
        TomOfficeText(
          'notices.saveFailedMessage.text',
          params: {'name': host.name, 'error': '$e'},
        ),
        kind: 'error',
      );
      return TomOfficeSaveOutcome.failed;
    }
  }

  /// *Take theirs*: reopens the file from disk; the edits are lost.
  Future<void> takeTheirs() async {
    final temporary = _conflict?.temporary;
    _conflict = null;
    if (temporary != null) {
      await _files.removeTemporaryFiles(_path);
    }
    // Their file replaces the edits: nothing left to recover.
    _restoredUnsaved = false;
    await _removeRecovery();
    await _restart();
  }

  /// *Save as copy*: writes the document to `<name> (copy).<ext>` beside
  /// the file and returns the copy's path (`null` when it failed). After a
  /// conflict the kept temporary file becomes the copy. A password-protected
  /// document's copy keeps its password (DPOE-3); [keepPassword] `false`
  /// writes it unencrypted, when the user chose so in the warning.
  Future<String?> saveAsCopy({bool keepPassword = true}) async {
    if (!_live) return null;
    try {
      var temporary = _conflict?.temporary;
      if (temporary == null) {
        temporary = await _files.temporaryTarget(_path);
        final saved = await _saveTo(temporary, keepPassword: keepPassword);
        if (!saved.ok) {
          _notice(
            TomOfficeText(
              'notices.copyFailedMessage.text',
              params: {
                'error':
                    saved.error ??
                    texts.text('notices.unknownErrorMessage.text'),
              },
            ),
            kind: 'error',
          );
          return null;
        }
      }
      final copy = await _files.keepAsCopy(temporary, _path);
      officeTrail('save as copy: written');
      if (_conflict != null) {
        _conflict = TomOfficeConflict(deleted: _conflict!.deleted);
      }
      notifyListeners();
      _notice(
        TomOfficeText(
          'notices.copySavedMessage.text',
          params: {'name': copy.split('/').last},
        ),
      );
      return copy;
    } catch (e, s) {
      officeReport(e, s, 'save as copy');
      _notice(
        TomOfficeText(
          'notices.copyFailedMessage.text',
          params: {'error': '$e'},
        ),
        kind: 'error',
      );
      return null;
    }
  }

  // ---------------------------------------------------- external changes

  /// Compares the file on disk with the revision read (the host calls it
  /// when the window regains focus). A clean document is reopened; a dirty
  /// one shows the conflict at once; a deleted file is marked, and the next
  /// save recreates it.
  Future<void> checkExternal() async {
    if (_state != TomOfficeEditorState.open) return;
    final now = await _files.revisionOf(_path);
    final read = _revision;
    if (now == null) {
      if (!_fileDeleted) {
        officeTrail('external: deleted');
        _fileDeleted = true;
        notifyListeners();
      }
      return;
    }
    if (_fileDeleted) {
      _fileDeleted = false;
      notifyListeners();
    }
    if (read != null && now.sameContent(read)) return;
    if (_dirty) {
      officeTrail('external: changed, document dirty');
      _conflict = const TomOfficeConflict();
      notifyListeners();
      return;
    }
    officeTrail('external: changed, reopening');
    _notice(
      TomOfficeText(
        'notices.reloadedMessage.text',
        params: {'name': host.name},
      ),
    );
    await _restart();
  }

  // ----------------------------------------------------------- lifecycle

  Future<void> _restart() async {
    final channel = _channel;
    _closing = true;
    _stopPing();
    _stopRecovery();
    if (channel != null) await channel.close();
    _channel = null;
    _closing = false;
    await open();
  }

  /// Reopens after the helper stopped, or after a failure.
  Future<void> reopen() => _restart();

  /// Ends the helper and the document. Closing is the end of its unsaved
  /// changes, saved or discarded: the recovery copy goes, unless
  /// [keepRecovery] (an application that closes without asking, so the next
  /// open offers it). The working copy goes.
  Future<void> close({bool keepRecovery = false}) async {
    _closing = true;
    _stopPing();
    _stopRecovery();
    _inputTimer?.cancel();
    final channel = _channel;
    _channel = null;
    _setState(TomOfficeEditorState.closed);
    if (channel != null) await channel.close();
    final device = deviceFiles;
    if (device != null) {
      try {
        await device.removeWorkingCopy(documentId);
        if (!keepRecovery) await _removeRecovery();
      } catch (e, s) {
        officeReport(e, s, 'removing the device files');
      }
    }
    tiles.clear();
    for (final w in _windows.values) {
      w.image?.dispose();
    }
    _windows.clear();
  }

  @override
  void dispose() {
    if (_state != TomOfficeEditorState.closed) unawaited(close());
    _inputTimer?.cancel();
    _stopPing();
    _stopRecovery();
    unawaited(_notices.close());
    tileRevision.dispose();
    windowRevision.dispose();
    super.dispose();
  }

  /// The reason the helper stopped as the view words it: a hang in the
  /// words of [texts], else the launcher's reason (its exit).
  String get stopDescription {
    final hang = _hangReason;
    if (hang != null) return hang.resolve(texts);
    return _stopReason ?? texts.text('stopped.unknownText.label');
  }
}

final class _UnoPending {
  bool stateSeen = false;
}

/// What a press may do in a guarded read-only document
/// ([TomOfficeEditorController.mouse]): start a drag, only click, or
/// nothing.
enum _Press { drag, click, none }

/// A press held back in a guarded read-only document.
final class _HeldPress {
  _HeldPress({
    required this.x,
    required this.y,
    required this.count,
    required this.buttons,
    required this.modifiers,
    required this.clickable,
  });

  final int x;
  final int y;
  final int count;
  final int buttons;
  final int modifiers;

  /// Whether it goes on as a click when released in place.
  final bool clickable;

  /// Whether it moved beyond a click.
  bool moved = false;
}

/// One header of a spreadsheet's rows or columns: its label and where it
/// ends, in document twips.
@immutable
final class TomOfficeSheetHeader {
  /// A header from its parts.
  const TomOfficeSheetHeader(this.text, this.endTwips);

  /// `1`, `A`.
  final String text;

  /// Where the row or column ends.
  final double endTwips;
}

/// The headers `.uno:ViewRowColumnHeaders` gives for an area.
@immutable
final class TomOfficeSheetHeaders {
  /// Headers from their parts. [rowStart] and [columnStart] are where the
  /// first row and column begin.
  const TomOfficeSheetHeaders({
    required this.rows,
    required this.columns,
    this.rowStart = 0,
    this.columnStart = 0,
  });

  /// The rows, top to bottom.
  final List<TomOfficeSheetHeader> rows;

  /// The columns, left to right.
  final List<TomOfficeSheetHeader> columns;

  /// Where the first row begins, in twips.
  final double rowStart;

  /// Where the first column begins, in twips.
  final double columnStart;

  /// Twips per header pixel at 100 %, as LibreOffice 26.8.3.1 reports the
  /// sizes: Calc's screen scale (`nScreenPPTX` / `nScreenPPTY`), measured on
  /// `sheet.xlsx` (column A 2547 twips = 165 px, a row 284 twips = 19 px).
  static const columnTwipsPerPixel = 15.4375;

  /// See [columnTwipsPerPixel].
  static const rowTwipsPerPixel = 15.0;

  /// Parses the JSON: `rows` and `columns`, each a list of `{text, size}`
  /// whose `size` is where the entry ends, in pixels at the view's [zoom];
  /// the first entry is the start.
  static TomOfficeSheetHeaders? parse(String json, {required int zoom}) {
    final Object? data;
    try {
      data = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (data is! Map || data['rows'] is! List || data['columns'] is! List) {
      return null;
    }
    final factor = 100 / zoom;
    List<TomOfficeSheetHeader> read(List<Object?> list, double twips) => [
      for (final e in list.skip(1))
        if (e is Map)
          TomOfficeSheetHeader(
            '${e['text']}',
            (num.tryParse('${e['size']}') ?? 0) * twips * factor,
          ),
    ];
    double start(List<Object?> list, double twips) {
      final first = list.isEmpty ? null : list.first;
      if (first is! Map) return 0;
      return (num.tryParse('${first['size']}') ?? 0) * twips * factor;
    }

    final rows = data['rows'] as List;
    final columns = data['columns'] as List;
    return TomOfficeSheetHeaders(
      rows: read(rows, rowTwipsPerPixel),
      columns: read(columns, columnTwipsPerPixel),
      rowStart: start(rows, rowTwipsPerPixel),
      columnStart: start(columns, columnTwipsPerPixel),
    );
  }
}

/// How the editor shows LibreOffice's dialogs (DPLH-4).
enum TomOfficeDialogMode {
  /// LibreOffice's own windows, painted (`paintWindow`).
  window,

  /// Flutter forms built from `JSDIALOG` (where LibreOffice offers them).
  json,
}

/// One LibreOffice window: a dialog, a combo box's list (`child`), a
/// tooltip.
final class TomOfficeWindow {
  TomOfficeWindow._({
    required this.id,
    required this.kind,
    required this.title,
    required this.width,
    required this.height,
    required this.parentId,
    required this.x,
    required this.y,
    this.native = false,
  });

  /// Its id.
  final int id;

  /// `dialog`, `child`, `tooltip`, ….
  final String kind;

  /// Its title.
  String title;

  /// Its width in pixels.
  int width;

  /// Its height in pixels.
  int height;

  /// The window it belongs to (a child's parent).
  final int? parentId;

  /// A child's position in its parent.
  final int x;

  /// See [x].
  final int y;

  /// Whether LibreOffice shows it on the desktop itself (Windows): the
  /// editor neither paints nor overlays it, and only tracks that it is open.
  final bool native;

  /// The last painted pixels.
  ui.Image? image;

  /// Whether it is shown (`hide` / `show`).
  bool visible = true;

  /// The text cursor in it, in pixels (`cursor_invalidate`).
  OfficeTwipRect? cursor;

  /// Whether the cursor shows (`cursor_visible`).
  bool cursorVisible = false;

  /// How many `windowChanged` messages it had: LibreOffice's answers to
  /// the input it took.
  int changes = 0;

  /// Whether it is a dialog (modal: the document waits behind it).
  bool get isDialog => kind == 'dialog';
}
