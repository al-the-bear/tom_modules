/// The open, save and save-as flows over any storage tier.
///
/// A flow knows no format: an application gives the kinds of file it offers
/// and the callbacks that read and write one — its codec — and the flow does
/// the rest: where the file is, the access-token step, the report of a
/// refusal with "Try again" where trying again can help.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'file_kind.dart';
import 'storage_step.dart';

/// A host's own prompts around a storage step, outside the access-token
/// step — a key for an encrypted file, which a remote file must be fetched
/// to be found to need.
abstract interface class TomStoragePrompts {
  /// Runs [step], asking what the host asks while it needs to; null when the
  /// user declined.
  Future<T?> around<T>(
    BuildContext context,
    String locator,
    Future<T?> Function() step,
  );
}

/// What the save-as dialog collected.
class TomSaveAsRequest {
  const TomSaveAsRequest({required this.name, required this.kind});

  /// The copy's name; its file name is derived from it.
  final String name;

  /// The kind the copy is written in.
  final TomStorageFileKind kind;
}

/// Where a save as went: what was asked, where, and what the write answered
/// — null when it was declined or refused there.
class TomSaveAsOutcome<T> {
  const TomSaveAsOutcome({
    required this.request,
    required this.target,
    required this.result,
  });

  final TomSaveAsRequest request;
  final String target;
  final T? result;
}

/// The open, save and save-as flows of one host, over the kinds of file it
/// offers.
///
/// [tokens] is the host's token keeper; [failure] turns what a step met into
/// its report and [log] records it; [prompts] are the host's own prompts
/// around a step. Texts and grades are read under [scope] — by default the
/// module's name under the scope this is constructed in, where an
/// application mounts it.
class TomStorageFlows {
  TomStorageFlows({
    required this.kinds,
    required this.failure,
    this.tokens,
    this.prompts,
    this.log,
    TomScope? scope,
  }) : scope =
           scope ??
           TomScope.withScope('tom_storage_ui', () => TomScope.current);

  /// The kinds of file offered.
  final List<TomStorageFileKind> kinds;

  final TomStorageFailureReport failure;
  final TomTokenKeeper? tokens;
  final TomStoragePrompts? prompts;
  final void Function(TomDiagnosticNotice notice)? log;

  /// The scope the dialogs read their texts and grades under.
  final TomScope scope;

  /// Runs [action] as [step] on [locator] ([runTomStorageStep]).
  Future<T?> run<T>(
    BuildContext context, {
    required TomStorageStep step,
    required String locator,
    required Future<T> Function() action,
  }) {
    final prompts = this.prompts;
    return scope.runInScope(
      () => runTomStorageStep<T>(
        context,
        step: step,
        locator: locator,
        action: action,
        tokens: tokens,
        failure: failure,
        log: log,
        around: prompts == null
            ? null
            : (step) => prompts.around<T>(context, locator, step),
      ),
    );
  }

  /// Opens a file: [pickLocator] says where it is, [read] reads it — the
  /// application's codec — and [onOpened] runs once it has been read.
  /// Returns what [read] answered, or null when nothing was opened.
  Future<T?> open<T>(
    BuildContext context, {
    required Future<String?> Function(BuildContext context) pickLocator,
    required Future<T> Function(String locator) read,
    Future<void> Function(String locator, T value)? onOpened,
  }) async {
    final locator = await pickLocator(context);
    if (locator == null || !context.mounted) return null;
    final value = await run<T>(
      context,
      step: TomStorageStep.open,
      locator: locator,
      action: () => read(locator),
    );
    if (value == null) return null;
    await onOpened?.call(locator, value);
    return value;
  }

  /// Saves to the place a file already has: [write] writes it — the
  /// application's codec. Returns what [write] answered, or null when the
  /// write was declined or refused (and reported).
  Future<T?> save<T>(
    BuildContext context, {
    required String locator,
    required Future<T> Function() write,
  }) => run<T>(
    context,
    step: TomStorageStep.save,
    locator: locator,
    action: write,
  );

  /// Save as: the dialog (name and kind, with the host's [details] for the
  /// chosen kind), the place ([pickLocator]), the refusals ([isOpen]: a file
  /// already open there), the host's [prepare] — a warning, a key — and the
  /// [write], which runs its own storage step ([run] with
  /// [TomStorageStep.convert]) where the host needs to wrap it.
  ///
  /// [source] is the file saved from, [offered] the kinds the copy may be
  /// written in (default every kind), [initialKind] the one chosen first
  /// (default the first that is not the source's: changing the kind is what
  /// the command is mostly for). [ready] says whether the dialog may be
  /// confirmed for a kind; [refresh] rebuilds it when the host's details
  /// change; [onDialogDisposed] runs once the dialog is gone — after its
  /// closing animation, when a controller its details use may be disposed.
  ///
  /// Null when the user stopped before the write or the target was refused;
  /// otherwise the outcome, whose `result` is null when the write was
  /// declined or refused.
  Future<TomSaveAsOutcome<T>?> saveAs<T>(
    BuildContext context, {
    required String source,
    List<TomStorageFileKind>? offered,
    TomStorageFileKind? initialKind,
    List<Widget> Function(BuildContext context, TomStorageFileKind kind)?
    details,
    bool Function(TomStorageFileKind kind)? ready,
    Listenable? refresh,
    VoidCallback? onDialogDisposed,
    required Future<String?> Function(
      BuildContext context,
      TomSaveAsRequest request,
    )
    pickLocator,
    bool Function(String locator)? isOpen,
    Future<bool> Function(TomSaveAsRequest request, String target)? prepare,
    required Future<T?> Function(TomSaveAsRequest request, String target) write,
  }) async {
    final request = await scope.runInScope(
      () => showTomSaveAsDialog(
        context,
        source: source,
        kinds: offered ?? kinds,
        initialKind: initialKind,
        details: details,
        ready: ready,
        refresh: refresh,
        onDisposed: onDialogDisposed,
      ),
    );
    if (request == null || !context.mounted) return null;
    final target = await pickLocator(context, request);
    if (target == null || !context.mounted) return null;
    final refusal = scope.runInScope(
      () => tomSaveAsRefusal(
        from: source,
        target: target,
        kinds: offered ?? kinds,
        isOpen: isOpen ?? (_) => false,
      ),
    );
    if (refusal != null) {
      await scope.runInScope(() => showTomSaveAsRefused(context, refusal));
      return null;
    }
    if (prepare != null && !await prepare(request, target)) return null;
    if (!context.mounted) return null;
    final result = await write(request, target);
    return TomSaveAsOutcome(request: request, target: target, result: result);
  }
}

/// Why [target] cannot take a save as of the file at [from], or null when it
/// can: it is where the file already is, it names none of [kinds], or a file
/// is already open there. Checked before anything is asked or written. Texts
/// are read under the scope this is called in.
String? tomSaveAsRefusal({
  required String from,
  required String target,
  required List<TomStorageFileKind> kinds,
  required bool Function(String locator) isOpen,
}) {
  final texts = TomTexts(TomScope.current);
  if (target == from) return texts.text('saveAs.sameFileText.label');
  if (TomStorageFileKind.of(kinds, target) == null) {
    return texts.text(
      'saveAs.unknownKindText.label',
      params: {
        'target': target,
        'extensions': [for (final k in kinds) k.extension].join(', '),
      },
    );
  }
  if (isOpen(target)) {
    return texts.text('saveAs.openText.label', params: {'target': target});
  }
  return null;
}

/// Says why a save-as target was refused. Texts are read under the scope this
/// is called in.
Future<void> showTomSaveAsRefused(BuildContext context, String reason) {
  final scope = TomScope.current;
  return TomDialogs.showDialog<void>(
    context: context,
    builder: (context) => scope.runInScope(
      () => TomAlertDialog(
        key: const Key('tom-storage-save-as-refused'),
        tomId: 'saveAs.refusedDialog',
        scrollable: true,
        content: Text(reason),
        actions: [
          TomFilledButton(
            tomId: 'common.okButton',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );
}

/// The save-as dialog: the copy's name and kind, and the host's [details]
/// for the chosen kind; see [TomStorageFlows.saveAs]. Null when cancelled.
/// [onDisposed] runs once the dialog is gone, its closing animation over.
/// Texts are read under the scope this is called in.
Future<TomSaveAsRequest?> showTomSaveAsDialog(
  BuildContext context, {
  required String source,
  required List<TomStorageFileKind> kinds,
  TomStorageFileKind? initialKind,
  List<Widget> Function(BuildContext context, TomStorageFileKind kind)? details,
  bool Function(TomStorageFileKind kind)? ready,
  Listenable? refresh,
  VoidCallback? onDisposed,
}) {
  final scope = TomScope.current;
  return TomDialogs.showDialog<TomSaveAsRequest>(
    context: context,
    builder: (_) => scope.runInScope(
      () => TomSaveAsDialog(
        source: source,
        kinds: kinds,
        initialKind: initialKind,
        details: details,
        ready: ready,
        refresh: refresh,
        onDisposed: onDisposed,
      ),
    ),
  );
}

/// The dialog of [showTomSaveAsDialog].
class TomSaveAsDialog extends TomStatefulWidget {
  TomSaveAsDialog({
    super.key,
    required this.source,
    required this.kinds,
    this.initialKind,
    this.details,
    this.ready,
    this.refresh,
    this.onDisposed,
  }) : assert(kinds.isNotEmpty, 'a save as offers at least one kind');

  final String source;
  final List<TomStorageFileKind> kinds;
  final TomStorageFileKind? initialKind;
  final List<Widget> Function(BuildContext context, TomStorageFileKind kind)?
  details;
  final bool Function(TomStorageFileKind kind)? ready;
  final Listenable? refresh;

  /// Runs when the dialog's state is disposed, its closing animation over.
  final VoidCallback? onDisposed;

  @override
  State<TomSaveAsDialog> createState() => _TomSaveAsDialogState();
}

class _TomSaveAsDialogState extends TomState<TomSaveAsDialog> {
  late final _name = TextEditingController(
    text: tomStorageNameOf(widget.source, widget.kinds),
  );
  late TomStorageFileKind _kind =
      widget.initialKind ??
      widget.kinds.firstWhere(
        (kind) => kind != TomStorageFileKind.of(widget.kinds, widget.source),
        orElse: () => widget.kinds.first,
      );

  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_changed);
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_changed);
    _name.dispose();
    super.dispose();
    widget.onDisposed?.call();
  }

  bool get _ready =>
      _name.text.trim().isNotEmpty && (widget.ready?.call(_kind) ?? true);

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    return TomAlertDialog(
      key: const Key('tom-storage-save-as-dialog'),
      tomId: 'saveAs.saveAsDialog',
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TomText(
              key: const Key('tom-storage-save-as-source'),
              tomId: 'saveAs.sourceText',
              params: {'source': widget.source},
              style: small,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            TomTextField(
              key: const Key('tom-storage-save-as-name'),
              tomId: 'saveAs.nameField',
              controller: _name,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TomText(
              tomId: 'saveAs.kindText',
              style: theme.textTheme.labelMedium,
            ),
            RadioGroup<TomStorageFileKind>(
              groupValue: _kind,
              onChanged: (kind) => setState(() => _kind = kind!),
              child: Column(
                children: [
                  for (final kind in widget.kinds)
                    RadioListTile<TomStorageFileKind>(
                      key: Key('tom-storage-save-as-kind-${kind.id}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: kind,
                      title: Text(kind.label),
                      subtitle: kind.description == null
                          ? null
                          : Text(kind.description!),
                    ),
                ],
              ),
            ),
            ...?widget.details?.call(context, _kind),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          key: const Key('tom-storage-save-as-cancel'),
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
        TomFilledButton(
          key: const Key('tom-storage-save-as-confirm'),
          tomId: 'saveAs.saveButton',
          onPressed: _ready
              ? () => Navigator.pop(
                  context,
                  TomSaveAsRequest(name: _name.text.trim(), kind: _kind),
                )
              : null,
        ),
      ],
    );
  }
}
