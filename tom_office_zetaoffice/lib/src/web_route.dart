// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:tom_file_session/tom_file_session.dart';
import 'package:web/web.dart' as web;

import 'files.dart';
import 'trail.dart';

/// ZetaOffice's files in a browser (FQ-4 (b)): the browser loads them itself
/// from [cdn] when the page starts and keeps them in its cache; nothing is
/// downloaded, hosted or mirrored by the application (O-4). [download] only
/// records that the user agreed, for this page's lifetime: the prompt naming
/// the size comes before the first ZetaOffice tab, not before every one.
final class TomZetaOfficeWebFiles implements TomZetaOfficeFiles {
  /// ZetaOffice from [cdn] (a folder address ending in `/`).
  TomZetaOfficeWebFiles({this.cdn = defaultCdn});

  /// allotropia's CDN, the release the examples load (`zetaoffice_latest`).
  /// An application with an agreement of its own with allotropia names the
  /// address it was given.
  static const defaultCdn = 'https://cdn.zetaoffice.net/zetaoffice_latest/';

  /// Where ZetaOffice is loaded from.
  final String cdn;

  /// Whether the user agreed to load ZetaOffice in this page.
  static bool _agreed = false;

  /// Forgets the agreement (tests).
  static void resetAgreement() => _agreed = false;

  @override
  String get folder => cdn;

  @override
  bool get keptByBrowser => true;

  @override
  Future<TomZetaOfficeCacheStatus> status() async => TomZetaOfficeCacheStatus(
    _agreed ? TomZetaOfficeCacheState.ready : TomZetaOfficeCacheState.missing,
  );

  @override
  Future<int> downloadSize() async => kZetaOfficeDownloadBytes;

  @override
  Future<void> download({
    void Function(int received, int total)? progress,
  }) async {
    _agreed = true;
    zetaTrail('the user agreed to load ZetaOffice from $cdn');
  }

  @override
  Future<void> recordProduct(String product) async =>
      zetaTrail('ZetaOffice: $product');
}

/// What hands a ZetaOffice tab its page in a browser: the host page is the
/// application's own asset (same origin, so the bridge reaches it), ZetaOffice
/// comes from the files' address, the document is a blob URL of its bytes
/// (read through the access, a file system's), and a save comes back as a
/// blob URL in the page's `saved` message ([takeSaved]).
///
/// ZetaOffice runs threads on `SharedArrayBuffer`: the application's page must
/// be cross-origin isolated, its web server sending
/// `Cross-Origin-Opener-Policy: same-origin` and
/// `Cross-Origin-Embedder-Policy: require-corp` with every response (the
/// host page included). Without them the page reports `notIsolated`.
final class TomZetaOfficeWebServing implements TomZetaOfficeServing {
  /// The browser's serving.
  TomZetaOfficeWebServing();

  String? _document;
  FutureOr<void> Function(Uint8List bytes)? _onSave;
  FutureOr<void> Function(Uint8List bytes)? _onSaveCopy;

  @override
  Uri? get origin => _document == null ? null : Uri.base;

  @override
  Future<Uri> start({
    required String documentPath,
    required String name,
    required TomBinaryFiles access,
    required TomZetaOfficeFiles files,
    required FutureOr<void> Function(Uint8List bytes) onSave,
    required FutureOr<void> Function(Uint8List bytes) onSaveCopy,
  }) async {
    await stop();
    if (access is! TomBinaryFileBytes) {
      throw StateError('in a browser the document is read as bytes');
    }
    final bytes = await access.readBytes(documentPath);
    if (bytes == null) throw StateError('$name does not exist');
    final document = _document = web.URL.createObjectURL(
      web.Blob([bytes.toJS].toJS),
    );
    _onSave = onSave;
    _onSaveCopy = onSaveCopy;
    zetaTrail('document blob: ${bytes.length} bytes');
    final page = Uri.base.resolve(
      ui_web.assetManager.getAssetUrl('$kZetaOfficeAssets/index.html'),
    );
    return page.replace(
      queryParameters: {
        'zeta': files.folder,
        'doc': document,
        'name': name,
        'save': 'blob',
        'copy': 'blob',
      },
    );
  }

  @override
  Future<void> takeSaved(Map<String, Object?> saved) async {
    final url = saved['blob'];
    if (url is! String) return;
    try {
      final response = await web.window.fetch(url.toJS).toDart;
      final buffer = await response.arrayBuffer().toDart;
      final bytes = Uint8List.view(buffer.toDart);
      zetaTrail('saved blob: ${bytes.length} bytes');
      final take = saved['copy'] == true ? _onSaveCopy : _onSave;
      if (take == null) throw StateError('ZetaOffice is not serving');
      await take(bytes);
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }

  @override
  Future<void> stop() async {
    final document = _document;
    _document = null;
    _onSave = _onSaveCopy = null;
    if (document != null) web.URL.revokeObjectURL(document);
  }
}

/// Hands [bytes] to the user as the browser's download of [name]: the
/// fallback when ZetaOffice is declined or fails in use.
Future<void> zetaOfficeBrowserDownload(String name, Uint8List bytes) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // The browser has taken the address once the click returned; it is let
  // go after a moment so a slow start of the download still finds it.
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}
