// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// What `TomZetaOfficeView` needs from the machine, as interfaces without
/// `dart:io`: ZetaOffice's files ([TomZetaOfficeFiles]), the page in the
/// webview ([TomZetaOfficeChannel]) and what hands the files and the
/// document to it ([TomZetaOfficeServing]). The desktop's (a cache and a
/// local server) are in `tom_office_zetaoffice.dart`, the browser's in
/// `web.dart`, fakes in `testing.dart`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_file_session/tom_file_session.dart' show TomBinaryFiles;

/// The state of the cached ZetaOffice files.
enum TomZetaOfficeCacheState {
  /// Not downloaded yet.
  missing,

  /// Present and their checksums match `zetaoffice.version`.
  ready,

  /// Present, but a file is gone or its checksum differs: downloaded again
  /// after the user confirms.
  damaged,
}

/// What the cache answers.
@immutable
final class TomZetaOfficeCacheStatus {
  /// A status from its parts.
  const TomZetaOfficeCacheStatus(this.state, {this.version, this.reason});

  /// The state.
  final TomZetaOfficeCacheState state;

  /// The cached version (the CDN's `Last-Modified`, and the product once a
  /// document reported it).
  final String? version;

  /// Why it is damaged.
  final String? reason;
}

/// ZetaOffice's files: on a desktop downloaded once from
/// `cdn.zetaoffice.net` after the user confirms, kept with their checksums,
/// served from [folder]; in a browser loaded by the browser itself from the
/// CDN after the user confirms, and kept in its cache ([keptByBrowser]).
abstract interface class TomZetaOfficeFiles {
  /// The cache folder (served as the page's `zeta/`); in a browser the
  /// address the page loads ZetaOffice from.
  String get folder;

  /// Whether the browser loads and keeps the files (no download of ours:
  /// [download] only records the user's consent).
  bool get keptByBrowser;

  /// Checks the cached files against their checksums.
  Future<TomZetaOfficeCacheStatus> status();

  /// The bytes the download will fetch, for the prompt (the CDN's sizes, or
  /// [kZetaOfficeDownloadBytes] when it cannot be asked).
  Future<int> downloadSize();

  /// Downloads the files, reporting the bytes received of [total].
  Future<void> download({void Function(int received, int total)? progress});

  /// Records the product name a document reported (`zetaoffice.version`).
  Future<void> recordProduct(String product);
}

/// The download the web spike measured (52.5 MB, Brotli).
const kZetaOfficeDownloadBytes = 52543023;

/// The host page's assets in the bundle.
const kZetaOfficeAssets = 'packages/tom_office_zetaoffice/assets/zetaoffice';

/// The webview between Dart and the host page: the real one is the
/// `TomZetaOfficeView`'s WKWebView, a test gives a fake. Dart never waits on
/// the page: [call] starts a bridge function, and everything the page says
/// comes back as [messages] (`{type, ...}`: `status`, `ready`, `loaded`,
/// `modified`, `history`, `saved`, `text`, `error`, `trail`).
abstract interface class TomZetaOfficeChannel {
  /// Loads [page].
  Future<void> load(Uri page);

  /// Calls `window.forgeBridge.<function>(...args)` in the page; completes
  /// once the page took the call, or after a few seconds when it does not
  /// answer (a page that hangs never hangs its caller).
  Future<void> call(String function, [List<Object?> args = const []]);

  /// The page as the webview shows it (PNG), or null.
  Future<Uint8List?> snapshot();

  /// What the page sent, and `{type: processGone}` when the webview's
  /// content process ended (the page is gone with it).
  Stream<Map<String, Object?>> get messages;
}

/// What hands one ZetaOffice tab its page, ZetaOffice's files and the
/// document, and takes the saved bytes back: on a desktop a local server
/// (the bytes come by POST), in a browser the application's own assets and
/// blob URLs (the bytes come as a blob URL in the page's `saved` message,
/// [takeSaved]).
abstract interface class TomZetaOfficeServing {
  /// Starts serving the document at [documentPath], read through [access],
  /// and the files of [files]; the saved bytes go to [onSave] and
  /// [onSaveCopy]. Returns the page's address with its query.
  Future<Uri> start({
    required String documentPath,
    required String name,
    required TomBinaryFiles access,
    required TomZetaOfficeFiles files,
    required FutureOr<void> Function(Uint8List bytes) onSave,
    required FutureOr<void> Function(Uint8List bytes) onSaveCopy,
  });

  /// The site's origin, for the webview's navigation check.
  Uri? get origin;

  /// The bytes a `saved` message carries as a blob URL (`blob`), handed to
  /// `onSave` or `onSaveCopy` (`copy`) before the message is acted on;
  /// nothing when they came another way (POSTed).
  Future<void> takeSaved(Map<String, Object?> saved);

  /// Stops serving.
  Future<void> stop();
}
