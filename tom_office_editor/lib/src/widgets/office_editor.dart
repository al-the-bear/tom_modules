// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_office_protocol/tom_office_protocol.dart';
import 'package:tom_ui_support/tom_ui_support.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';

import '../callbacks.dart';
import '../controller.dart';
import '../office_editor_texts.dart';
import '../office_editor_trail.dart';
import '../ribbon/ribbon.dart';
import '../ribbon/ribbon_model.dart';
import 'dialog_layer.dart';
import 'document_view.dart';
import 'panels.dart';

/// The office editor: one document served by its helper, with the panels
/// around it (`part-office-editor`): the ribbon, LibreOffice's dialogs, the
/// bars, the find bar and the status line.
///
/// Its words are `tom_office_editor`'s texts (`lib/resources/`), read under
/// the scope the editor is constructed in (the package's own at the root
/// when that is no scope the package is mounted under); its grade is the
/// element `editor.officeEditor` there: `none` draws nothing, below `full`
/// the document is held read-only ([TomOfficeEditorController.
/// setAuthorizationReadOnly]) and every control that would change it is
/// inactive and says the user may not change it, while viewing, selecting,
/// copying and saving a copy keep working.
class TomOfficeEditor extends TomStatefulWidget {
  /// The editor of [controller]'s document. The detection callbacks add
  /// their buttons to the view of a missing, old or quarantined
  /// LibreOffice; the view grades them itself.
  TomOfficeEditor({
    super.key,
    required this.controller,
    this.onCheckAgain,
    this.onChooseLibreOffice,
    this.onOpenLibreOffice,
    this.focusNode,
    this.showRibbon = true,
  });

  /// The document.
  final TomOfficeEditorController controller;

  /// *Check again* (detection runs again; the host then reopens).
  final VoidCallback? onCheckAgain;

  /// *Choose LibreOffice…*.
  final VoidCallback? onChooseLibreOffice;

  /// *Open LibreOffice* for a quarantined copy.
  final VoidCallback? onOpenLibreOffice;

  /// The document view's focus node.
  final FocusNode? focusNode;

  /// Whether the ribbon is shown above the document.
  final bool showRibbon;

  @override
  TomScope get constructionScope =>
      tomOfficeEditorScopeFor(super.constructionScope);

  @override
  State<TomOfficeEditor> createState() => TomOfficeEditorWidgetState();
}

/// The editor widget's state.
class TomOfficeEditorWidgetState extends TomState<TomOfficeEditor> {
  /// The editor's words and grades, under its construction scope.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  final _viewKey = GlobalKey<TomOfficeDocumentViewState>();
  StreamSubscription<TomOfficeNotice>? _notices;
  int? _zoom = 100;
  Timer? _heartbeat;
  FlutterExceptionHandler? _previousOnError;
  TomOfficeSheetHeaders? _headers;
  OfficeTwipRect? _visible;
  Timer? _headerTimer;

  TomOfficeEditorController get _c => widget.controller;

  /// The document view (for a host's tests).
  TomOfficeDocumentViewState? get documentView => _viewKey.currentState;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _notices = _c.notices.listen(_showNotice);
    if (kOfficeEditorDebug) {
      officeTrail('editor init ${_c.host.name}');
      _heartbeat = Timer.periodic(
        const Duration(seconds: 1),
        (_) => officeTrail('heartbeat ${_c.state.name}'),
      );
      _previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        officeTrail('FLUTTER ERROR ${details.exceptionAsString()}');
        (_previousOnError ?? FlutterError.presentError)(details);
      };
    }
  }

  @override
  void didUpdateWidget(TomOfficeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      unawaited(_notices?.cancel());
      _notices = widget.controller.notices.listen(_showNotice);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    unawaited(_notices?.cancel());
    _headerTimer?.cancel();
    _heartbeat?.cancel();
    if (_heartbeat != null) {
      FlutterError.onError = _previousOnError;
      officeTrail('editor dispose ${_c.host.name}');
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _showNotice(TomOfficeNotice notice) {
    if (!mounted) return;
    _c.host.notice(context, notice.message, kind: notice.kind);
  }

  // ------------------------------------------------------- the conflict

  Future<void> _keepMine() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => widget.constructionScope.runInScope(
        () => TomAlertDialog(
          tomId: 'conflict.keepMineDialog',
          content: TomText(
            tomId: 'conflict.keepMineText',
            params: {'name': _c.host.name},
          ),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              onPressed: () => Navigator.pop(context, false),
            ),
            TomFilledButton(
              key: const ValueKey('office-keep-mine-confirm'),
              tomId: 'conflict.replaceButton',
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await _c.keepMine();
  }

  Future<void> _saveAsCopy() async {
    var keepPassword = true;
    if (_c.isPasswordProtected) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => widget.constructionScope.runInScope(
          () => TomAlertDialog(
            tomId: 'copy.saveCopyDialog',
            content: TomText(
              tomId: 'copy.passwordText',
              params: {'name': _c.host.name},
            ),
            actions: [
              TomTextButton(
                tomId: 'common.cancelButton',
                onPressed: () => Navigator.pop(context),
              ),
              TomTextButton(
                key: const ValueKey('office-copy-unencrypted'),
                tomId: 'copy.withoutPasswordButton',
                onPressed: () => Navigator.pop(context, false),
              ),
              TomFilledButton(
                key: const ValueKey('office-copy-confirm'),
                tomId: 'copy.withPasswordButton',
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      keepPassword = choice;
    }
    await _c.saveAsCopy(keepPassword: keepPassword);
  }

  // ------------------------------------------------------------ ribbon

  void _local(RibbonLocalAction action) {
    final view = _viewKey.currentState;
    switch (action) {
      case RibbonLocalAction.copy:
        view?.perform(TomOfficeEditCommand.copy);
      case RibbonLocalAction.cut:
        view?.perform(TomOfficeEditCommand.cut);
      case RibbonLocalAction.paste:
        view?.perform(TomOfficeEditCommand.paste);
      case RibbonLocalAction.zoomIn:
      case RibbonLocalAction.zoomOut:
        final now = _zoom ?? _c.zoom;
        final up = action == RibbonLocalAction.zoomIn;
        setState(
          () => _zoom = up
              ? kOfficeZoomSteps.firstWhere(
                  (z) => z > now,
                  orElse: () => kOfficeZoomSteps.last,
                )
              : kOfficeZoomSteps.lastWhere(
                  (z) => z < now,
                  orElse: () => kOfficeZoomSteps.first,
                ),
        );
      case RibbonLocalAction.insertImage:
        unawaited(_c.insertImage());
    }
  }

  // ----------------------------------------------------- sheet headers

  void _onVisible(OfficeTwipRect visible) {
    _visible = visible;
    if (_c.docType != OfficeDocType.spreadsheet) return;
    _headerTimer?.cancel();
    _headerTimer = Timer(const Duration(milliseconds: 100), () async {
      final v = _visible;
      if (v == null) return;
      // From the sheet's origin, so the sizes are absolute.
      final headers = await _c.sheetHeaders(
        OfficeTwipRect(0, 0, v.x + v.w, v.y + v.h),
      );
      if (mounted) setState(() => _headers = headers);
    });
  }

  // ------------------------------------------------------------- build

  /// Holds the document read-only while the editor's grade is below `full`
  /// (after the frame: a build changes nothing).
  void _followGrade(TomAuthState grade) {
    final readOnly = !grade.isInteractive;
    if (_c.authorizationReadOnly == readOnly) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _c.setAuthorizationReadOnly(readOnly);
    });
  }

  /// [grade] narrowed by the editor's own when the element changes the
  /// document.
  TomAuthState _editGrade(TomAuthState grade) =>
      grade.narrow(texts.grade('editor.officeEditor'));

  @override
  Widget buildContent(BuildContext context) {
    final grade = texts.grade('editor.officeEditor');
    _followGrade(grade);
    if (!grade.isVisible) return const SizedBox.shrink();
    final notPermitted = texts.text('common.notPermittedText.label');
    switch (_c.state) {
      case TomOfficeEditorState.idle:
      case TomOfficeEditorState.opening:
        return _Loading(name: _c.host.name, progress: _c.progress);
      case TomOfficeEditorState.unavailable:
        return TomOfficeDetectionView(
          installation:
              _c.installation ??
              const LibreOfficeInstallation(state: LibreOfficeState.missing),
          onCheckAgain: widget.onCheckAgain,
          onChooseLibreOffice: widget.onChooseLibreOffice,
          onOpenLibreOffice: widget.onOpenLibreOffice,
          onOpenDownloadPage: () => _c.host.openLink(kLibreOfficeDownloadUrl),
        );
      case TomOfficeEditorState.password:
        return TomOfficePasswordPanel(
          name: _c.host.name,
          request: _c.passwordRequest!,
          onAnswer: _c.answerPassword,
          onAnswerRemembered: _c.answerPassword,
        );
      case TomOfficeEditorState.stopped:
        final recovery = _c.recovery;
        return TomOfficeMessageView(
          key: const ValueKey('office-stopped'),
          message: recovery == null
              ? texts.text('stopped.stoppedText.label')
              : texts.text(
                  'stopped.stoppedKeptText.label',
                  params: {'time': recovery.written},
                ),
          detail: _c.stopDescription,
          actions: [
            if (recovery != null)
              ?tomOfficeGradedButton(
                _editGrade(texts.grade('stopped.restoreButton')),
                notPermitted,
                () => unawaited(_c.restoreRecovery()),
                (onPressed) => TomFilledButton(
                  key: const ValueKey('office-stopped-restore'),
                  tomId: 'stopped.restoreButton',
                  onPressed: onPressed,
                ),
              ),
            ?(recovery == null
                ? tomOfficeGradedButton(
                    texts.grade('stopped.reopenButton'),
                    notPermitted,
                    () => unawaited(_reopenDiscarding()),
                    (onPressed) => TomFilledButton(
                      key: const ValueKey('office-stopped-reopen'),
                      tomId: 'stopped.reopenButton',
                      onPressed: onPressed,
                    ),
                  )
                : tomOfficeGradedButton(
                    texts.grade('stopped.reopenWithoutButton'),
                    notPermitted,
                    () => unawaited(_reopenDiscarding()),
                    (onPressed) => TomFilledButton(
                      key: const ValueKey('office-stopped-reopen'),
                      tomId: 'stopped.reopenWithoutButton',
                      onPressed: onPressed,
                    ),
                  )),
          ],
        );
      case TomOfficeEditorState.failed:
        return TomOfficeMessageView(
          key: const ValueKey('office-failed'),
          message:
              _c.error ??
              texts.text(
                'failed.failedText.label',
                params: {'name': _c.host.name},
              ),
          actions: [
            ?tomOfficeGradedButton(
              texts.grade('failed.tryAgainButton'),
              notPermitted,
              () => unawaited(_c.reopen()),
              (onPressed) => TomFilledButton(
                key: const ValueKey('office-failed-try-again'),
                tomId: 'failed.tryAgainButton',
                onPressed: onPressed,
              ),
            ),
          ],
        );
      case TomOfficeEditorState.closed:
        return const SizedBox.shrink();
      case TomOfficeEditorState.open:
      case TomOfficeEditorState.saving:
        return _document(context);
    }
  }

  /// *Reopen* after a stop: the kept changes, when any, are discarded.
  Future<void> _reopenDiscarding() async {
    await _c.discardRecovery();
    await _c.reopen();
  }

  Widget _document(BuildContext context) {
    final conflict = _c.conflict;
    final readOnly = _c.readOnlyReason;
    final sheet = _c.docType == OfficeDocType.spreadsheet;
    final slides =
        _c.hasPartSwitcher && _c.docType != OfficeDocType.spreadsheet;
    final view = TomEditingSurface(
      kind: TomEditingSurfaceKind.richText,
      perform: (command) =>
          _viewKey.currentState?.perform(switch (command) {
            TomEditingCommand.cut => TomOfficeEditCommand.cut,
            TomEditingCommand.copy => TomOfficeEditCommand.copy,
            TomEditingCommand.paste => TomOfficeEditCommand.paste,
            TomEditingCommand.selectAll => TomOfficeEditCommand.selectAll,
          }) ??
          false,
      child: _ViewWithHeaders(
        headers: sheet ? _headers : null,
        visible: _visible,
        zoom: _c.zoom,
        child: TomOfficeDocumentView(
          key: _viewKey,
          controller: _c,
          zoom: _zoom,
          focusNode: widget.focusNode,
          onZoom: (z) => setState(() => _zoom = z),
          onVisible: _onVisible,
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: _documentColumn(
            context,
            view,
            conflict,
            readOnly,
            sheet,
            slides,
          ),
        ),
        Positioned.fill(child: TomOfficeDialogLayer(controller: _c)),
      ],
    );
  }

  Widget _documentColumn(
    BuildContext context,
    Widget view,
    TomOfficeConflict? conflict,
    TomOfficeReadOnlyReason? readOnly,
    bool sheet,
    bool slides,
  ) {
    final notPermitted = texts.text('common.notPermittedText.label');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showRibbon) TomOfficeRibbon(controller: _c, onLocal: _local),
        if (_c.untestedNotice case final notice?)
          TomOfficeBar(
            key: const ValueKey('office-untested-version'),
            message: notice,
            actions: [
              ?tomOfficeGradedButton(
                texts.grade('untested.dismissButton'),
                notPermitted,
                _c.dismissUntestedNotice,
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-untested-version-dismiss'),
                  tomId: 'untested.dismissButton',
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        if (_c.passwordSaveOffer case final place?)
          TomOfficeBar(
            key: const ValueKey('office-password-offer'),
            message: texts.text(
              'passwordOffer.saveText.label',
              params: {'name': _c.host.name, 'container': place.container},
            ),
            actions: [
              ?tomOfficeGradedButton(
                texts.grade('passwordOffer.saveButton'),
                notPermitted,
                () => unawaited(_c.savePasswords()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-password-offer-save'),
                  tomId: 'passwordOffer.saveButton',
                  onPressed: onPressed,
                ),
              ),
              ?tomOfficeGradedButton(
                texts.grade('passwordOffer.neverButton'),
                notPermitted,
                () => unawaited(_c.neverSavePasswords()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-password-offer-never'),
                  tomId: 'passwordOffer.neverButton',
                  onPressed: onPressed,
                ),
              ),
              ?tomOfficeGradedButton(
                texts.grade('passwordOffer.notNowButton'),
                notPermitted,
                _c.dismissPasswordSaveOffer,
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-password-offer-not-now'),
                  tomId: 'passwordOffer.notNowButton',
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        if (_c.recovery case final recovery?)
          TomOfficeBar(
            key: const ValueKey('office-recovery'),
            warning: true,
            message: texts.text(
              'recovery.keptText.label',
              params: {'name': _c.host.name, 'time': recovery.written},
            ),
            actions: [
              ?tomOfficeGradedButton(
                _editGrade(texts.grade('recovery.restoreButton')),
                notPermitted,
                () => unawaited(_c.restoreRecovery()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-recovery-restore'),
                  tomId: 'recovery.restoreButton',
                  onPressed: onPressed,
                ),
              ),
              ?tomOfficeGradedButton(
                _editGrade(texts.grade('recovery.discardButton')),
                notPermitted,
                () => unawaited(_c.discardRecovery()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-recovery-discard'),
                  tomId: 'recovery.discardButton',
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        if (readOnly != null)
          TomOfficeBar(
            key: const ValueKey('office-read-only'),
            message: officeReadOnlyMessage(
              readOnly,
              lockedBy: _c.lockedBy,
              texts: texts,
            ),
            actions: [
              ?tomOfficeGradedButton(
                texts.grade('common.saveAsCopyButton'),
                notPermitted,
                () => unawaited(_saveAsCopy()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-save-copy'),
                  tomId: 'common.saveAsCopyButton',
                  onPressed: onPressed,
                ),
              ),
            ],
          ),
        if (_c.findBarOpen) _FindBar(controller: _c),
        if (conflict != null)
          TomOfficeBar(
            key: const ValueKey('office-conflict'),
            warning: true,
            message: conflict.deleted
                ? texts.text('conflict.deletedText.label')
                : texts.text('conflict.changedText.label'),
            actions: [
              ?tomOfficeGradedButton(
                _editGrade(texts.grade('conflict.keepMineButton')),
                notPermitted,
                () => unawaited(_keepMine()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-keep-mine'),
                  tomId: 'conflict.keepMineButton',
                  onPressed: onPressed,
                ),
              ),
              ?tomOfficeGradedButton(
                _editGrade(texts.grade('conflict.takeTheirsButton')),
                notPermitted,
                () => unawaited(_c.takeTheirs()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-take-theirs'),
                  tomId: 'conflict.takeTheirsButton',
                  onPressed: onPressed,
                ),
              ),
              ?tomOfficeGradedButton(
                texts.grade('common.saveAsCopyButton'),
                notPermitted,
                () => unawaited(_c.saveAsCopy()),
                (onPressed) => TomTextButton(
                  key: const ValueKey('office-conflict-copy'),
                  tomId: 'common.saveAsCopyButton',
                  onPressed: onPressed,
                ),
              ),
            ],
          )
        else if (_c.fileDeleted)
          TomOfficeBar(
            key: const ValueKey('office-deleted'),
            warning: true,
            message: texts.text('conflict.fileDeletedText.label'),
          ),
        if (sheet)
          _FormulaLine(address: _c.cellAddress, formula: _c.cellFormula),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (slides) _SlideStrip(controller: _c),
              Expanded(child: view),
            ],
          ),
        ),
        if (sheet && _c.hasPartSwitcher) _SheetTabs(controller: _c),
        _StatusLine(
          controller: _c,
          zoom: _zoom,
          onZoom: (z) => setState(() => _zoom = z),
        ),
      ],
    );
  }
}

/// The editor's own find bar ([TomOfficeEditorController.findText]): finds
/// without replacing, so it works where LibreOffice's Find & Replace is
/// closed (a guarded read-only document). Enter finds the next match,
/// Shift+Enter the previous one, Escape closes it.
class _FindBar extends TomStatefulWidget {
  _FindBar({required this.controller});

  final TomOfficeEditorController controller;

  @override
  State<_FindBar> createState() => _FindBarState();
}

class _FindBarState extends TomState<_FindBar> {
  late final TomTexts texts = TomTexts(widget.constructionScope);

  final _text = TextEditingController();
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

  void _find({bool backward = false}) =>
      widget.controller.findText(_text.text, backward: backward);

  @override
  Widget buildContent(BuildContext context) {
    final c = widget.controller;
    final notPermitted = texts.text('common.notPermittedText.label');
    return Material(
      key: const ValueKey('office-find-bar'),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(
                    LogicalKeyboardKey.enter,
                    shift: true,
                  ): () =>
                      _find(backward: true),
                  const SingleActivator(LogicalKeyboardKey.escape):
                      c.closeFindBar,
                },
                child: TomTextField(
                  key: const ValueKey('office-find-field'),
                  tomId: 'find.querySearchField',
                  controller: _text,
                  focusNode: _focus,
                  decoration: const InputDecoration(isDense: true),
                  onSubmitted: (_) {
                    _find();
                    _focus.requestFocus();
                  },
                ),
              ),
            ),
            if (c.findNotFound)
              Padding(
                key: const ValueKey('office-find-not-found'),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TomText(tomId: 'find.notFoundText'),
              ),
            ?_iconButton(
              texts.grade('find.previousIconButton'),
              notPermitted,
              () => _find(backward: true),
              (tooltip, onPressed) => TomIconButton(
                key: const ValueKey('office-find-previous'),
                tomId: 'find.previousIconButton',
                tooltip: tooltip,
                visualDensity: VisualDensity.compact,
                onPressed: onPressed,
                icon: const Icon(Icons.keyboard_arrow_up, size: 20),
              ),
            ),
            ?_iconButton(
              texts.grade('find.nextIconButton'),
              notPermitted,
              _find,
              (tooltip, onPressed) => TomIconButton(
                key: const ValueKey('office-find-next'),
                tomId: 'find.nextIconButton',
                tooltip: tooltip,
                visualDensity: VisualDensity.compact,
                onPressed: onPressed,
                icon: const Icon(Icons.keyboard_arrow_down, size: 20),
              ),
            ),
            ?_iconButton(
              texts.grade('find.closeIconButton'),
              notPermitted,
              c.closeFindBar,
              (tooltip, onPressed) => TomIconButton(
                key: const ValueKey('office-find-close'),
                tomId: 'find.closeIconButton',
                tooltip: tooltip,
                visualDensity: VisualDensity.compact,
                onPressed: onPressed,
                icon: const Icon(Icons.close, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An icon button made with [action] when [grade] lets the user see it,
/// `null` when it is `none`; below `full` inactive, its tooltip
/// [notPermitted].
Widget? _iconButton(
  TomAuthState grade,
  String notPermitted,
  VoidCallback? action,
  Widget Function(String? tooltip, VoidCallback? onPressed) button,
) {
  if (!grade.isVisible) return null;
  final allowed = grade.isInteractive;
  return button(allowed ? null : notPermitted, allowed ? action : null);
}

class _Loading extends TomStatelessWidget {
  _Loading({required this.name, required this.progress});

  final String name;
  final int? progress;

  @override
  Widget buildContent(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TomText(tomId: 'loading.openingText', params: {'name': name}),
        const SizedBox(height: 12),
        SizedBox(
          width: 200,
          child: LinearProgressIndicator(
            key: const ValueKey('office-progress'),
            value: progress == null ? null : progress! / 100,
          ),
        ),
      ],
    ),
  );
}

class _FormulaLine extends StatelessWidget {
  const _FormulaLine({required this.address, required this.formula});

  final String address;
  final String formula;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              address,
              key: const ValueKey('office-cell-address'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const VerticalDivider(width: 12),
          Expanded(
            child: Text(
              formula,
              key: const ValueKey('office-cell-formula'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );
}

class _SheetTabs extends StatelessWidget {
  const _SheetTabs({required this.controller});

  final TomOfficeEditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < c.parts; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: ChoiceChip(
                key: ValueKey('office-part-$i'),
                label: Text(
                  i < c.partNames.length ? c.partNames[i] : '${i + 1}',
                ),
                selected: c.currentPart == i,
                onSelected: (_) => c.setPart(i),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}

class _SlideStrip extends StatelessWidget {
  const _SlideStrip({required this.controller});

  final TomOfficeEditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return SizedBox(
      width: 180,
      child: ValueListenableBuilder<int>(
        valueListenable: c.tileRevision,
        builder: (context, _, _) => ListView.builder(
          itemCount: c.parts,
          itemBuilder: (context, i) {
            final image = c.thumbnail(i);
            final selected = c.currentPart == i;
            return InkWell(
              key: ValueKey('office-part-$i'),
              onTap: () => c.setPart(i),
              child: Container(
                margin: const EdgeInsets.all(6),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).dividerColor,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: AspectRatio(
                  aspectRatio: c.documentSize.height <= 0
                      ? 4 / 3
                      : c.documentSize.width / c.documentSize.height,
                  child: image == null
                      ? Center(child: Text('${i + 1}'))
                      : RawImage(image: image, fit: BoxFit.contain),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StatusLine extends TomStatefulWidget {
  _StatusLine({
    required this.controller,
    required this.zoom,
    required this.onZoom,
  });

  final TomOfficeEditorController controller;
  final int? zoom;
  final ValueChanged<int?> onZoom;

  @override
  State<_StatusLine> createState() => _StatusLineState();
}

class _StatusLineState extends TomState<_StatusLine> {
  late final TomTexts texts = TomTexts(widget.constructionScope);

  @override
  Widget buildContent(BuildContext context) {
    final c = widget.controller;
    final zoom = widget.zoom;
    final progress = c.progress;
    final modeGrade = texts.grade('status.dialogModeSelect');
    final zoomGrade = texts.grade('status.zoomSelect');
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: SizedBox(
        height: 28,
        child: Row(
          children: [
            const SizedBox(width: 8),
            if (c.state == TomOfficeEditorState.saving)
              TomText(
                key: const ValueKey('office-saving'),
                tomId: 'status.savingText',
              ),
            if (progress != null)
              SizedBox(
                width: 120,
                child: LinearProgressIndicator(
                  key: const ValueKey('office-progress'),
                  value: progress / 100,
                ),
              ),
            const Spacer(),
            if (modeGrade.isVisible)
              TomPopupMenuButton<TomOfficeDialogMode>(
                key: const ValueKey('office-dialog-mode'),
                tomId: 'status.dialogModeSelect',
                enabled: modeGrade.isInteractive,
                initialValue: c.dialogMode,
                onSelected: c.setDialogMode,
                itemBuilder: (context) => [
                  CheckedPopupMenuItem(
                    key: const ValueKey('office-dialog-mode-window'),
                    value: TomOfficeDialogMode.window,
                    checked: c.dialogMode == TomOfficeDialogMode.window,
                    child: TomText(tomId: 'status.windowsOption'),
                  ),
                  CheckedPopupMenuItem(
                    key: const ValueKey('office-dialog-mode-json'),
                    value: TomOfficeDialogMode.json,
                    checked: c.dialogMode == TomOfficeDialogMode.json,
                    // LibreOffice's desktop build has no JSON dialogs: the
                    // helper refuses, and the tab stays with windows.
                    enabled: c.jsonDialogsAvailable != false,
                    child: TomText(tomId: 'status.formsOption'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: c.dialogMode == TomOfficeDialogMode.window
                      ? TomText(tomId: 'status.windowsText')
                      : TomText(tomId: 'status.formsText'),
                ),
              ),
            if (zoomGrade.isVisible)
              TomPopupMenuButton<int?>(
                key: const ValueKey('office-zoom'),
                tomId: 'status.zoomSelect',
                enabled: zoomGrade.isInteractive,
                initialValue: zoom,
                onSelected: widget.onZoom,
                itemBuilder: (context) => [
                  for (final z in kOfficeZoomSteps)
                    PopupMenuItem(
                      value: z,
                      child: TomText(
                        tomId: 'status.zoomOption',
                        params: {'zoom': z},
                      ),
                    ),
                  PopupMenuItem(
                    value: null,
                    child: TomText(tomId: 'status.fitWidthOption'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: zoom == null
                      ? TomText(
                          tomId: 'status.fitWidthText',
                          params: {'zoom': c.zoom},
                        )
                      : TomText(
                          tomId: 'status.zoomText',
                          params: {'zoom': zoom},
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The document view with a spreadsheet's row and column headers.
class _ViewWithHeaders extends StatelessWidget {
  const _ViewWithHeaders({
    required this.headers,
    required this.visible,
    required this.zoom,
    required this.child,
  });

  final TomOfficeSheetHeaders? headers;
  final OfficeTwipRect? visible;
  final int zoom;
  final Widget child;

  static const _rowWidth = 40.0;
  static const _columnHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    final h = headers;
    final v = visible;
    if (h == null || v == null) return child;
    final style = Theme.of(context).textTheme.labelSmall;
    final line = Theme.of(context).dividerColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _columnHeight,
          child: Row(
            children: [
              const SizedBox(width: _rowWidth),
              Expanded(
                child: CustomPaint(
                  painter: _HeaderPainter(
                    entries: h.columns,
                    start: h.columnStart,
                    origin: v.x.toDouble(),
                    scale: zoom / 100 / kTwipsPerPixel,
                    horizontal: true,
                    style: style,
                    line: line,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: _rowWidth,
                child: CustomPaint(
                  painter: _HeaderPainter(
                    entries: h.rows,
                    start: h.rowStart,
                    origin: v.y.toDouble(),
                    scale: zoom / 100 / kTwipsPerPixel,
                    horizontal: false,
                    style: style,
                    line: line,
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderPainter extends CustomPainter {
  _HeaderPainter({
    required this.entries,
    required this.start,
    required this.origin,
    required this.scale,
    required this.horizontal,
    required this.style,
    required this.line,
  });

  final List<TomOfficeSheetHeader> entries;
  final double start;
  final double origin;
  final double scale;
  final bool horizontal;
  final TextStyle? style;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final stroke = Paint()..color = line;
    var from = start;
    for (final e in entries) {
      final a = (from - origin) * scale;
      final b = (e.endTwips - origin) * scale;
      from = e.endTwips;
      if (b < 0) continue;
      if (a > (horizontal ? size.width : size.height)) break;
      final tp = TextPainter(
        text: TextSpan(text: e.text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      if (horizontal) {
        canvas.drawLine(Offset(b, 0), Offset(b, size.height), stroke);
        tp.paint(
          canvas,
          Offset((a + b - tp.width) / 2, (size.height - tp.height) / 2),
        );
      } else {
        canvas.drawLine(Offset(0, b), Offset(size.width, b), stroke);
        tp.paint(
          canvas,
          Offset((size.width - tp.width) / 2, (a + b - tp.height) / 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeaderPainter old) => true;
}
