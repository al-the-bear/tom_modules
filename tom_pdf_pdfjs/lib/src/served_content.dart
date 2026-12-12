// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_file_session/io.dart';

import 'content.dart';
import 'controller.dart';
import 'pdfjs_trail.dart';

/// The content of a desktop: a site of the local content server
/// ([TomLocalContentServer], by default the process's shared one) with
/// pdf.js and Forge's files under `pdfjs/`, the document under
/// `doc/<generation>/<name>` (from disk in ranges when it has a local path,
/// else its bytes) and the save receiver under `save`, which takes the
/// bytes the page POSTs.
final class TomPdfJsServedContent implements TomPdfJsContent {
  /// Content served by [server] (default the shared one).
  TomPdfJsServedContent({TomLocalContentServer? server})
    : _server = server ?? TomLocalContentServer.shared;

  final TomLocalContentServer _server;

  TomContentSite? _site;

  /// The site while it is open: tests fetch from it and post to it.
  TomContentSite? get site => _site;

  @override
  bool get servesGenericPages => true;

  @override
  bool get isOpen => _site != null;

  @override
  Future<void> open(TomPdfJsSource source) async {
    if (_site != null) return;
    final site = await _server.openSite();
    site.onRequest = (r) => pdfJsTrail('server: ${_kind(r)}');
    site.mount('pdfjs', TomContentMount.assets(source.asset));
    final localPath = source.localPath;
    site.mount(
      'doc',
      localPath != null
          ? TomContentMount.file(localPath)
          // No path on this machine: the bytes, read anew for every
          // request (pdf.js asks in ranges; a reopen reads the saved file).
          : TomContentMount.assets((_) => source.readDocument()),
    );
    site.mount(
      'save',
      TomContentMount.receiver(
        (content) => source.receive(content.bytes),
        maxBytes: 4 << 30,
      ),
    );
    _site = site;
  }

  TomContentSite get _open =>
      _site ?? (throw StateError('the pdf.js content is not open'));

  @override
  Uri pageUri(String path, Map<String, String> query) =>
      _open.uriOf('pdfjs/$path').replace(queryParameters: query);

  @override
  Future<Uri> documentUri(int generation, String name) async =>
      _open.uriOf('doc/$generation/$name');

  @override
  String get saveTarget => '${_open.uriOf('save')}';

  @override
  Future<void> takeSaved(Map<String, Object?> saved) async {}

  @override
  bool allowsNavigation(Uri url) {
    final site = _site;
    return site != null && url.origin == site.baseUri.origin;
  }

  @override
  Future<void> close() async {
    final site = _site;
    _site = null;
    await site?.close();
  }

  /// The trail line of a request: its kind and size, never the token or the
  /// document's name.
  static String _kind(TomContentRequest r) {
    final first = r.path.split('/').first;
    final kind = switch (first) {
      'pdfjs' => r.path.contains('/forge') ? 'host' : 'pdfjs',
      _ => first,
    };
    return '${r.method} $kind ${r.status} ${r.bytes} B';
  }
}

/// The site a controller's [TomPdfJsServedContent] serves on, for hosts and
/// tests that fetch from it or mount more on it.
extension TomPdfJsControllerSite on TomPdfJsController {
  /// The open site, or `null` (not started, closed, or another content).
  TomContentSite? get site => switch (content) {
    final TomPdfJsServedContent served => served.site,
    _ => null,
  };
}
