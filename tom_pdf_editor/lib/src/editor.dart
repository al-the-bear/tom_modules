// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show ScopeCapture, TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'controller.dart';
import 'engine/engine.dart';
import 'pdf_editor_trail.dart';
import 'pdf_texts.dart';
import 'view/bars.dart';
import 'view/layout.dart';
import 'view/note_dialog.dart';
import 'view/pdf_view.dart';
import 'view/render_cache.dart';

/// The PDF editor widget: the page column, the page list (thumbnails and the
/// outline), the find bar, zoom, and the bars for read-only documents,
/// conflicts, passwords and failures. A host drives it through its
/// [controller].
///
/// Its words are `tom_pdf_editor`'s texts (`lib/resources/`), read under the
/// scope it is constructed in ([tomPdfEditorScopeFor]: the package's own
/// scope, else the package's scope at the root); its grade is the element
/// `editor.pdfEditor` there: `none` draws nothing, below `full` the document
/// is read-only (the controller reads the same grade): the tools, colours,
/// note editing, delete, undo and redo are greyed out under the not-permitted
/// text, while paging, zooming, finding, selecting and copying keep working.
/// Each control is an element of its own besides (`toolbar.zoomInIconButton`,
/// `annotation.highlightIconButton`, ...): `none` leaves it out, below `full`
/// it is greyed out under the not-permitted text.
class TomPdfEditor extends TomStatefulWidget {
  TomPdfEditor({
    super.key,
    required this.controller,
    this.onCopy,
    this.decoder = decodeBgra,
    this.showPageList = true,
    this.onFind,
  });

  /// Cmd+F and the zoom bar's find button: the host's find bar (the Forge
  /// shell's) instead of the editor's own, which then stays hidden.
  final VoidCallback? onFind;

  /// The controller.
  final TomPdfEditorController controller;

  /// Puts copied text on the clipboard; default: Flutter's plain-text
  /// clipboard.
  final Future<void> Function(String text)? onCopy;

  /// Decodes rendered pixels (a test may pass its own).
  final PdfImageDecoder decoder;

  /// Whether the page list shows.
  final bool showPageList;

  @override
  State<TomPdfEditor> createState() => _TomPdfEditorState();
}

class _TomPdfEditorState extends TomState<TomPdfEditor> {
  TomPdfEditorController get _c => widget.controller;
  final _cache = PdfRenderCache();
  double _zoom = 100;
  bool _zoomSet = false;
  StreamSubscription<(String, String)>? _notices;
  Timer? _heartbeat;
  FlutterExceptionHandler? _previousOnError;
  final _viewKey = GlobalKey<PdfPageViewState>();

  /// The scope the editor's words and grades are read under.
  late final TomScope _scope = tomPdfEditorScopeFor(widget.constructionScope);

  /// The editor's words and grades outside widgets.
  late final TomTexts _texts = TomTexts(_scope);

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _notices = _c.notices.listen((n) {
      if (mounted) _c.host.notice(context, n.$2, kind: n.$1);
    });
    if (kPdfEditorDebug) {
      _previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        pdfTrail('FlutterError: ${pdfErrorSummary(details)}');
        _previousOnError?.call(details);
      };
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => pdfTrail('heartbeat'),
      );
    }
  }

  @override
  void didUpdateWidget(TomPdfEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      unawaited(_notices?.cancel());
      widget.controller.addListener(_changed);
      _notices = widget.controller.notices.listen((n) {
        if (mounted) widget.controller.host.notice(context, n.$2, kind: n.$1);
      });
      _cache.clear();
      _zoomSet = false;
    }
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    if (kPdfEditorDebug) FlutterError.onError = _previousOnError;
    unawaited(_notices?.cancel());
    _c.removeListener(_changed);
    _cache.clear();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _setZoom(double zoom) {
    pdfTrail('zoom ${zoom.round()} %');
    setState(() {
      _zoom = zoom.clamp(10, 800);
      _zoomSet = true;
    });
    final p = _viewKey.currentState?.position;
    _c.rememberView(
      PdfViewPosition(
        page: p?.$1 ?? _c.viewPosition?.page ?? 0,
        offset: p?.$2 ?? _c.viewPosition?.offset ?? 0,
        zoom: _zoom,
      ),
    );
  }

  void _onPosition(int page, double offset) =>
      _c.rememberView(PdfViewPosition(page: page, offset: offset, zoom: _zoom));

  /// A position the host asked for ([TomPdfEditorController.restoreView]):
  /// the zoom now, the scroll once the pages are laid out at it.
  void _applyPendingView() {
    final pending = _c.takePendingView();
    if (pending == null) return;
    pdfTrail('restore view $pending');
    _zoom = pending.zoom.clamp(10, 800).toDouble();
    _zoomSet = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _viewKey.currentState?.scrollToPosition(pending.page, pending.offset);
      _c.rememberView(pending);
    });
  }

  Future<void> _copy(String text) async {
    final onCopy = widget.onCopy;
    if (onCopy != null) return onCopy(text);
    await Clipboard.setData(ClipboardData(text: text));
  }

  // The private widgets below are constructed here, in the package's scope,
  // and build in it.
  @override
  Widget buildContent(BuildContext context) =>
      _scope.runInScope(() => _build(context));

  Widget _build(BuildContext context) {
    if (!_texts.grade('editor.pdfEditor').isVisible) {
      return const SizedBox.shrink(key: ValueKey('pdf-editor-hidden'));
    }
    return switch (_c.state) {
      TomPdfEditorState.idle || TomPdfEditorState.opening => const Center(
        child: CircularProgressIndicator(),
      ),
      TomPdfEditorState.password => _PasswordPanel(controller: _c),
      TomPdfEditorState.failed ||
      TomPdfEditorState.closed => _FailurePanel(controller: _c),
      TomPdfEditorState.open || TomPdfEditorState.saving => _open(context),
    };
  }

  Widget _open(BuildContext context) {
    final info = _c.info!;
    _applyPendingView();
    final scope = ScopeCapture();
    return LayoutBuilder(
      builder: (context, constraints) => scope.run(() {
        final listWidth = widget.showPageList ? 168.0 : 0.0;
        if (!_zoomSet && info.pageCount > 0) {
          // Opens at fit width, at most 100 %.
          _zoom = fitWidthZoom(
            info.pages,
            constraints.maxWidth - listWidth,
          ).clamp(10, 100).toDouble();
        }
        final notices = [
          if (_c.isReadOnly) _ReadOnlyBar(controller: _c),
          if (info.encrypted) _EncryptedBar(controller: _c),
          if (_c.conflict != null) _ConflictBanner(controller: _c),
          if (_c.isDeleted && _c.conflict == null)
            PdfNoticeBar(
              icon: Icons.delete_outline,
              text: _texts.text('deleted.deletedMessage.text'),
            ),
        ];
        return Column(
          children: [
            // The notices take at most two fifths of the editor's height and
            // scroll beyond it, so a narrow pane keeps room for the pages.
            if (notices.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.4,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: notices,
                  ),
                ),
              ),
            _ZoomBar(
              zoom: _zoom,
              onZoom: _setZoom,
              onFitWidth: () => _setZoom(
                fitWidthZoom(info.pages, constraints.maxWidth - listWidth),
              ),
              onFitPage: () {
                final view = _viewKey.currentState;
                final page = view == null || !view.vertical.hasClients
                    ? 0
                    : view.layout.pageAt(view.vertical.offset + 1);
                _setZoom(
                  fitPageZoom(
                    info.pages[page],
                    Size(
                      constraints.maxWidth - listWidth,
                      constraints.maxHeight - 40,
                    ),
                  ),
                );
              },
              onFind: widget.onFind ?? _c.showFind,
              pageCount: info.pageCount,
            ),
            _AnnotationBar(controller: _c),
            Expanded(
              child: Row(
                children: [
                  if (widget.showPageList)
                    SizedBox(
                      width: listWidth,
                      child: _PageList(controller: _c, decoder: widget.decoder),
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: PdfPageView(
                            key: _viewKey,
                            controller: _c,
                            zoom: _zoom,
                            onZoom: _setZoom,
                            onCopy: _copy,
                            decoder: widget.decoder,
                            cache: _cache,
                            onPosition: _onPosition,
                            onFind: widget.onFind,
                          ),
                        ),
                        if (_c.findVisible)
                          Positioned(
                            top: 8,
                            right: 16,
                            child: _FindBar(controller: _c),
                          ),
                        if (_c.state == TomPdfEditorState.saving)
                          const Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            child: LinearProgressIndicator(),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// The not-permitted text where [grade] withholds an element, else `null`.
String? _lockTip(TomTexts texts, TomAuthState grade) =>
    grade.isInteractive ? null : texts.text('common.notPermittedText.label');

// --------------------------------------------------------------------- bars

class _ReadOnlyBar extends TomStatelessWidget {
  _ReadOnlyBar({required this.controller});

  final TomPdfEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final copyGrade = texts.grade('common.saveAsCopyButton');
    return PdfNoticeBar(
      icon: Icons.lock_outline,
      text: switch (controller.readOnlyReason!) {
        TomPdfReadOnlyReason.notWritable => texts.text(
          'readOnly.notWritableMessage.text',
        ),
        TomPdfReadOnlyReason.hostAsked => texts.text(
          'readOnly.hostAskedMessage.text',
        ),
        TomPdfReadOnlyReason.notPermitted => texts.text(
          'readOnly.notPermittedMessage.text',
        ),
      },
      actions: [
        if (copyGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(texts, copyGrade),
            TomTextButton(
              tomId: 'common.saveAsCopyButton',
              onPressed: copyGrade.isInteractive
                  ? () => unawaited(controller.saveAsCopy())
                  : null,
            ),
          ),
      ],
    );
  }
}

class _EncryptedBar extends TomStatelessWidget {
  _EncryptedBar({required this.controller});

  final TomPdfEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final scope = ScopeCapture();
    final copyGrade = texts.grade('encrypted.saveCopyButton');
    final okGrade = texts.grade('encrypted.saveUnencryptedButton');
    return PdfNoticeBar(
      icon: Icons.enhanced_encryption_outlined,
      text: texts.text('encrypted.encryptedMessage.text'),
      actions: [
        if (copyGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(texts, copyGrade),
            TomTextButton(
              key: const ValueKey('pdf-save-unencrypted'),
              tomId: 'encrypted.saveCopyButton',
              onPressed: copyGrade.isInteractive
                  ? () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (context) => scope.run(
                          () => TomAlertDialog(
                            tomId: 'encrypted.unencryptedCopyDialog',
                            content: TomText(
                              tomId: 'encrypted.unencryptedCopyText',
                            ),
                            actions: [
                              TomTextButton(
                                tomId: 'common.cancelButton',
                                onPressed: () => Navigator.pop(context, false),
                              ),
                              tomPdfLockedTip(
                                _lockTip(texts, okGrade),
                                TomFilledButton(
                                  key: const ValueKey(
                                    'pdf-save-unencrypted-ok',
                                  ),
                                  tomId: 'encrypted.saveUnencryptedButton',
                                  onPressed: okGrade.isInteractive
                                      ? () => Navigator.pop(context, true)
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (ok ?? false) await controller.saveUnencryptedCopy();
                    }
                  : null,
            ),
          ),
      ],
    );
  }
}

/// The colours offered for annotations.
const kPdfAnnotationColors = [
  0xFFFFEB3B, // yellow
  0xFF66BB6A, // green
  0xFF42A5F5, // blue
  0xFFEC407A, // pink
  0xFFE53935, // red
  0xFF212121, // black
];

class _AnnotationBar extends TomStatelessWidget {
  _AnnotationBar({required this.controller});

  final TomPdfEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final scope = TomScope.current;
    final c = controller;
    final enabled = c.canAnnotate;
    final selected = c.selectedAnnotation;
    final page = c.selectedAnnotationPage;
    final scheme = Theme.of(context).colorScheme;
    final current = selected?.color ?? c.toolColor(c.tool);
    // While the document is held read-only (the host asks, or the user may
    // not change it), what would change it is shown disabled with the
    // not-permitted text.
    final refused = c.readOnlyTooltip;
    String? toolTip(TomAuthState grade) => !enabled
        ? refused ?? texts.text('annotation.unavailableMessage.text')
        : _lockTip(texts, grade);
    VoidCallback? toolPressed(TomAuthState grade, PdfAnnotationTool t) =>
        enabled && grade.isInteractive ? () => c.setTool(t) : null;
    Color? toolColor(PdfAnnotationTool t) =>
        c.tool == t ? scheme.primary : null;
    final selectGrade = texts.grade('annotation.selectIconButton');
    final highlightGrade = texts.grade('annotation.highlightIconButton');
    final noteGrade = texts.grade('annotation.noteIconButton');
    final inkGrade = texts.grade('annotation.inkIconButton');
    final colorGrade = texts.grade('annotation.colorButton');
    final editGrade = texts.grade('annotation.editNoteIconButton');
    final deleteGrade = texts.grade('annotation.deleteIconButton');
    final undoGrade = texts.grade('annotation.undoIconButton');
    final redoGrade = texts.grade('annotation.redoIconButton');
    final undoLabel = c.undoLabel?.trim() ?? '';
    final colorTarget =
        selected != null || (c.tool != PdfAnnotationTool.select);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SizedBox(
        height: 36,
        child: PdfToolbarRow(
          children: [
            const SizedBox(width: 8),
            TomIconButton(
              key: const ValueKey('pdf-tool-select'),
              tomId: 'annotation.selectIconButton',
              tooltip: toolTip(selectGrade),
              iconSize: 18,
              isSelected: c.tool == PdfAnnotationTool.select,
              color: toolColor(PdfAnnotationTool.select),
              icon: const Icon(Icons.near_me_outlined),
              onPressed: toolPressed(selectGrade, PdfAnnotationTool.select),
            ),
            TomIconButton(
              key: const ValueKey('pdf-tool-highlight'),
              tomId: 'annotation.highlightIconButton',
              tooltip: toolTip(highlightGrade),
              iconSize: 18,
              isSelected: c.tool == PdfAnnotationTool.highlight,
              color: toolColor(PdfAnnotationTool.highlight),
              icon: const Icon(Icons.highlight),
              onPressed: toolPressed(
                highlightGrade,
                PdfAnnotationTool.highlight,
              ),
            ),
            TomIconButton(
              key: const ValueKey('pdf-tool-note'),
              tomId: 'annotation.noteIconButton',
              tooltip: toolTip(noteGrade),
              iconSize: 18,
              isSelected: c.tool == PdfAnnotationTool.note,
              color: toolColor(PdfAnnotationTool.note),
              icon: const Icon(Icons.sticky_note_2_outlined),
              onPressed: toolPressed(noteGrade, PdfAnnotationTool.note),
            ),
            TomIconButton(
              key: const ValueKey('pdf-tool-ink'),
              tomId: 'annotation.inkIconButton',
              tooltip: toolTip(inkGrade),
              iconSize: 18,
              isSelected: c.tool == PdfAnnotationTool.ink,
              color: toolColor(PdfAnnotationTool.ink),
              icon: const Icon(Icons.draw_outlined),
              onPressed: toolPressed(inkGrade, PdfAnnotationTool.ink),
            ),
            const VerticalDivider(width: 16),
            if (colorGrade.isVisible)
              for (final color in kPdfAnnotationColors)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: tomPdfLockedTip(
                    enabled ? _lockTip(texts, colorGrade) : refused,
                    InkWell(
                      key: ValueKey('pdf-color-${color.toRadixString(16)}'),
                      onTap: enabled && colorTarget && colorGrade.isInteractive
                          ? () {
                              if (selected != null) {
                                unawaited(
                                  c.recolorAnnotation(
                                    page!,
                                    selected.id,
                                    color,
                                  ),
                                );
                              } else {
                                c.setToolColor(c.tool, color);
                              }
                            }
                          : null,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Color(
                            enabled && colorTarget && colorGrade.isInteractive
                                ? color
                                : color & 0x55FFFFFF,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                (current & 0xFFFFFF) == (color & 0xFFFFFF) &&
                                    colorTarget
                                ? scheme.primary
                                : scheme.outlineVariant,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            if (selected != null) ...[
              const VerticalDivider(width: 16),
              if (selected.kind == PdfAnnotationKind.note)
                TomIconButton(
                  key: const ValueKey('pdf-edit-note'),
                  tomId: 'annotation.editNoteIconButton',
                  tooltip: enabled ? _lockTip(texts, editGrade) : refused,
                  iconSize: 18,
                  icon: const Icon(Icons.edit_note),
                  onPressed: enabled && editGrade.isInteractive
                      ? () async {
                          final text = await showPdfNoteDialog(
                            context,
                            scope: scope,
                            initial: selected.contents,
                          );
                          if (text != null) {
                            await c.setNoteText(page!, selected.id, text);
                          }
                        }
                      : null,
                ),
              TomIconButton(
                key: const ValueKey('pdf-delete-annotation'),
                tomId: 'annotation.deleteIconButton',
                tooltip: enabled ? _lockTip(texts, deleteGrade) : refused,
                iconSize: 18,
                icon: const Icon(Icons.delete_outline),
                onPressed: enabled && deleteGrade.isInteractive
                    ? () => unawaited(c.deleteAnnotation(page!, selected.id))
                    : null,
              ),
            ],
            const Spacer(),
            TomIconButton(
              key: const ValueKey('pdf-undo'),
              tomId: 'annotation.undoIconButton',
              tooltip:
                  refused ??
                  _lockTip(texts, undoGrade) ??
                  (c.canUndo && undoLabel.isNotEmpty
                      ? texts.text(
                          'annotation.undoLabelMessage.text',
                          params: {'label': undoLabel},
                        )
                      : null),
              iconSize: 18,
              icon: const Icon(Icons.undo),
              onPressed: c.canUndo && undoGrade.isInteractive
                  ? () => unawaited(c.undo())
                  : null,
            ),
            TomIconButton(
              key: const ValueKey('pdf-redo'),
              tomId: 'annotation.redoIconButton',
              tooltip: refused ?? _lockTip(texts, redoGrade),
              iconSize: 18,
              icon: const Icon(Icons.redo),
              onPressed: c.canRedo && redoGrade.isInteractive
                  ? () => unawaited(c.redo())
                  : null,
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _ConflictBanner extends TomStatelessWidget {
  _ConflictBanner({required this.controller});

  final TomPdfEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final scope = ScopeCapture();
    final deleted = controller.conflict!.deleted;
    final keepGrade = texts.grade('conflict.keepMineButton');
    final confirmGrade = texts.grade('conflict.confirmKeepMineButton');
    final theirsGrade = texts.grade('conflict.takeTheirsButton');
    final copyGrade = texts.grade('common.saveAsCopyButton');
    return PdfNoticeBar(
      icon: Icons.warning_amber,
      text: deleted
          ? texts.text('conflict.deletedMessage.text')
          : texts.text('conflict.changedMessage.text'),
      actions: [
        if (keepGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(texts, keepGrade),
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
                                _lockTip(texts, confirmGrade),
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
                      if (ok ?? false) await controller.keepMine();
                    }
                  : null,
            ),
          ),
        if (theirsGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(texts, theirsGrade),
            TomTextButton(
              tomId: 'conflict.takeTheirsButton',
              onPressed: theirsGrade.isInteractive
                  ? () => unawaited(controller.takeTheirs())
                  : null,
            ),
          ),
        if (copyGrade.isVisible)
          tomPdfLockedTip(
            _lockTip(texts, copyGrade),
            TomTextButton(
              tomId: 'common.saveAsCopyButton',
              onPressed: copyGrade.isInteractive
                  ? () => unawaited(controller.saveAsCopy())
                  : null,
            ),
          ),
      ],
    );
  }
}

class _ZoomBar extends TomStatelessWidget {
  _ZoomBar({
    required this.zoom,
    required this.onZoom,
    required this.onFitWidth,
    required this.onFitPage,
    required this.onFind,
    required this.pageCount,
  });

  final double zoom;
  final ValueChanged<double> onZoom;
  final VoidCallback onFitWidth;
  final VoidCallback onFitPage;
  final VoidCallback onFind;
  final int pageCount;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final outGrade = texts.grade('toolbar.zoomOutIconButton');
    final inGrade = texts.grade('toolbar.zoomInIconButton');
    final widthGrade = texts.grade('toolbar.fitWidthButton');
    final pageGrade = texts.grade('toolbar.fitPageButton');
    final findGrade = texts.grade('toolbar.findIconButton');
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SizedBox(
        height: 36,
        child: PdfToolbarRow(
          children: [
            const SizedBox(width: 8),
            Text(texts.count('toolbar.pagesMessage', pageCount)),
            const Spacer(),
            TomIconButton(
              tomId: 'toolbar.zoomOutIconButton',
              tooltip: _lockTip(texts, outGrade),
              iconSize: 18,
              icon: const Icon(Icons.zoom_out),
              onPressed: outGrade.isInteractive
                  ? () => onZoom(zoomStepDown(zoom))
                  : null,
            ),
            SizedBox(
              width: 48,
              child: TomText(
                tomId: 'toolbar.zoomText',
                params: {'zoom': zoom.round()},
                textAlign: TextAlign.center,
              ),
            ),
            TomIconButton(
              tomId: 'toolbar.zoomInIconButton',
              tooltip: _lockTip(texts, inGrade),
              iconSize: 18,
              icon: const Icon(Icons.zoom_in),
              onPressed: inGrade.isInteractive
                  ? () => onZoom(zoomStepUp(zoom))
                  : null,
            ),
            if (widthGrade.isVisible)
              tomPdfLockedTip(
                _lockTip(texts, widthGrade),
                TomTextButton(
                  tomId: 'toolbar.fitWidthButton',
                  onPressed: widthGrade.isInteractive ? onFitWidth : null,
                ),
              ),
            if (pageGrade.isVisible)
              tomPdfLockedTip(
                _lockTip(texts, pageGrade),
                TomTextButton(
                  tomId: 'toolbar.fitPageButton',
                  onPressed: pageGrade.isInteractive ? onFitPage : null,
                ),
              ),
            TomIconButton(
              tomId: 'toolbar.findIconButton',
              tooltip: _lockTip(texts, findGrade),
              iconSize: 18,
              icon: const Icon(Icons.search),
              onPressed: findGrade.isInteractive ? onFind : null,
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- find bar

class _FindBar extends TomStatefulWidget {
  _FindBar({required this.controller});

  final TomPdfEditorController controller;

  @override
  State<_FindBar> createState() => _FindBarState();
}

class _FindBarState extends TomState<_FindBar> {
  late final _text = TextEditingController(text: widget.controller.findTerm);
  bool _case = false;
  bool _word = false;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _search() =>
      widget.controller.find(_text.text, matchCase: _case, wholeWord: _word);

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final c = widget.controller;
    final caseGrade = texts.grade('find.matchCaseCheckbox');
    final wordGrade = texts.grade('find.wholeWordCheckbox');
    final previousGrade = texts.grade('find.previousIconButton');
    final nextGrade = texts.grade('find.nextIconButton');
    final count = c.hits.isEmpty
        ? (c.findTerm.isEmpty
              ? ''
              : (c.searching ? '…' : texts.text('find.noMatchesText.label')))
        : c.searching
        ? texts.text(
            'find.searchingMatchCountText.label',
            params: {'current': c.currentHit + 1, 'total': c.hits.length},
          )
        : texts.text(
            'find.matchCountText.label',
            params: {'current': c.currentHit + 1, 'total': c.hits.length},
          );
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 200,
              child: TomTextField(
                key: const ValueKey('pdf-find-field'),
                tomId: 'find.findSearchField',
                controller: _text,
                focusNode: _focus,
                decoration: const InputDecoration(isDense: true),
                onSubmitted: (_) =>
                    c.findTerm == _text.text && c.hits.isNotEmpty
                    ? c.nextHit()
                    : _search(),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: Text(count, key: const ValueKey('pdf-find-count')),
            ),
            if (caseGrade.isVisible) ...[
              TomTooltip(
                tomId: 'find.matchCaseTooltip',
                message: _lockTip(texts, caseGrade),
                child: Checkbox(
                  value: _case,
                  onChanged: caseGrade.isInteractive
                      ? (v) {
                          setState(() => _case = v ?? false);
                          _search();
                        }
                      : null,
                ),
              ),
              TomText(tomId: 'find.matchCaseText'),
            ],
            if (wordGrade.isVisible) ...[
              TomTooltip(
                tomId: 'find.wholeWordTooltip',
                message: _lockTip(texts, wordGrade),
                child: Checkbox(
                  value: _word,
                  onChanged: wordGrade.isInteractive
                      ? (v) {
                          setState(() => _word = v ?? false);
                          _search();
                        }
                      : null,
                ),
              ),
              TomText(tomId: 'find.wholeWordText'),
            ],
            TomIconButton(
              tomId: 'find.previousIconButton',
              tooltip: _lockTip(texts, previousGrade),
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: previousGrade.isInteractive ? c.previousHit : null,
            ),
            TomIconButton(
              tomId: 'find.nextIconButton',
              tooltip: _lockTip(texts, nextGrade),
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: nextGrade.isInteractive ? c.nextHit : null,
            ),
            TomIconButton(
              tomId: 'find.closeIconButton',
              icon: const Icon(Icons.close),
              onPressed: c.hideFind,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- page list

class _PageList extends TomStatefulWidget {
  _PageList({required this.controller, required this.decoder});

  final TomPdfEditorController controller;
  final PdfImageDecoder decoder;

  @override
  State<_PageList> createState() => _PageListState();
}

class _PageListState extends TomState<_PageList> {
  // Thumbnails 120 logical pixels wide, at most 200 kept.
  final _thumbs = <int, ui.Image>{};
  final _thumbVersions = <int, int>{};
  final _pending = <int, int>{};
  int _generation = -1;
  bool _outline = false;

  TomPdfEditorController get _c => widget.controller;

  @override
  void didUpdateWidget(_PageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      for (final t in _pending.values) {
        oldWidget.controller.engine?.cancel(t);
      }
      _pending.clear();
      for (final i in _thumbs.values) {
        i.dispose();
      }
      _thumbs.clear();
      _generation = -1;
    }
  }

  @override
  void dispose() {
    for (final t in _pending.values) {
      _c.engine?.cancel(t);
    }
    for (final i in _thumbs.values) {
      i.dispose();
    }
    super.dispose();
  }

  void _need(int page, double dpr) {
    final info = _c.info;
    final engine = _c.engine;
    if (info == null || engine == null) return;
    final version = _c.pageVersion(page);
    if ((_thumbs.containsKey(page) && _thumbVersions[page] == version) ||
        _pending.containsKey(page)) {
      return;
    }
    final size = info.pages[page];
    final scale = 120 * dpr / size.width;
    final ticket = nextPdfRenderTicket();
    _pending[page] = ticket;
    final generation = _c.generation;
    unawaited(
      engine
          .render(
            info.handle,
            page,
            scale: scale,
            x: 0,
            y: 0,
            pxW: (size.width * scale).round().clamp(1, 4096),
            pxH: (size.height * scale).round().clamp(1, 4096),
            priority: PdfRenderPriority.thumbnail,
            ticket: ticket,
          )
          .then((r) async {
            final own = _pending[page] == ticket;
            if (own) _pending.remove(page);
            if (r == null ||
                !mounted ||
                generation != _c.generation ||
                _c.info == null) {
              if (r == null && own && mounted && generation == _c.generation) {
                // Dropped without a cancel: the next build asks again.
                pdfTrail('thumbnail $page ticket $ticket answered null');
                setState(() {});
              }
              return;
            }
            final image = await widget.decoder(r.bgra, r.pxW, r.pxH);
            if (!mounted) {
              image.dispose();
              return;
            }
            _thumbs.remove(page)?.dispose();
            _thumbs[page] = image;
            _thumbVersions[page] = version;
            while (_thumbs.length > 200) {
              _thumbs.remove(_thumbs.keys.first)!.dispose();
            }
            setState(() {});
          })
          .catchError((Object e, StackTrace s) {
            _pending.remove(page);
            // A thumbnail the document's closing overtook is no error.
            if (_c.isOpenDocument(info.handle) && generation == _c.generation) {
              pdfReport(e, s, 'thumbnail $page');
            }
          }),
    );
  }

  @override
  Widget buildContent(BuildContext context) {
    final info = _c.info!;
    final texts = TomTexts();
    if (_generation != _c.generation) {
      _generation = _c.generation;
      for (final i in _thumbs.values) {
        i.dispose();
      }
      _thumbs.clear();
      _pending.clear();
    }
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final hasOutline = info.outline.isNotEmpty;
    final pagesGrade = texts.grade('pages.pagesButton');
    final outlineGrade = texts.grade('pages.outlineButton');
    // A list the user may not switch to is not offered.
    final outline =
        _outline && hasOutline && outlineGrade.isInteractive ||
        !pagesGrade.isVisible && hasOutline && outlineGrade.isVisible;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          if (hasOutline)
            Row(
              children: [
                if (pagesGrade.isVisible)
                  Expanded(
                    child: tomPdfLockedTip(
                      _lockTip(texts, pagesGrade),
                      TomTextButton(
                        tomId: 'pages.pagesButton',
                        onPressed: pagesGrade.isInteractive
                            ? () => setState(() => _outline = false)
                            : null,
                        child: Text(
                          texts.text('pages.pagesButton.label'),
                          style: TextStyle(
                            fontWeight: outline ? null : FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (outlineGrade.isVisible)
                  Expanded(
                    child: tomPdfLockedTip(
                      _lockTip(texts, outlineGrade),
                      TomTextButton(
                        tomId: 'pages.outlineButton',
                        onPressed: outlineGrade.isInteractive
                            ? () => setState(() => _outline = true)
                            : null,
                        child: Text(
                          texts.text('pages.outlineButton.label'),
                          style: TextStyle(
                            fontWeight: outline ? FontWeight.bold : null,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          Expanded(
            child: outline
                ? ListView(children: _outlineTiles(info.outline, 0))
                : ListView.builder(
                    itemCount: info.pageCount,
                    itemExtent: null,
                    itemBuilder: (context, page) {
                      _need(page, dpr);
                      final size = info.pages[page];
                      final image = _thumbs[page];
                      return InkWell(
                        key: ValueKey('pdf-thumb-$page'),
                        onTap: () => _c.scrollRequest.value = (page, null),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              SizedBox(
                                width: 120,
                                height: 120 * size.height / size.width,
                                child: image == null
                                    ? const ColoredBox(color: Color(0xFFE6E6E6))
                                    : RawImage(
                                        image: image,
                                        fit: BoxFit.contain,
                                      ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${page + 1}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _outlineTiles(List<PdfOutlineEntry> entries, int depth) => [
    for (final e in entries) ...[
      InkWell(
        onTap: e.page == null
            ? null
            : () => _c.scrollRequest.value = (e.page!, null),
        child: Padding(
          padding: EdgeInsets.only(
            left: 8.0 + depth * 12,
            top: 4,
            bottom: 4,
            right: 4,
          ),
          child: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      ),
      ..._outlineTiles(e.children, depth + 1),
    ],
  ];
}

// --------------------------------------------------------- password, failure

class _PasswordPanel extends TomStatefulWidget {
  _PasswordPanel({required this.controller});

  final TomPdfEditorController controller;

  @override
  State<_PasswordPanel> createState() => _PasswordPanelState();
}

class _PasswordPanelState extends TomState<_PasswordPanel> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _text.text;
    _text.clear();
    unawaited(widget.controller.answerPassword(value));
  }

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final c = widget.controller;
    final openGrade = texts.grade('password.openButton');
    // At most 360 px wide, and scrolled when the pane is lower than it.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TomText(
                    tomId: 'password.protectedText',
                    params: {'name': c.name},
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (c.passwordWrong)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TomText(
                        tomId: 'password.wrongPasswordText',
                        params: {'attempt': c.passwordAttempt, 'attempts': 3},
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TomTextField(
                    key: const ValueKey('pdf-password-field'),
                    tomId: 'password.passwordField',
                    controller: _text,
                    obscureText: true,
                    autofocus: true,
                    onSubmitted: openGrade.isInteractive
                        ? (_) => _submit()
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      children: [
                        TomTextButton(
                          tomId: 'common.cancelButton',
                          onPressed: () => unawaited(c.answerPassword(null)),
                        ),
                        if (openGrade.isVisible)
                          tomPdfLockedTip(
                            _lockTip(texts, openGrade),
                            TomFilledButton(
                              tomId: 'password.openButton',
                              onPressed: openGrade.isInteractive
                                  ? _submit
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FailurePanel extends TomStatelessWidget {
  _FailurePanel({required this.controller});

  final TomPdfEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final retryGrade = texts.grade('failure.tryAgainButton');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 40,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              controller.failure ?? texts.text('failure.closedText.label'),
              textAlign: TextAlign.center,
              key: const ValueKey('pdf-failure'),
            ),
            if (controller.state == TomPdfEditorState.failed &&
                retryGrade.isVisible) ...[
              const SizedBox(height: 12),
              tomPdfLockedTip(
                _lockTip(texts, retryGrade),
                TomTextButton(
                  tomId: 'failure.tryAgainButton',
                  onPressed: retryGrade.isInteractive
                      ? () => unawaited(controller.open())
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
