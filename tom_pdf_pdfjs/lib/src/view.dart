// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show ScopeCapture, TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart'
    show PdfNoticeBar, PdfToolbarRow, TomPdfGrades, tomPdfLockedTip;

import 'channel.dart';
import 'controller.dart';
import 'frame_call.dart' if (dart.library.js_interop) 'frame_call_web.dart';
import 'pdfjs_texts.dart';
import 'pdfjs_trail.dart';

/// The pdf.js view: pdf.js in the workspace's webview fork (macOS:
/// WKWebView), served by the controller's content site, in the mode the
/// host chose ([TomPdfJsController.mode]). Around it the same bars as the
/// PDFium editor (read-only, conflict, deleted), a find bar driving pdf.js's
/// search, and in `components` mode a toolbar drawn in Flutter.
///
/// Its words are `tom_pdf_pdfjs`' texts (`lib/resources/`), read under the
/// scope it is constructed in ([tomPdfJsScopeFor]: the package's own scope,
/// else the package's scope at the root); its grade is the element
/// `view.pdfJsView` there: `none` draws nothing, below `full` the document is
/// held read-only ([TomPdfJsController.checkGrade]): the page takes no edit,
/// the tools, undo and redo are greyed out under the not-permitted text,
/// while paging, zooming, finding, selecting and copying keep working. Each
/// control is an element of its own besides (`toolbar.zoomInIconButton`,
/// `toolbar.highlightIconButton`, ...): `none` leaves it out, below `full` it
/// is greyed out under the not-permitted text.
class TomPdfJsView extends TomStatefulWidget {
  TomPdfJsView({
    super.key,
    required this.controller,
    this.channelForTesting,
    this.onFind,
  });

  /// Cmd+F (in the page or in Flutter) and the toolbar's find button: the
  /// host's find bar (the Forge shell's) instead of the view's own, which
  /// then stays hidden.
  final VoidCallback? onFind;

  /// The controller.
  final TomPdfJsController controller;

  /// A channel instead of the webview (widget tests): no webview is built,
  /// the controller is attached to it.
  final TomPdfJsChannel? channelForTesting;

  @override
  State<TomPdfJsView> createState() => TomPdfJsViewState();
}

/// The view's state; integration tests reach the page through [evaluate].
class TomPdfJsViewState extends TomState<TomPdfJsView> {
  TomPdfJsController get _c => widget.controller;

  /// The scope the view's words and grades are read under.
  late final TomScope _scope = tomPdfJsScopeFor(widget.constructionScope);

  /// The view's words and grades outside widgets.
  late final TomTexts _texts = TomTexts(_scope);
  StreamSubscription<(String, String)>? _notices;
  StreamSubscription<String>? _shortcuts;
  bool _findVisible = false;
  final _findText = TextEditingController();
  final _findFocus = FocusNode(debugLabel: 'pdf.js find');
  bool _caseSensitive = false;
  bool _entireWord = false;

  @override
  void initState() {
    super.initState();
    _listen();
    final channel = widget.channelForTesting;
    if (channel != null) {
      _channel = channel;
      unawaited(_c.attach(channel));
    }
  }

  /// The webview's channel, once it exists.
  TomPdfJsChannel? _channel;

  void _listen() {
    _c.addListener(_changed);
    _notices = _c.notices.listen((n) {
      if (mounted) _c.host.notice(context, n.$2, kind: n.$1);
    });
    _shortcuts = _c.shortcuts.listen((key) {
      if (key == 'find') _requestFind();
    });
  }

  void _unlisten(TomPdfJsController c) {
    c.removeListener(_changed);
    unawaited(_notices?.cancel());
    unawaited(_shortcuts?.cancel());
  }

  @override
  void didUpdateWidget(TomPdfJsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      _unlisten(oldWidget.controller);
      unawaited(oldWidget.controller.detach());
      _listen();
      // The webview stays; the new controller takes it over.
      final channel = widget.channelForTesting ?? _channel;
      if (channel != null) {
        _channel = channel;
        unawaited(widget.controller.attach(channel));
      }
    }
  }

  @override
  void dispose() {
    _unlisten(_c);
    // The webview goes with this view: the controller must not call into it
    // (a close after the tab has gone would reach a disposed webview).
    final channel = _channel;
    if (channel != null) unawaited(_c.detach(channel));
    _findText.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _changed() {
    // A failure is shown without the webview (see build): it leaves the
    // tree, so the controller lets go of its channel and a reload gets a
    // new webview.
    if (_c.state == TomPdfJsState.failed) _webViewGone();
    if (mounted) setState(() {});
  }

  void _webViewGone() {
    final channel = _channel;
    if (channel is! _WebViewChannel) return;
    _channel = null;
    unawaited(_c.detach(channel));
  }

  /// Evaluates [source] in the page and answers its value: the integration
  /// tests drive pdf.js's own editors through the bridge's test hooks. Short
  /// expressions only; a test polls from Dart instead of waiting in the page.
  @visibleForTesting
  Future<Object?> evaluate(String source) async {
    final channel = _channel;
    if (channel is! _WebViewChannel) return null;
    return channel.web.evaluateJavascript(source: source);
  }

  /// Runs [body] as an async function in the page and answers its result
  /// (one promise, never a timer loop inside the page).
  @visibleForTesting
  Future<Object?> evaluateAsync(String body) async {
    final channel = _channel;
    if (channel is! _WebViewChannel) return null;
    final result = await channel.web.callAsyncJavaScript(functionBody: body);
    if (result?.error != null) throw StateError('${result!.error}');
    return result?.value;
  }

  /// The page as the webview shows it (PNG), or null without a webview:
  /// pdf.js's own dialogs are part of the page, so the evaluation's dialog
  /// checklist takes its screenshots through it.
  @visibleForTesting
  Future<Uint8List?> snapshot() async {
    final channel = _channel;
    if (channel is! _WebViewChannel) return null;
    return channel.web.takeScreenshot();
  }

  /// The host's find bar when it gives one, else the view's own.
  void _requestFind() {
    final onFind = widget.onFind;
    if (onFind != null) {
      onFind();
    } else {
      showFind();
    }
  }

  /// Shows the find bar (the shell's Cmd+F, or Cmd+F inside the webview).
  void showFind() {
    setState(() => _findVisible = true);
    _findFocus.requestFocus();
  }

  void _find({bool again = false, bool previous = false}) => unawaited(
    _c.find(
      _findText.text,
      caseSensitive: _caseSensitive,
      entireWord: _entireWord,
      again: again,
      previous: previous,
    ),
  );

  /// The not-permitted text where [grade] withholds an element, else `null`.
  String? _lockTip(TomAuthState grade) =>
      grade.isInteractive ? null : _texts.text('common.notPermittedText.label');

  @override
  Widget buildContent(BuildContext context) =>
      _scope.runInScope(() => _build(context));

  Widget _build(BuildContext context) {
    final grade = _texts.grade('view.pdfJsView');
    if (grade.isInteractive == _c.gradeReadOnly) {
      // The grade changed since the controller last took it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_c.checkGrade()),
      );
    }
    if (!grade.isVisible) {
      return const SizedBox.shrink(key: ValueKey('pdfjs-view-hidden'));
    }
    if (_c.state == TomPdfJsState.failed) return _failed(context);
    final scope = ScopeCapture();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _requestFind,
      },
      child: LayoutBuilder(
        builder: (context, constraints) =>
            scope.run(() => _body(context, constraints)),
      ),
    );
  }

  Widget _body(BuildContext context, BoxConstraints constraints) {
    final notices = [
      if (_c.isReadOnly)
        PdfNoticeBar(
          icon: Icons.lock_outline,
          text: _c.gradeReadOnly && !_c.hostReadOnly
              ? _texts.text('readOnly.notPermittedMessage.text')
              : _texts.text('readOnly.readOnlyMessage.text'),
          actions: [_saveAsCopyButton()],
        ),
      if (_c.conflict != null) _conflictBar(context),
      if (_c.isDeleted && _c.conflict == null)
        PdfNoticeBar(
          icon: Icons.delete_outline,
          text: _texts.text('deleted.deletedMessage.text'),
        ),
    ];
    return Column(
      children: [
        // The notices take at most two fifths of the height and scroll
        // beyond it, so a narrow pane keeps room for the document.
        if (notices.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.4),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: notices),
            ),
          ),
        if (_c.mode == TomPdfJsMode.components) _toolbar(context),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: _webview()),
              if (_c.state == TomPdfJsState.starting ||
                  _c.state == TomPdfJsState.opening)
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: LinearProgressIndicator(),
                ),
              if (_c.state == TomPdfJsState.saving)
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: LinearProgressIndicator(),
                ),
              if (_findVisible)
                Positioned(top: 8, right: 16, child: _findBar(context)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _webview() {
    if (widget.channelForTesting != null) {
      return const ColoredBox(
        key: ValueKey('pdfjs-webview'),
        color: Color(0xFFE6E6E6),
      );
    }
    return InAppWebView(
      key: const ValueKey('pdfjs-webview'),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        isInspectable: kDebugMode,
        useShouldOverrideUrlLoading: true,
      ),
      onWebViewCreated: (web) {
        final channel = _WebViewChannel(web);
        _channel = channel;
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
        if (url == null || !_c.content.isOpen) {
          return NavigationActionPolicy.CANCEL;
        }
        if (_c.content.allowsNavigation(url)) {
          return NavigationActionPolicy.ALLOW;
        }
        if (url.scheme == 'http' ||
            url.scheme == 'https' ||
            url.scheme == 'mailto') {
          _c.host.openLink(url.toString());
        }
        return NavigationActionPolicy.CANCEL;
      },
      onConsoleMessage: (web, message) {
        if (message.messageLevel == ConsoleMessageLevel.ERROR) {
          pdfJsTrail('console: ${message.message}');
        }
      },
      onWebContentProcessDidTerminate: (web) => _c.contentProcessTerminated(),
    );
  }

  /// *Save as copy* of the read-only bar and the conflict bar.
  Widget _saveAsCopyButton() {
    final grade = _texts.grade('common.saveAsCopyButton');
    if (!grade.isVisible) return const SizedBox.shrink();
    return tomPdfLockedTip(
      _lockTip(grade),
      TomTextButton(
        tomId: 'common.saveAsCopyButton',
        onPressed: grade.isInteractive
            ? () => unawaited(_c.saveAsCopy())
            : null,
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = _c.state == TomPdfJsState.open && !_c.isReadOnly;
    // While the document is held read-only (the host asks, or the user may
    // not change it), what would change it is shown disabled with the
    // not-permitted text.
    final refused = _c.readOnlyTooltip;
    final selectGrade = _texts.grade('toolbar.selectIconButton');
    final highlightGrade = _texts.grade('toolbar.highlightIconButton');
    final freeTextGrade = _texts.grade('toolbar.freeTextIconButton');
    final inkGrade = _texts.grade('toolbar.inkIconButton');
    final imageGrade = _texts.grade('toolbar.imageIconButton');
    final undoGrade = _texts.grade('toolbar.undoIconButton');
    final redoGrade = _texts.grade('toolbar.redoIconButton');
    final outGrade = _texts.grade('toolbar.zoomOutIconButton');
    final inGrade = _texts.grade('toolbar.zoomInIconButton');
    final widthGrade = _texts.grade('toolbar.fitWidthButton');
    final findGrade = _texts.grade('toolbar.findIconButton');
    // An annotation tool: the host's or the not-permitted text while it is
    // refused; selecting is never refused by the document.
    String? toolTip(TomAuthState grade, {bool select = false}) =>
        select ? _lockTip(grade) : refused ?? _lockTip(grade);
    VoidCallback? toolPressed(TomAuthState grade, int t) =>
        (enabled || t == TomPdfJsTool.none) && grade.isInteractive
        ? () => unawaited(_c.setTool(t))
        : null;
    Color? toolColor(int t) => _c.tool == t ? scheme.primary : null;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SizedBox(
        height: 36,
        // Scrolled sideways when the pane is narrower than the tools.
        child: PdfToolbarRow(
          children: [
            const SizedBox(width: 8),
            Text(
              _c.pageCount == 0
                  ? ''
                  : _texts.count('toolbar.pagesMessage', _c.pageCount),
            ),
            const SizedBox(width: 8),
            TomIconButton(
              key: const ValueKey('pdfjs-tool-none'),
              tomId: 'toolbar.selectIconButton',
              tooltip: toolTip(selectGrade, select: true),
              iconSize: 18,
              isSelected: _c.tool == TomPdfJsTool.none,
              color: toolColor(TomPdfJsTool.none),
              icon: const Icon(Icons.near_me_outlined),
              onPressed: toolPressed(selectGrade, TomPdfJsTool.none),
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-tool-highlight'),
              tomId: 'toolbar.highlightIconButton',
              tooltip: toolTip(highlightGrade),
              iconSize: 18,
              isSelected: _c.tool == TomPdfJsTool.highlight,
              color: toolColor(TomPdfJsTool.highlight),
              icon: const Icon(Icons.highlight),
              onPressed: toolPressed(highlightGrade, TomPdfJsTool.highlight),
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-tool-freeText'),
              tomId: 'toolbar.freeTextIconButton',
              tooltip: toolTip(freeTextGrade),
              iconSize: 18,
              isSelected: _c.tool == TomPdfJsTool.freeText,
              color: toolColor(TomPdfJsTool.freeText),
              icon: const Icon(Icons.text_fields),
              onPressed: toolPressed(freeTextGrade, TomPdfJsTool.freeText),
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-tool-ink'),
              tomId: 'toolbar.inkIconButton',
              tooltip: toolTip(inkGrade),
              iconSize: 18,
              isSelected: _c.tool == TomPdfJsTool.ink,
              color: toolColor(TomPdfJsTool.ink),
              icon: const Icon(Icons.draw_outlined),
              onPressed: toolPressed(inkGrade, TomPdfJsTool.ink),
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-tool-stamp'),
              tomId: 'toolbar.imageIconButton',
              tooltip: toolTip(imageGrade),
              iconSize: 18,
              isSelected: _c.tool == TomPdfJsTool.stamp,
              color: toolColor(TomPdfJsTool.stamp),
              icon: const Icon(Icons.image_outlined),
              onPressed: toolPressed(imageGrade, TomPdfJsTool.stamp),
            ),
            const VerticalDivider(width: 16),
            TomIconButton(
              key: const ValueKey('pdfjs-undo'),
              tomId: 'toolbar.undoIconButton',
              tooltip: refused ?? _lockTip(undoGrade),
              iconSize: 18,
              icon: const Icon(Icons.undo),
              onPressed: _c.canUndo && undoGrade.isInteractive
                  ? () => unawaited(_c.undo())
                  : null,
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-redo'),
              tomId: 'toolbar.redoIconButton',
              tooltip: refused ?? _lockTip(redoGrade),
              iconSize: 18,
              icon: const Icon(Icons.redo),
              onPressed: _c.canRedo && redoGrade.isInteractive
                  ? () => unawaited(_c.redo())
                  : null,
            ),
            const Spacer(),
            TomIconButton(
              tomId: 'toolbar.zoomOutIconButton',
              tooltip: _lockTip(outGrade),
              iconSize: 18,
              icon: const Icon(Icons.zoom_out),
              onPressed: outGrade.isInteractive
                  ? () => unawaited(_c.zoom('out'))
                  : null,
            ),
            TomIconButton(
              tomId: 'toolbar.zoomInIconButton',
              tooltip: _lockTip(inGrade),
              iconSize: 18,
              icon: const Icon(Icons.zoom_in),
              onPressed: inGrade.isInteractive
                  ? () => unawaited(_c.zoom('in'))
                  : null,
            ),
            if (widthGrade.isVisible)
              tomPdfLockedTip(
                _lockTip(widthGrade),
                TomTextButton(
                  tomId: 'toolbar.fitWidthButton',
                  onPressed: widthGrade.isInteractive
                      ? () => unawaited(_c.zoom('page-width'))
                      : null,
                ),
              ),
            TomIconButton(
              key: const ValueKey('pdfjs-find'),
              tomId: 'toolbar.findIconButton',
              tooltip: _lockTip(findGrade),
              iconSize: 18,
              icon: const Icon(Icons.search),
              onPressed: findGrade.isInteractive ? _requestFind : null,
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _findBar(BuildContext context) {
    final count = _c.findCount;
    final caseGrade = _texts.grade('find.matchCaseIconButton');
    final wordGrade = _texts.grade('find.wholeWordIconButton');
    final previousGrade = _texts.grade('find.previousIconButton');
    final nextGrade = _texts.grade('find.nextIconButton');
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 200,
              child: TomTextField(
                key: const ValueKey('pdfjs-find-field'),
                tomId: 'find.findSearchField',
                controller: _findText,
                focusNode: _findFocus,
                decoration: const InputDecoration(isDense: true),
                onChanged: (_) => _find(),
                onSubmitted: (_) => _find(again: true),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              count == null || _findText.text.isEmpty
                  ? ''
                  : count.total == 0
                  ? _texts.text('find.noMatchesText.label')
                  : _texts.text(
                      'find.matchCountText.label',
                      params: {'current': count.current, 'total': count.total},
                    ),
            ),
            TomIconButton(
              tomId: 'find.matchCaseIconButton',
              tooltip: _lockTip(caseGrade),
              iconSize: 18,
              isSelected: _caseSensitive,
              icon: const Icon(Icons.text_format),
              onPressed: caseGrade.isInteractive
                  ? () {
                      setState(() => _caseSensitive = !_caseSensitive);
                      _find();
                    }
                  : null,
            ),
            TomIconButton(
              tomId: 'find.wholeWordIconButton',
              tooltip: _lockTip(wordGrade),
              iconSize: 18,
              isSelected: _entireWord,
              icon: const Icon(Icons.space_bar),
              onPressed: wordGrade.isInteractive
                  ? () {
                      setState(() => _entireWord = !_entireWord);
                      _find();
                    }
                  : null,
            ),
            TomIconButton(
              tomId: 'find.previousIconButton',
              tooltip: _lockTip(previousGrade),
              iconSize: 18,
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: previousGrade.isInteractive
                  ? () => _find(again: true, previous: true)
                  : null,
            ),
            TomIconButton(
              tomId: 'find.nextIconButton',
              tooltip: _lockTip(nextGrade),
              iconSize: 18,
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: nextGrade.isInteractive
                  ? () => _find(again: true)
                  : null,
            ),
            TomIconButton(
              key: const ValueKey('pdfjs-find-close'),
              tomId: 'find.closeIconButton',
              iconSize: 18,
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() => _findVisible = false);
                _findText.clear();
                unawaited(_c.find(''));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _conflictBar(BuildContext context) {
    final deleted = _c.conflict!.deleted;
    final scope = ScopeCapture();
    final keepGrade = _texts.grade('conflict.keepMineButton');
    final confirmGrade = _texts.grade('conflict.confirmKeepMineButton');
    final theirsGrade = _texts.grade('conflict.takeTheirsButton');
    return PdfNoticeBar(
      icon: Icons.warning_amber,
      text: deleted
          ? _texts.text('conflict.deletedMessage.text')
          : _texts.text('conflict.changedMessage.text'),
      actions: [
        if (keepGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(keepGrade),
            TomTextButton(
              tomId: 'conflict.keepMineButton',
              onPressed: keepGrade.isInteractive
                  ? () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (context) => scope.run(
                          () => TomAlertDialog(
                            tomId: 'conflict.keepMineDialog',
                            content: deleted
                                ? TomText(tomId: 'conflict.rewriteText')
                                : TomText(tomId: 'conflict.loseChangesText'),
                            actions: [
                              TomTextButton(
                                tomId: 'common.cancelButton',
                                onPressed: () => Navigator.pop(context, false),
                              ),
                              tomPdfLockedTip(
                                _lockTip(confirmGrade),
                                TomFilledButton(
                                  tomId: 'conflict.confirmKeepMineButton',
                                  onPressed: confirmGrade.isInteractive
                                      ? () => Navigator.pop(context, true)
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (ok ?? false) await _c.keepMine();
                    }
                  : null,
            ),
          ),
        if (theirsGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(theirsGrade),
            TomTextButton(
              tomId: 'conflict.takeTheirsButton',
              onPressed: theirsGrade.isInteractive
                  ? () => unawaited(_c.takeTheirs())
                  : null,
            ),
          ),
        _saveAsCopyButton(),
      ],
    );
  }

  Widget _failed(BuildContext context) {
    final reloadGrade = _texts.grade('failure.reloadButton');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 32),
          const SizedBox(height: 8),
          Text(
            _c.failure ?? _texts.text('failure.couldNotOpenText.label'),
            textAlign: TextAlign.center,
          ),
          if (_c.content.isOpen && reloadGrade.isVisible) ...[
            const SizedBox(height: 8),
            tomPdfLockedTip(
              _lockTip(reloadGrade),
              TomTextButton(
                tomId: 'failure.reloadButton',
                onPressed: reloadGrade.isInteractive
                    ? () => unawaited(_c.reload())
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The real channel: the webview's controller.
final class _WebViewChannel implements TomPdfJsChannel {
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
    // Starts the function and returns: the page answers through messages.
    if (kIsWeb) {
      // A browser: posted to the iframe (its eval is refused by the page's
      // Content-Security-Policy).
      final posted = await postFrameCall(
        await web.getIFrameId(),
        function,
        args,
      );
      if (!posted) pdfJsTrail('call $function: no frame to post to');
      return;
    }
    final call =
        'window.forgeBridge && window.forgeBridge.$function'
        '(${args.map(jsonEncode).join(', ')}); void 0;';
    await web.evaluateJavascript(source: call);
  }
}
