// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:typed_data';

import 'content_platform.dart'
    if (dart.library.io) 'content_platform_io.dart'
    if (dart.library.js_interop) 'content_platform_web.dart';

/// What a [TomPdfJsContent] delivers: pdf.js's and Forge's files, the
/// document and, after a save, where the saved bytes go.
final class TomPdfJsSource {
  /// The source of one controller's content.
  const TomPdfJsSource({
    required this.asset,
    required this.readDocument,
    required this.receive,
    this.localPath,
  });

  /// A file below the pdf.js tree by its path (`build/pdf.mjs`,
  /// `web/forge/components.html`, the host pages `web/forge-*.html`), or
  /// `null` (not found).
  final Future<List<int>?> Function(String path) asset;

  /// The document's bytes now, or `null` when the file is gone.
  final Future<Uint8List?> Function() readDocument;

  /// The document's path on this machine, when it has one: a served
  /// content reads it from disk in ranges instead of [readDocument].
  final String? localPath;

  /// Takes the bytes of a save.
  final Future<void> Function(List<int> bytes) receive;
}

/// Where the pdf.js page gets its files and the document from, and how the
/// saved bytes come back: the content of one [TomPdfJsController]
/// (`controller.dart`).
///
/// - [TomPdfJsContent.platform]: on a desktop the local content server
///   (`TomPdfJsServedContent`, `package:tom_pdf_pdfjs/io.dart`), in a
///   browser the application's own assets and blob URLs
///   (`TomPdfJsWebContent`);
/// - [TomPdfJsOfflineContent]: nothing is served (widget tests).
abstract interface class TomPdfJsContent {
  /// The content of this platform: served by the process's shared local
  /// content server on a desktop, the application's assets in a browser.
  factory TomPdfJsContent.platform() => platformPdfJsContent();

  /// Whether the pages pdf.js's `viewer.html` is made into (the modes
  /// `integrated` and `full`) can be served: they are made when asked for.
  /// Without them only the `components` mode runs.
  bool get servesGenericPages;

  /// Whether [open] was called and [close] was not.
  bool get isOpen;

  /// Makes the content available for [source].
  Future<void> open(TomPdfJsSource source);

  /// The URI of [path] below the pdf.js tree's root (`pdfjs/...` on the
  /// site, e.g. `pdfjs/web/forge/components.html`); [query] added.
  Uri pageUri(String path, Map<String, String> query);

  /// Where the page fetches the document of the [generation]th open (a new
  /// URI per open, so nothing cached is reused).
  Future<Uri> documentUri(int generation, String name);

  /// What the bridge's `save` gets: a URL to POST the bytes to, or
  /// `blob` when the page hands them back as a blob URL in its `saved`
  /// message.
  String get saveTarget;

  /// The bytes a `saved` message hands back (its `blob`), given to the
  /// source's `receive`; nothing when they were POSTed.
  Future<void> takeSaved(Map<String, Object?> saved);

  /// Whether the webview may navigate to [url] (else it is an external
  /// link).
  bool allowsNavigation(Uri url);

  /// Ends the content: nothing is served any more.
  Future<void> close();
}

/// Nothing is served: the page and document URIs are made below [base],
/// and saving is not available. For widget tests under a fake clock, where
/// no server can bind.
final class TomPdfJsOfflineContent implements TomPdfJsContent {
  /// URIs below [base].
  TomPdfJsOfflineContent(this.base);

  /// The base of every URI.
  final Uri base;

  bool _open = false;

  @override
  bool get servesGenericPages => true;

  @override
  bool get isOpen => _open;

  @override
  Future<void> open(TomPdfJsSource source) async => _open = true;

  @override
  Uri pageUri(String path, Map<String, String> query) =>
      base.resolve('pdfjs/$path').replace(queryParameters: query);

  @override
  Future<Uri> documentUri(int generation, String name) async =>
      base.resolve('doc/$generation/$name');

  @override
  String get saveTarget => '${base.resolve('save')}';

  @override
  Future<void> takeSaved(Map<String, Object?> saved) async {}

  @override
  bool allowsNavigation(Uri url) => url.origin == base.origin;

  @override
  Future<void> close() async => _open = false;
}
