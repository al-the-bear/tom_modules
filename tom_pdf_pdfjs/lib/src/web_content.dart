// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'assets.dart';
import 'content.dart';
import 'pdfjs_trail.dart';

/// The content in a browser (OR-13 (c), the web route): pdf.js and Forge's
/// files are the application's own assets, which its web server serves on
/// the application's origin; the document is a blob URL of its bytes, made
/// in the application's window anew for every open; a save comes back as a
/// blob URL the page makes of the saved bytes (its `saved` message), whose
/// bytes are fetched here and handed on.
///
/// Only the `components` mode runs: the generic viewer's pages are made from
/// pdf.js's `viewer.html` when asked for, which a static asset cannot be.
/// The components page finds the pdf.js tree from its `pdfjs` parameter.
final class TomPdfJsWebContent implements TomPdfJsContent {
  /// The content of this browser window.
  TomPdfJsWebContent();

  TomPdfJsSource? _source;
  String? _documentUrl;

  @override
  bool get servesGenericPages => false;

  @override
  bool get isOpen => _source != null;

  @override
  Future<void> open(TomPdfJsSource source) async => _source = source;

  /// The URL the application's web server serves the asset [key] at.
  static Uri assetUri(String key) =>
      Uri.base.resolve(ui_web.assetManager.getAssetUrl(key));

  @override
  Uri pageUri(String path, Map<String, String> query) {
    const forge = 'web/forge/';
    if (!path.startsWith(forge)) {
      throw UnsupportedError('in a browser only the components page runs');
    }
    final page = assetUri('$kPdfJsForgeAssets/${path.substring(forge.length)}');
    // The tree's root, with its trailing slash: the page resolves pdf.js's
    // files against it.
    final root = assetUri('$kPdfJsAssets/');
    return page.replace(queryParameters: {...query, 'pdfjs': '$root'});
  }

  @override
  Future<Uri> documentUri(int generation, String name) async {
    _revokeDocument();
    final bytes = await (_source ?? _notOpen()).readDocument();
    if (bytes == null) throw StateError('$name does not exist');
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/pdf'),
    );
    final url = _documentUrl = web.URL.createObjectURL(blob);
    pdfJsTrail('document blob: ${bytes.length} bytes (open $generation)');
    return Uri.parse(url);
  }

  @override
  String get saveTarget => 'blob';

  @override
  Future<void> takeSaved(Map<String, Object?> saved) async {
    final url = saved['blob'];
    if (url is! String) return;
    try {
      final response = await web.window.fetch(url.toJS).toDart;
      final buffer = await response.arrayBuffer().toDart;
      final bytes = Uint8List.view(buffer.toDart);
      pdfJsTrail('saved blob: ${bytes.length} bytes');
      await (_source ?? _notOpen()).receive(bytes);
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }

  @override
  bool allowsNavigation(Uri url) =>
      url.origin == Uri.base.origin || url.scheme == 'blob';

  @override
  Future<void> close() async {
    _revokeDocument();
    _source = null;
  }

  void _revokeDocument() {
    final url = _documentUrl;
    _documentUrl = null;
    if (url != null) web.URL.revokeObjectURL(url);
  }

  static Never _notOpen() => throw StateError('the pdf.js content is not open');
}
