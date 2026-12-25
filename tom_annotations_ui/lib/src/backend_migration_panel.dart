/// The per-folder annotations panel (D11 §5, §4.2): which backend serves the
/// folder, moving its annotations to another one and retiring the old copy,
/// the orphaned copies a finished switch left behind, and the conversion of
/// the collaboration file between its two forms.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'annotation_controller.dart';
import 'annotation_host.dart';
import 'backend_prose.dart';

/// Shows the panel for [scope] in a dialog. [heldAnchors] answers the anchors
/// the folder's open files hold — what a retirement out of GitHub Issues is
/// checked against. [keyFlow] runs a conversion into the encrypted form inside
/// the host's key prompt. Texts and grades are read under the scope this is
/// called in.
Future<void> showTomBackendMigration(
  BuildContext context,
  TomAnnotationController controller,
  TomAnnotationScope scope, {
  required Set<String> Function() heldAnchors,
  TomAnnotationKeyFlow? keyFlow,
}) {
  final textScope = TomScope.current;
  return TomDialogs.showDialog<void>(
    context: context,
    builder: (context) => textScope.runInScope(
      () => _MigrationDialog(
        controller: controller,
        scope: scope,
        heldAnchors: heldAnchors,
        keyFlow: keyFlow,
      ),
    ),
  );
}

class _MigrationDialog extends TomStatelessWidget {
  _MigrationDialog({
    required this.controller,
    required this.scope,
    required this.heldAnchors,
    required this.keyFlow,
  });

  final TomAnnotationController controller;
  final TomAnnotationScope scope;
  final Set<String> Function() heldAnchors;
  final TomAnnotationKeyFlow? keyFlow;

  @override
  Widget buildContent(BuildContext context) => TomAlertDialog(
    tomId: 'migration.migrationDialog',
    scrollable: true,
    contentPadding: EdgeInsets.zero,
    content: SizedBox(
      width: 420,
      child: TomBackendMigrationPanel(
        controller: controller,
        scope: scope,
        heldAnchors: heldAnchors,
        keyFlow: keyFlow,
      ),
    ),
    actions: [
      TomTextButton(
        key: const Key('tom-migrate-close'),
        tomId: 'migration.closeButton',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// The panel itself, for a host that places it in a page of its own.
class TomBackendMigrationPanel extends TomStatefulWidget {
  final TomAnnotationController controller;
  final TomAnnotationScope scope;

  /// The anchors the folder's open files hold.
  final Set<String> Function() heldAnchors;

  /// Runs a conversion into the encrypted form inside the host's key prompt;
  /// null runs it bare.
  final TomAnnotationKeyFlow? keyFlow;

  TomBackendMigrationPanel({
    super.key,
    required this.controller,
    required this.scope,
    required this.heldAnchors,
    this.keyFlow,
  });

  @override
  State<TomBackendMigrationPanel> createState() =>
      TomBackendMigrationPanelState();
}

class TomBackendMigrationPanelState extends TomState<TomBackendMigrationPanel> {
  late final TomTexts _texts = TomTexts(widget.constructionScope);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    // Asked once, when the panel appears: on the Issues backend it is a
    // repository walk, and an interrupted migration is rare.
    WidgetsBinding.instance.addPostFrameCallback((_) => _probe());
  }

  Future<void> _probe() async {
    final controller = widget.controller;
    if (controller.backendOf(widget.scope) == null) return;
    if (controller.sourceProbe(widget.scope) != null) return;
    try {
      await controller.probeSources(widget.scope);
    } on StateError {
      // The folder closed between the frame and the probe: nothing to show.
    }
  }

  TomAnnotationBackend? _target;
  bool _running = false;

  /// What the last act met, as a sentence.
  String? _failure;

  TomCollaborationFormChange? _converted;

  String _label(TomAnnotationBackend backend) =>
      tomBackendLabel(_texts, backend);

  String _form(TomCollaborationForm form) =>
      tomCollaborationFormLabel(_texts, form, widget.scope.names);

  // The controller is listened to here rather than through a builder: a
  // builder runs outside the scope this panel was constructed in, and the
  // components it would build read their texts and grades from that scope.
  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(TomBackendMigrationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) => _build(context);

  Widget _build(BuildContext context) {
    final controller = widget.controller;
    final scope = widget.scope;
    final active = controller.backendOf(scope);
    final text = Theme.of(context).textTheme;

    if (active == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: TomText(
          tomId: 'migration.noneOpenText',
          params: {'folder': scope.folder},
        ),
      );
    }

    final destinations = controller
        .backendsAvailableTo(scope)
        .where((backend) => backend != active)
        .toList();
    final pending = controller.pendingMigration(scope);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TomText(tomId: 'migration.titleText', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(scope.folder, style: text.bodySmall),
          const SizedBox(height: 12),
          TomText(
            tomId: 'migration.storedInText',
            params: {'backend': _label(active)},
          ),
          const SizedBox(height: 12),
          if (destinations.isEmpty)
            TomText(
              tomId: 'migration.onlyBackendText',
              params: {'backend': _label(active)},
              style: text.bodySmall,
            )
          else if (pending == null)
            ..._switchControls(destinations)
          else
            ..._reportControls(pending, text),
          ..._orphanControls(controller, scope, text),
          ..._formControls(controller, scope, text),
          if (_failure != null) ...[
            const SizedBox(height: 12),
            Text(
              _failure!,
              key: const Key('tom-migrate-failure'),
              style: TextStyle(color: _errorColor(context)),
            ),
          ],
        ],
      ),
    );
  }

  /// D11 §4.2: the folder's collaboration file in its other form.
  List<Widget> _formControls(
    TomAnnotationController controller,
    TomAnnotationScope scope,
    TextTheme text,
  ) {
    final current = controller.collaborationFormOf(scope);
    if (current == null || !controller.canConvertCollaborationForm) {
      return const [];
    }
    final target = TomCollaborationForm.values.firstWhere(
      (form) => form != current,
    );
    final bothPresent = controller.collaborationBothPresent(scope);
    final converted = _converted;

    return [
      const SizedBox(height: 20),
      const Divider(height: 1),
      const SizedBox(height: 12),
      TomText(tomId: 'migration.formTitleText', style: text.titleSmall),
      const SizedBox(height: 8),
      TomText(
        tomId: 'migration.currentFormText',
        params: {'form': _form(current)},
      ),
      const SizedBox(height: 8),
      if (bothPresent)
        TomText(
          key: const Key('tom-convert-blocked'),
          tomId: 'migration.bothPresentText',
          params: {'file': scope.names.yaml},
          style: text.bodySmall?.copyWith(color: _errorColor(context)),
        )
      else ...[
        TomText(
          tomId: 'migration.convertExplanationText',
          params: {
            'form': _form(target),
            'file': current.fileNameIn(scope.names),
          },
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
        target.isEncrypted
            ? TomFilledButton(
                key: const Key('tom-convert-run'),
                tomId: 'migration.convertToEncryptedButton',
                onPressed: _running
                    ? null
                    : () => _convert(scope, current, target),
              )
            : TomFilledButton(
                key: const Key('tom-convert-run'),
                tomId: 'migration.convertToPlainButton',
                onPressed: _running
                    ? null
                    : () => _convert(scope, current, target),
              ),
      ],
      if (converted != null && converted.scope == scope) ...[
        const SizedBox(height: 8),
        TomText(
          key: const Key('tom-convert-done'),
          tomId: 'migration.convertedText',
          params: {
            'from': converted.from.fileNameIn(scope.names),
            'to': converted.to.fileNameIn(scope.names),
          },
          style: text.bodySmall,
        ),
      ],
    ];
  }

  Future<void> _convert(
    TomAnnotationScope scope,
    TomCollaborationForm from,
    TomCollaborationForm target,
  ) async {
    final confirmed = await _confirm(
      kind: _ConfirmKind.convert,
      params: {'form': _form(target)},
      text: _texts.text(
        'migration.convertConfirmText.label',
        params: {
          'folder': scope.folder,
          'to': target.fileNameIn(scope.names),
          'from': from.fileNameIn(scope.names),
        },
      ),
      cancelKey: const Key('tom-convert-cancel'),
      confirmKey: const Key('tom-convert-confirm'),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _running = true;
      _failure = null;
      _converted = null;
    });
    try {
      Future<TomCollaborationFormChange> run() => widget.controller
          .convertCollaborationForm(scope: scope, target: target);
      final flow = widget.keyFlow;
      final change = flow == null
          ? await run()
          : await flow<TomCollaborationFormChange>(
              context,
              target.locatorIn(scope),
              run,
            );
      if (change != null) _converted = change;
    } catch (error) {
      _failure = _say(error, TomMigrationStep.convert);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  List<Widget> _switchControls(List<TomAnnotationBackend> destinations) {
    final target = _target ?? destinations.first;
    return [
      Row(
        children: [
          TomText(tomId: 'migration.moveToText'),
          const SizedBox(width: 4),
          Expanded(
            child: TomDropdownButton<TomAnnotationBackend>(
              key: const Key('tom-migrate-target'),
              tomId: 'migration.targetSelect',
              value: target,
              isExpanded: true,
              onChanged: _running
                  ? null
                  : (value) => setState(() => _target = value),
              items: [
                for (final backend in destinations)
                  DropdownMenuItem(
                    value: backend,
                    child: Text(
                      _label(backend),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      TomFilledButton(
        key: const Key('tom-migrate-run'),
        tomId: 'migration.moveButton',
        onPressed: _running ? null : () => _run(target),
      ),
    ];
  }

  /// D11 §5's report: what the copy carried, before the operator decides.
  List<Widget> _reportControls(TomBackendMigration pending, TextTheme text) {
    final report = pending.report;
    final fromIssues = pending.from == TomAnnotationBackend.githubIssues;
    final held = widget.heldAnchors();
    final unheld = tomUnheldMigratedAnchors(report, held);
    return [
      TomText(
        tomId: 'migration.copiedText',
        params: {
          'backend': _label(pending.to),
          'comments': report.comments,
          'todos': report.todos,
          'appointments': report.appointments,
          'places': report.anchorCount,
        },
      ),
      if (report.byAnchor.isNotEmpty)
        ExpansionTile(
          key: const Key('tom-migrate-by-place'),
          tilePadding: EdgeInsets.zero,
          title: TomText(
            tomId: 'migration.byPlaceText',
            params: {'count': report.anchorCount},
            style: text.bodySmall,
          ),
          children: [
            for (final place in report.byAnchor)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _placeLine(
                    place,
                    notOpen: fromIssues && !held.contains(place.anchor),
                  ),
                  key: Key('tom-migrate-place-${place.anchor}'),
                  style: text.bodySmall,
                ),
              ),
          ],
        ),
      if (report.skipped.isNotEmpty) ...[
        const SizedBox(height: 4),
        TomText(
          tomId: 'migration.skippedText',
          params: {'count': report.skipped.length},
          style: text.bodySmall,
        ),
      ],
      if (!pending.pinPersisted) ...[
        const SizedBox(height: 8),
        TomText(
          tomId: 'migration.notSavedText',
          params: {'backend': _label(pending.from)},
          style: text.bodySmall?.copyWith(color: _errorColor(context)),
        ),
      ],
      const SizedBox(height: 12),
      if (fromIssues) ...[
        Text(
          tomIssuesExtentMessage(
            _texts,
            repository: tomRepositoryLabel(widget.scope),
            anchors: report.anchorCount,
          ),
          key: const Key('tom-migrate-extent'),
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
      ],
      if (unheld.isNotEmpty)
        Text(
          tomExtentRefusedMessage(
            _texts,
            repository: tomRepositoryLabel(widget.scope),
            unheld: unheld.length,
          ),
          key: const Key('tom-migrate-extent-refused'),
          style: text.bodySmall?.copyWith(color: _errorColor(context)),
        )
      else
        TomText(
          tomId: 'migration.stillThereText',
          params: {'backend': _label(pending.from)},
          style: text.bodySmall,
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          TomFilledButton(
            key: const Key('tom-migrate-retire'),
            tomId: 'migration.retireButton',
            params: {'backend': _label(pending.from)},
            onPressed: _running || unheld.isNotEmpty
                ? null
                : () => _retire(pending),
          ),
          TomTextButton(
            key: const Key('tom-migrate-keep'),
            tomId: 'migration.keepButton',
            onPressed: _running ? null : () => _abandon(pending),
          ),
        ],
      ),
    ];
  }

  String _placeLine(
    TomAnnotationMigrationAnchor place, {
    required bool notOpen,
  }) {
    final id = place.anchor;
    return _texts.text(
      'migration.placeLineText.label',
      params: {
        'place': id.length > 8 ? id.substring(0, 8) : id,
        'comments': place.comments,
        'todos': place.todos,
        'appointments': place.appointments,
        'skipped': place.skipped.length,
        'notOpen': notOpen,
      },
    );
  }

  /// The copies a finished switch left behind, with a retirement each.
  List<Widget> _orphanControls(
    TomAnnotationController controller,
    TomAnnotationScope scope,
    TextTheme text,
  ) {
    final probe = controller.sourceProbe(scope);
    if (probe == null) return const [];
    if (probe.orphans.isEmpty && probe.isConclusive) return const [];
    final held = widget.heldAnchors();
    return [
      const SizedBox(key: Key('tom-orphan-section'), height: 16),
      const Divider(height: 1),
      const SizedBox(height: 12),
      for (final entry in probe.unreachable.entries) ...[
        Text(
          tomSourceProbeFailureMessage(_texts, entry.key),
          key: Key('tom-orphan-unreachable-${entry.key.wire}'),
          style: text.bodySmall?.copyWith(color: _errorColor(context)),
        ),
        const SizedBox(height: 12),
      ],
      for (final orphan in probe.orphans) ...[
        Text(
          tomOrphanedSourceMessage(
            _texts,
            backend: orphan.backend,
            anchors: orphan.sections,
          ),
          key: Key('tom-orphan-${orphan.backend.wire}'),
          style: text.bodySmall,
        ),
        ..._orphanExtent(orphan, held, text),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TomFilledButton(
            key: Key('tom-orphan-retire-${orphan.backend.wire}'),
            tomId: 'migration.retireButton',
            params: {'backend': _label(orphan.backend)},
            onPressed: _running || orphan.unheldBy(held).isNotEmpty
                ? null
                : () => _retireOrphan(orphan),
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _orphanExtent(
    TomOrphanedSource orphan,
    Set<String> held,
    TextTheme text,
  ) {
    if (orphan.backend != TomAnnotationBackend.githubIssues) {
      return const [];
    }
    final repository = tomRepositoryLabel(widget.scope);
    final unheld = orphan.unheldBy(held);
    return [
      const SizedBox(height: 8),
      Text(
        tomIssuesExtentMessage(
          _texts,
          repository: repository,
          anchors: orphan.sections,
          copied: false,
        ),
        key: const Key('tom-orphan-extent'),
        style: text.bodySmall,
      ),
      if (unheld.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          tomExtentRefusedMessage(
            _texts,
            repository: repository,
            unheld: unheld.length,
          ),
          key: const Key('tom-orphan-extent-refused'),
          style: text.bodySmall?.copyWith(color: _errorColor(context)),
        ),
      ],
    ];
  }

  Future<void> _retireOrphan(TomOrphanedSource orphan) async {
    final confirmed = await _confirm(
      kind: _ConfirmKind.retire,
      params: {'backend': _label(orphan.backend)},
      text: _texts.text(
        'migration.retireOrphanConfirmText.label',
        params: {
          'active': _label(
            widget.controller.backendOf(widget.scope) ?? orphan.backend,
          ),
        },
      ),
      cancelKey: const Key('tom-orphan-cancel'),
      confirmKey: const Key('tom-orphan-confirm'),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _running = true;
      _failure = null;
    });
    try {
      await orphan.retireSource(heldSections: widget.heldAnchors());
    } catch (error) {
      _failure = _say(error, TomMigrationStep.retireOrphan);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  /// The sentence for a failed [step], and the log entry for it. A
  /// conversion logs its own failure in the controller.
  String _say(Object error, TomMigrationStep step) {
    if (step != TomMigrationStep.convert) {
      widget.controller.diagnostics.log(
        TomDiagnosticEvent(
          operation: 'collaboration.migrate.failed',
          level: TomDiagnosticLevel.error,
          fields: {
            'folder': widget.scope.folder,
            'step': step.name,
            ...tomFailureFields(error),
          },
        ),
      );
    }
    return tomMigrationFailureMessage(
      _texts,
      error,
      step: step,
      active:
          widget.controller.backendOf(widget.scope) ??
          TomAnnotationBackend.sidecar,
    );
  }

  Future<void> _run(TomAnnotationBackend target) async {
    setState(() {
      _running = true;
      _failure = null;
    });
    try {
      await widget.controller.beginMigration(scope: widget.scope, to: target);
    } catch (error) {
      _failure = _say(error, TomMigrationStep.copy);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _retire(TomBackendMigration pending) async {
    final confirmed = await _confirm(
      kind: _ConfirmKind.retire,
      params: {'backend': _label(pending.from)},
      text: _texts.text(
        'migration.retireConfirmText.label',
        params: {'to': _label(pending.to), 'from': _label(pending.from)},
      ),
      extra: pending.from == TomAnnotationBackend.githubIssues
          ? Text(
              tomIssuesExtentMessage(
                _texts,
                repository: tomRepositoryLabel(widget.scope),
                anchors: pending.report.anchorCount,
              ),
              key: const Key('tom-migrate-confirm-extent'),
            )
          : null,
      cancelKey: const Key('tom-migrate-cancel'),
      confirmKey: const Key('tom-migrate-confirm'),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _running = true;
      _failure = null;
    });
    try {
      await pending.retireSource(heldSections: widget.heldAnchors());
    } catch (error) {
      _failure = _say(error, TomMigrationStep.retire);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _abandon(TomBackendMigration pending) async {
    setState(() {
      _running = true;
      _failure = null;
    });
    try {
      await pending.abandon();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<bool?> _confirm({
    required _ConfirmKind kind,
    required Map<String, Object?> params,
    required String text,
    Widget? extra,
    required Key cancelKey,
    required Key confirmKey,
  }) {
    final scope = widget.constructionScope;
    return TomDialogs.showDialog<bool>(
      context: context,
      builder: (context) => scope.runInScope(
        () => _ConfirmDialog(
          kind: kind,
          params: params,
          text: text,
          extra: extra,
          cancelKey: cancelKey,
          confirmKey: confirmKey,
        ),
      ),
    );
  }

  static Color _errorColor(BuildContext context) =>
      Theme.of(context).colorScheme.error;
}

enum _ConfirmKind { convert, retire }

class _ConfirmDialog extends TomStatelessWidget {
  _ConfirmDialog({
    required this.kind,
    required this.params,
    required this.text,
    required this.extra,
    required this.cancelKey,
    required this.confirmKey,
  });

  final _ConfirmKind kind;
  final Map<String, Object?> params;
  final String text;
  final Widget? extra;
  final Key cancelKey;
  final Key confirmKey;

  @override
  Widget buildContent(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        if (extra != null) ...[const SizedBox(height: 8), extra!],
      ],
    );
    final cancel = TomTextButton(
      key: cancelKey,
      tomId: 'migration.cancelButton',
      onPressed: () => Navigator.of(context).pop(false),
    );
    void confirm() => Navigator.of(context).pop(true);
    return switch (kind) {
      _ConfirmKind.convert => TomAlertDialog(
        tomId: 'migration.convertDialog',
        params: params,
        scrollable: true,
        content: content,
        actions: [
          cancel,
          TomFilledButton(
            key: confirmKey,
            tomId: 'migration.convertButton',
            onPressed: confirm,
          ),
        ],
      ),
      _ConfirmKind.retire => TomAlertDialog(
        tomId: 'migration.retireDialog',
        params: params,
        scrollable: true,
        content: content,
        actions: [
          cancel,
          TomFilledButton(
            key: confirmKey,
            tomId: 'migration.retireConfirmButton',
            onPressed: confirm,
          ),
        ],
      ),
    };
  }
}
