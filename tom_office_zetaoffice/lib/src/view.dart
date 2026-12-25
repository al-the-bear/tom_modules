// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_office_editor/tom_office_editor.dart' show TomOfficeNotice;

import 'controller.dart';
import 'files.dart';
import 'trail.dart';
import 'zetaoffice_scope.dart';

/// ZetaOffice — LibreOffice compiled to WebAssembly, with its full
/// interface — in the webview, as the comparison route of the office
/// prototype (`part-office-webview`): the download prompt before the files
/// are cached, the start's progress (up to three minutes), the document,
/// and the reports of a failed start or a killed content process.
///
/// Its words are `tom_office_zetaoffice`'s texts (`lib/resources/`), read
/// under the scope the view is constructed in when the package is mounted
/// there (its id `tom_office_zetaoffice`), else under the package's scope at
/// the root. Its buttons are graded by the elements
/// `lib/resources/tom_office_zetaoffice_auth.json` declares: `none` leaves
/// one out, below `full` it is inactive and says the user may not use it.
class TomZetaOfficeView extends TomStatefulWidget {
  /// The view of [controller]. [channelForTesting] stands in for the
  /// webview.
  TomZetaOfficeView({
    super.key,
    required this.controller,
    this.channelForTesting,
  });

  /// The tab.
  final TomZetaOfficeController controller;

  /// A fake page (tests); the real one is a WKWebView.
  final TomZetaOfficeChannel? channelForTesting;

  @override
  TomScope get constructionScope =>
      tomOfficeZetaOfficeScopeFor(super.constructionScope);

  @override
  State<TomZetaOfficeView> createState() => _TomZetaOfficeViewState();
}

class _TomZetaOfficeViewState extends TomState<TomZetaOfficeView> {
  /// The texts and grades outside widgets, read under the view's scope.
  late final TomTexts texts = TomTexts(widget.constructionScope);
  StreamSubscription<TomOfficeNotice>? _notices;
  Timer? _clock;
  Timer? _heartbeat;

  TomZetaOfficeController get _c => widget.controller;
  _WebViewChannel? _webChannel;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _notices = _c.notices.listen((n) {
      if (mounted) _c.host.notice(context, n.message, kind: n.kind);
    });
    // The elapsed time of the start ticks.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _c.state == TomZetaOfficeState.starting) setState(() {});
    });
    if (kZetaOfficeDebug) {
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => zetaTrail('heartbeat ${_c.state.name}'),
      );
    }
    final fake = widget.channelForTesting;
    if (fake != null) unawaited(_c.attach(fake));
  }

  @override
  void didUpdateWidget(TomZetaOfficeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    // Another tab's controller in this place: follow it.
    oldWidget.controller.removeListener(_changed);
    unawaited(_notices?.cancel());
    widget.controller.addListener(_changed);
    _notices = widget.controller.notices.listen((n) {
      if (mounted) {
        widget.controller.host.notice(context, n.message, kind: n.kind);
      }
    });
    final fake = widget.channelForTesting;
    if (fake != null) unawaited(widget.controller.attach(fake));
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    unawaited(_notices?.cancel());
    _clock?.cancel();
    _heartbeat?.cancel();
    super.dispose();
  }

  void _changed() {
    // A state without the page takes the webview out of the tree, and its
    // channel dies with it: the controller lets go of it, so the next start
    // loads the page into the webview made then (it attaches itself).
    final channel = _webChannel;
    if (channel != null && !_showsPage(_c.state)) {
      _webChannel = null;
      _c.detach(channel);
    }
    if (mounted) setState(() {});
  }

  static bool _showsPage(TomZetaOfficeState s) =>
      s == TomZetaOfficeState.starting ||
      s == TomZetaOfficeState.open ||
      s == TomZetaOfficeState.saving;

  static double _mb(int bytes) => bytes / 1e6;

  /// A button graded by [grade]: left out at `none`, inactive with the
  /// not-permitted tooltip below `full`.
  Widget? _graded(TomAuthState grade, Widget Function(bool enabled) button) {
    if (!grade.isVisible) return null;
    if (grade.isInteractive) return button(true);
    return tomZetaLockedTip(
      texts.text('common.notPermittedText.label'),
      button(false),
    );
  }

  @override
  Widget buildContent(BuildContext context) {
    final s = _c.state;
    final showsPage = _showsPage(s);
    return Stack(
      children: [
        if (showsPage) Positioned.fill(child: _webview()),
        if (!showsPage)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: _panel(context),
            ),
          ),
        if (s == TomZetaOfficeState.starting)
          Positioned.fill(child: _starting(context)),
        if (s == TomZetaOfficeState.saving)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: LinearProgressIndicator(key: ValueKey('zeta-saving')),
          ),
      ],
    );
  }

  Widget _panel(BuildContext context) {
    final theme = Theme.of(context);
    Widget centred(List<Widget> children) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
    switch (_c.state) {
      case TomZetaOfficeState.checking:
      case TomZetaOfficeState.closed:
        return const Center(child: CircularProgressIndicator());
      case TomZetaOfficeState.needsDownload:
        final damaged =
            _c.cacheStatus?.state == TomZetaOfficeCacheState.damaged;
        final browser = _c.files.keptByBrowser;
        return centred([
          const Icon(Icons.cloud_download_outlined, size: 40),
          const SizedBox(height: 12),
          if (browser)
            TomText(
              key: const ValueKey('zeta-download-text'),
              tomId: 'download.browserText',
              params: {'name': _c.name, 'size': _mb(_c.downloadSize)},
              textAlign: TextAlign.center,
            )
          else
            TomText(
              key: const ValueKey('zeta-download-text'),
              tomId: 'download.machineText',
              params: {'size': _mb(_c.downloadSize)},
              textAlign: TextAlign.center,
            ),
          if (damaged) ...[
            const SizedBox(height: 8),
            TomText(
              key: const ValueKey('zeta-damaged'),
              tomId: 'download.damagedText',
              // The cache's own diagnostic (a file name and what is wrong
              // with it): runtime content.
              params: {'reason': _c.cacheStatus?.reason},
              style: TextStyle(color: theme.colorScheme.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 16),
          ?(browser
              ? _graded(
                  texts.grade('download.loadButton'),
                  (enabled) => TomFilledButton(
                    key: const ValueKey('zeta-download'),
                    tomId: 'download.loadButton',
                    params: {'size': _mb(_c.downloadSize)},
                    onPressed: enabled ? () => unawaited(_c.download()) : null,
                  ),
                )
              : _graded(
                  texts.grade('download.downloadButton'),
                  (enabled) => TomFilledButton(
                    key: const ValueKey('zeta-download'),
                    tomId: 'download.downloadButton',
                    params: {'size': _mb(_c.downloadSize)},
                    onPressed: enabled ? () => unawaited(_c.download()) : null,
                  ),
                )),
          ..._fileDownload(instead: true),
        ]);
      case TomZetaOfficeState.downloading:
        final total = _c.downloadSize;
        return centred([
          TomText(
            tomId: 'download.progressText',
            params: {'received': _mb(_c.downloadReceived), 'total': _mb(total)},
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            key: const ValueKey('zeta-download-progress'),
            value: total <= 0 ? null : _c.downloadReceived / total,
          ),
        ]);
      case TomZetaOfficeState.busy:
        return centred([
          TomText(
            key: const ValueKey('zeta-busy'),
            tomId: 'busy.busyText',
            textAlign: TextAlign.center,
          ),
        ]);
      case TomZetaOfficeState.processGone:
        return centred([
          TomText(
            key: const ValueKey('zeta-process-gone'),
            tomId: 'processGone.processGoneText',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ?_graded(
            texts.grade('processGone.reopenButton'),
            (enabled) => TomFilledButton(
              key: const ValueKey('zeta-reopen'),
              tomId: 'processGone.reopenButton',
              onPressed: enabled ? () => unawaited(_c.reload()) : null,
            ),
          ),
          ..._fileDownload(),
        ]);
      case TomZetaOfficeState.failed:
        return centred([
          SelectableText(
            _c.error ?? texts.text('failed.failedText.label'),
            key: const ValueKey('zeta-failed'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ?_graded(
            texts.grade('failed.tryAgainButton'),
            (enabled) => TomFilledButton(
              key: const ValueKey('zeta-try-again'),
              tomId: 'failed.tryAgainButton',
              onPressed: enabled ? () => unawaited(_c.prepare()) : null,
            ),
          ),
          ..._fileDownload(),
        ]);
      case TomZetaOfficeState.starting:
      case TomZetaOfficeState.open:
      case TomZetaOfficeState.saving:
        return const SizedBox.shrink();
    }
  }

  /// The fallback: the file itself as a download, when the host offers one
  /// (a browser).
  List<Widget> _fileDownload({bool instead = false}) {
    if (!_c.offersDownload) return const [];
    final button = instead
        ? _graded(
            texts.grade('file.downloadInsteadButton'),
            (enabled) => TomOutlinedButton(
              key: const ValueKey('zeta-file-download'),
              tomId: 'file.downloadInsteadButton',
              params: {'name': _c.name},
              icon: const Icon(Icons.download_outlined),
              onPressed: enabled ? () => unawaited(_c.downloadFile()) : null,
            ),
          )
        : _graded(
            texts.grade('file.downloadButton'),
            (enabled) => TomOutlinedButton(
              key: const ValueKey('zeta-file-download'),
              tomId: 'file.downloadButton',
              params: {'name': _c.name},
              icon: const Icon(Icons.download_outlined),
              onPressed: enabled ? () => unawaited(_c.downloadFile()) : null,
            ),
          );
    if (button == null) return const [];
    return [const SizedBox(height: 8), button];
  }

  Widget _starting(BuildContext context) {
    final started = _c.startedAt;
    final seconds = started == null
        ? 0
        : DateTime.now().difference(started).inSeconds;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TomText(
                tomId: 'starting.startingText',
                params: {'name': _c.name, 'seconds': seconds},
              ),
              const SizedBox(height: 12),
              const LinearProgressIndicator(key: ValueKey('zeta-starting')),
              const SizedBox(height: 8),
              Text(
                _c.statusText,
                key: const ValueKey('zeta-status'),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              TomText(
                tomId: 'starting.firstStartText',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _webview() {
    if (widget.channelForTesting != null) {
      return const ColoredBox(
        key: ValueKey('zeta-webview'),
        color: Color(0xFFE6E6E6),
      );
    }
    return InAppWebView(
      key: const ValueKey('zeta-webview'),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        isInspectable: kDebugMode,
        useShouldOverrideUrlLoading: true,
      ),
      onWebViewCreated: (web) {
        final channel = _webChannel = _WebViewChannel(web);
        web.addJavaScriptHandler(
          handlerName: 'forge',
          callback: (args) {
            if (args.isNotEmpty && args.first is Map) {
              channel.receive(Map<String, Object?>.from(args.first as Map));
            }
            return null;
          },
        );
        unawaited(_c.attach(channel));
      },
      shouldOverrideUrlLoading: (web, action) async {
        final url = action.request.url;
        final origin = _c.serving.origin;
        if (url != null && origin != null && url.origin == origin.origin) {
          return NavigationActionPolicy.ALLOW;
        }
        if (url != null && (url.scheme == 'http' || url.scheme == 'https')) {
          _c.host.openLink(url.toString());
        }
        return NavigationActionPolicy.CANCEL;
      },
      onConsoleMessage: (web, message) {
        if (message.messageLevel == ConsoleMessageLevel.ERROR) {
          zetaTrail('console: ${message.message}');
        }
      },
      // Through the channel, as the page's messages come: the controller
      // hears it whichever channel it has (a test's fake says it the same
      // way).
      onWebContentProcessDidTerminate: (web) {
        zetaTrail('webview: content process terminated');
        final channel = _webChannel;
        if (channel != null) {
          channel.receive(const {'type': 'processGone'});
        } else {
          _c.contentProcessGone();
        }
      },
    );
  }
}

class _WebViewChannel implements TomZetaOfficeChannel {
  _WebViewChannel(this.web);

  final InAppWebViewController web;
  final _messages = StreamController<Map<String, Object?>>.broadcast();

  void receive(Map<String, Object?> message) => _messages.add(message);

  @override
  Stream<Map<String, Object?>> get messages => _messages.stream;

  @override
  Future<void> load(Uri page) =>
      web.loadUrl(urlRequest: URLRequest(url: WebUri.uri(page)));

  @override
  Future<void> call(String function, [List<Object?> args = const []]) async {
    final call =
        'window.forgeBridge && window.forgeBridge.$function'
        '(${args.map(jsonEncode).join(', ')}); void 0;';
    // A page that does not answer (ZetaOffice's event loop stalled) must not
    // hang the caller: the bridge's calls answer through messages anyway.
    await web
        .evaluateJavascript(source: call)
        .timeout(_callTimeout, onTimeout: () => null);
  }

  static const _callTimeout = Duration(seconds: 10);

  @override
  Future<Uint8List?> snapshot() async {
    try {
      return await web.takeScreenshot().timeout(
        _callTimeout,
        onTimeout: () => null,
      );
    } catch (_) {
      return null; // a browser's webview takes none
    }
  }
}
