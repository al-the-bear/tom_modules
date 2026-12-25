/// A `.env` file as a table of its entries, values hidden behind
/// one switch.
///
/// **Show values** is off whenever the file is opened. While it is off a
/// value is a three-dot link — *Copy* through the protected clipboard, *Show*
/// for that one value, *Edit…* in a masked field — and the raw view is masked
/// and read-only, so there is no route to a value in clear that does not pass
/// the switch or a deliberate *Show*. No value reaches a label, a history
/// entry, a notice or an error.
///
/// A host that lets the user only read the file passes
/// [TomEnvFileEditor.readOnly]: the keys and values take no input, nothing
/// is added, deleted, commented out or activated, and with a
/// [TomEnvFileEditor.readOnlyTooltip] those controls stay greyed out under
/// it. Selecting, copying, showing values and scrolling keep working.
///
/// Its words are `tom_file_editors`' texts (`lib/resources/`), read under the
/// scope the editor is constructed in, and its elements are graded there:
/// `editor.envFileEditor` below `full` makes the file read-only (the changing
/// controls greyed out under the not-permitted text), `none` draws nothing;
/// each control graded `none` is left out, below `full` disabled under the
/// not-permitted text. The values switch (`env.showValuesSwitch`), *Show*
/// and *Copy* reveal secrets and are graded on their own.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../file_editor/editor_grades.dart';
import '../file_editor/file_editor_host.dart';
import '../file_editor/session_listenable.dart';
import '../file_editor/text_source.dart';

/// The mask a hidden value is shown as.
const String tomEnvMask = '•••';

/// A `.env` file's editor, inside its file tab.
class TomEnvFileEditor extends TomStatefulWidget {
  TomEnvFileEditor({
    super.key,
    required this.host,
    this.readOnly = false,
    this.readOnlyTooltip,
  });

  final TomFileEditorHost host;

  /// Whether the host lets the user only read the file (his authorization,
  /// say), whatever the session allows: no key, value or entry changes while
  /// it is true, and the undo and redo keys do not reach the host. False
  /// (the default): the session decides ([ForgeFileSession.readOnlyReason]).
  /// A grade below `full` of `editor.envFileEditor` makes the file read-only
  /// too.
  final bool readOnly;

  /// While the file is read-only, the tooltip of the controls that would
  /// change it (add, delete, comment out, edit a value): they are shown
  /// greyed out under it instead of with their own tooltip, or left out
  /// where a menu would offer them. Null (the default): they are disabled
  /// with their own tooltip, and a menu leaves them out — unless the file is
  /// read-only by its grade, which greys them out under the not-permitted
  /// text.
  final String? readOnlyTooltip;

  @override
  State<TomEnvFileEditor> createState() => _EnvEditorState();
}

class _EnvEditorState extends TomState<TomEnvFileEditor> {
  /// The texts outside widgets (history labels, notices, tooltips), read
  /// under the scope the editor was constructed in.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// off on every open — this state is new per opened tab.
  bool _showValues = false;
  bool _raw = false;

  /// Values shown one at a time, by key, until the switch changes.
  final Set<String> _shown = {};

  String? _parsedText;
  ForgeEnvFile? _env;

  ForgeFileSession get _session => widget.host.session;

  /// Whether the user may change the file: the host's flag and the editor's
  /// grade.
  bool get _mayEdit =>
      !widget.readOnly && texts.grade('editor.envFileEditor').isInteractive;

  ForgeEnvFile _parse(String text) {
    if (_parsedText != text) {
      _parsedText = text;
      _env = ForgeEnvFile.parse(text);
    }
    return _env!;
  }

  void _setShowValues(bool on) => setState(() {
    _showValues = on;
    _shown.clear();
  });

  void _edit(String text, String label) {
    // A dialog opened before the file became read-only changes nothing.
    if (!_mayEdit) return;
    try {
      _session.edit(text, label);
    } on StateError catch (e) {
      _say(e.message);
    }
  }

  void _say(String text) => widget.host.notice(context, text, kind: 'env-file');

  Future<void> _copy(ForgeEnvLine line) async {
    await widget.host.copyProtected(line.value);
    if (mounted) {
      _say(texts.text('env.copiedMessage.text', params: {'key': line.key}));
    }
  }

  @override
  Widget buildContent(BuildContext context) => ListenableBuilder(
    listenable: TomFileSessionListenable(_session),
    builder: (context, _) =>
        widget.constructionScope.runInScope(() => _build(context)),
  );

  Widget _build(BuildContext context) {
    final grade = texts.grade('editor.envFileEditor');
    if (!grade.isVisible) return const SizedBox.shrink();
    final session = _session;
    final env = _parse(session.text);
    final readOnly =
        session.readOnlyReason != null ||
        widget.readOnly ||
        !grade.isInteractive;
    final notPermitted = texts.text('common.notPermittedText.label');
    final locks = _Locks(
      texts: texts,
      readOnly: readOnly,
      lockedTip: readOnly
          ? widget.readOnlyTooltip ??
                (grade.isInteractive ? null : notPermitted)
          : null,
      notPermitted: notPermitted,
    );
    return Column(
      key: const Key('tom-env-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, locks),
        if (env.unreadableLines.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: TomText(
              key: const Key('tom-env-unreadable'),
              tomId: 'env.unreadableText',
              // Line numbers only: a line's text may be a value.
              params: {'lines': env.unreadableLines.join(', ')},
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: _raw ? _rawView(env, readOnly) : _table(context, env, locks),
        ),
      ],
    );
  }

  // A Wrap, not a Row: in a narrow pane the switch and the button go to the
  // next line instead of off the edge.
  Widget _header(BuildContext context, _Locks locks) {
    final view = texts.grade('env.viewSelect');
    final showValues = texts.grade('env.showValuesSwitch');
    final add = texts.grade('env.addEntryButton');
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          if (view.isVisible)
            tomLockedTip(
              view.isInteractive ? null : locks.notPermitted,
              TomSegmentedButton<bool>(
                key: const Key('tom-env-view'),
                tomId: 'env.viewSelect',
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    label: TomText(tomId: 'env.tableOption'),
                  ),
                  ButtonSegment(
                    value: true,
                    label: TomText(tomId: 'env.rawOption'),
                  ),
                ],
                selected: {_raw},
                onSelectionChanged: view.isInteractive
                    ? (v) => setState(() => _raw = v.first)
                    : null,
              ),
            ),
          if (showValues.isVisible)
            tomLockedTip(
              showValues.isInteractive ? null : locks.notPermitted,
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TomText(tomId: 'env.showValuesText'),
                  TomSwitch(
                    key: const Key('tom-env-show-values'),
                    tomId: 'env.showValuesSwitch',
                    value: _showValues,
                    onChanged: showValues.isInteractive ? _setShowValues : null,
                  ),
                ],
              ),
            ),
          if (!_raw && add.isVisible)
            tomLockedTip(
              locks.tipFor(add, edits: true),
              TomFilledButton(
                key: const Key('tom-env-add'),
                tomId: 'env.addEntryButton',
                tonal: true,
                onPressed: locks.allows(add, edits: true)
                    ? () => unawaited(_add(context))
                    : null,
                icon: const Icon(Icons.add, size: 16),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rawView(ForgeEnvFile env, bool readOnly) {
    if (!_showValues) {
      return TomTextSource(
        key: const ValueKey('masked'),
        text: env.masked(),
        readOnly: true,
        onChanged: (_) {},
      );
    }
    return TomTextSource(
      key: const ValueKey('raw'),
      text: env.text,
      readOnly: readOnly,
      onChanged: (text) {
        if (!_mayEdit) return;
        _session.edit(
          text,
          texts.text(
            'history.editFileMessage.text',
            params: {'name': widget.host.name},
          ),
          group: 'typing',
        );
      },
      onUndo: _mayEdit ? () => unawaited(widget.host.undo(context)) : null,
      onRedo: _mayEdit ? () => unawaited(widget.host.redo(context)) : null,
      onSelectionMoved: _session.endGesture,
    );
  }

  Widget _table(BuildContext context, ForgeEnvFile env, _Locks locks) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    for (final line in env.lines) {
      switch (line.kind) {
        case ForgeEnvLineKind.blank:
          rows.add(const SizedBox(height: 12));
        case ForgeEnvLineKind.section:
          rows.add(
            Padding(
              key: Key('tom-env-section-${line.index}'),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(
                line.comment,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          );
        case ForgeEnvLineKind.unreadable:
          rows.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: TomText(
                tomId: 'env.notEntryText',
                params: {'line': line.index + 1},
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          );
        case ForgeEnvLineKind.entry || ForgeEnvLineKind.commented:
          rows.add(
            _EnvRow(
              key: ValueKey('tom-env-row-${line.index}'),
              line: line,
              reveal: _showValues || _shown.contains(line.key),
              locks: locks,
              onShow: () => setState(() => _shown.add(line.key)),
              onCopy: () => unawaited(_copy(line)),
              onEditValue: () => unawaited(_editValue(context, env, line)),
              onValue: (value) => _edit(
                env.withValue(line.index, value),
                texts.text(
                  'history.editValueMessage.text',
                  params: {'key': line.key},
                ),
              ),
              onKey: (key) {
                try {
                  _edit(
                    env.withKey(line.index, key),
                    texts.text(
                      'history.renameKeyMessage.text',
                      params: {'from': line.key, 'to': key},
                    ),
                  );
                } on ArgumentError {
                  // Not echoed: what was typed may be a pasted value.
                  _say(
                    texts.text(
                      'env.invalidKeyMessage.text',
                      params: {'key': line.key},
                    ),
                  );
                }
              },
              onToggle: () => _edit(
                env.withToggled(line.index),
                line.kind == ForgeEnvLineKind.entry
                    ? texts.text(
                        'history.commentOutMessage.text',
                        params: {'key': line.key},
                      )
                    : texts.text(
                        'history.activateMessage.text',
                        params: {'key': line.key},
                      ),
              ),
              onDelete: () => _edit(
                env.withoutLine(line.index),
                texts.text(
                  'history.deleteEntryMessage.text',
                  params: {'key': line.key},
                ),
              ),
            ),
          );
      }
    }
    return ListView(
      key: const Key('tom-env-table'),
      padding: const EdgeInsets.only(bottom: 24),
      children: rows,
    );
  }

  Future<void> _editValue(
    BuildContext context,
    ForgeEnvFile env,
    ForgeEnvLine line,
  ) async {
    final value = await TomDialogs.showDialog<String>(
      context: context,
      builder: (context) => _ValueDialog(
        entryKey: line.key,
        initial: line.value,
        masked: !_showValues && !_shown.contains(line.key),
      ),
    );
    if (value == null || !mounted) return;
    final current = _parse(_session.text);
    final now = current.lines.where((l) => l.key == line.key && l.isEntry);
    if (now.isEmpty) return;
    _edit(
      current.withValue(now.first.index, value),
      texts.text('history.editValueMessage.text', params: {'key': line.key}),
    );
  }

  Future<void> _add(BuildContext context) async {
    final result = await TomDialogs.showDialog<(String, String)>(
      context: context,
      builder: (context) => _AddDialog(masked: !_showValues),
    );
    if (result == null || !mounted) return;
    final env = _parse(_session.text);
    if (env.entries.any((e) => e.key == result.$1)) {
      _say(
        texts.text('env.duplicateKeyMessage.text', params: {'key': result.$1}),
      );
      return;
    }
    _edit(
      env.withAdded(result.$1, result.$2),
      texts.text('history.addEntryMessage.text', params: {'key': result.$1}),
    );
  }
}

/// How the table's controls are locked: by the file being read-only (for the
/// controls that change it) and by each control's own grade.
class _Locks {
  const _Locks({
    required this.texts,
    required this.readOnly,
    required this.lockedTip,
    required this.notPermitted,
  });

  final TomTexts texts;

  /// Whether the file is read-only (the session, the host or the grade).
  final bool readOnly;

  /// The tooltip of a changing control while the file is read-only; null:
  /// its own.
  final String? lockedTip;

  /// What a control below `full` says.
  final String notPermitted;

  /// Whether a control with [grade] acts; one that [edits] the file only
  /// while it is not read-only.
  bool allows(TomAuthState grade, {bool edits = false}) =>
      grade.isInteractive && !(edits && readOnly);

  /// The tooltip a control with [grade] shows instead of its own, or null.
  String? tipFor(TomAuthState grade, {bool edits = false}) =>
      !grade.isInteractive
      ? notPermitted
      : edits && readOnly
      ? lockedTip
      : null;
}

/// One entry: its key, its value (or the three-dot link), and its actions.
class _EnvRow extends TomStatelessWidget {
  _EnvRow({
    super.key,
    required this.line,
    required this.reveal,
    required this.locks,
    required this.onShow,
    required this.onCopy,
    required this.onEditValue,
    required this.onValue,
    required this.onKey,
    required this.onToggle,
    required this.onDelete,
  });

  final ForgeEnvLine line;
  final bool reveal;
  final _Locks locks;
  final VoidCallback onShow;
  final VoidCallback onCopy;
  final VoidCallback onEditValue;
  final ValueChanged<String> onValue;
  final ValueChanged<String> onKey;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget buildContent(BuildContext context) {
    final texts = locks.texts;
    final theme = Theme.of(context);
    final active = line.kind == ForgeEnvLineKind.entry;
    final toggle = texts.grade('env.activeCheckbox');
    final keyGrade = texts.grade('env.keyField');
    final valueGrade = texts.grade('env.valueField');
    final hidden = texts.grade('env.hiddenValueSelect');
    final copyItem = texts.grade('env.copyMenuItem');
    final showItem = texts.grade('env.showMenuItem');
    final editItem = texts.grade('env.editMenuItem');
    final copyButton = texts.grade('env.copyIconButton');
    final delete = texts.grade('env.deleteIconButton');
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      color: active
          ? theme.colorScheme.onSurface
          : theme.colorScheme.onSurfaceVariant,
      fontStyle: active ? null : FontStyle.italic,
    );
    // Edit… while values are hidden: offered while the file may change,
    // greyed out under a locked tooltip, else left out.
    final editTip = locks.tipFor(editItem, edits: true);
    final offerEdit =
        editItem.isVisible &&
        (locks.allows(editItem, edits: true) || editTip != null);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          if (toggle.isVisible)
            Tooltip(
              message:
                  locks.tipFor(toggle, edits: true) ??
                  (active
                      ? texts.text('env.commentOutTooltip.tooltip')
                      : texts.text('env.activateTooltip.tooltip')),
              child: TomCheckbox(
                key: Key('tom-env-active-${line.key}'),
                tomId: 'env.activeCheckbox',
                value: active,
                onChanged: locks.allows(toggle, edits: true)
                    ? (_) => onToggle()
                    : null,
              ),
            ),
          SizedBox(
            width: 220,
            child: keyGrade.isVisible
                ? _CommitText(
                    key: Key('tom-env-key-${line.key}'),
                    value: line.key,
                    style: mono.copyWith(fontWeight: FontWeight.w600),
                    readOnly: !locks.allows(keyGrade, edits: true),
                    onCommit: onKey,
                  )
                : null,
          ),
          const Text(' = '),
          Expanded(
            child: reveal
                ? (valueGrade.isVisible
                      ? _CommitText(
                          key: Key('tom-env-value-${line.key}'),
                          value: line.value,
                          style: mono,
                          readOnly: !locks.allows(valueGrade, edits: true),
                          onCommit: onValue,
                        )
                      : const SizedBox.shrink())
                : Align(
                    alignment: Alignment.centerLeft,
                    child: TomPopupMenuButton<int>(
                      key: Key('tom-env-hidden-${line.key}'),
                      tomId: 'env.hiddenValueSelect',
                      enabled: hidden.isInteractive,
                      onSelected: (choice) => switch (choice) {
                        0 => onCopy(),
                        1 => onShow(),
                        _ => onEditValue(),
                      },
                      itemBuilder: (context) => [
                        if (copyItem.isVisible)
                          TomPopupMenuItem(
                            key: Key('tom-env-copy-${line.key}'),
                            tomId: 'env.copyMenuItem',
                            value: 0,
                            enabled: copyItem.isInteractive,
                            child: tomLockedTip(
                              locks.tipFor(copyItem),
                              TomText(tomId: 'env.copyMenuItem'),
                            ),
                          ),
                        if (showItem.isVisible)
                          TomPopupMenuItem(
                            key: Key('tom-env-show-${line.key}'),
                            tomId: 'env.showMenuItem',
                            value: 1,
                            enabled: showItem.isInteractive,
                            child: tomLockedTip(
                              locks.tipFor(showItem),
                              TomText(tomId: 'env.showMenuItem'),
                            ),
                          ),
                        if (offerEdit)
                          TomPopupMenuItem(
                            key: Key('tom-env-edit-${line.key}'),
                            tomId: 'env.editMenuItem',
                            value: 2,
                            enabled: locks.allows(editItem, edits: true),
                            child: tomLockedTip(
                              editTip,
                              TomText(tomId: 'env.editMenuItem'),
                            ),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: line.value.isEmpty
                            ? TomText(
                                tomId: 'env.emptyValueText',
                                style: mono.copyWith(
                                  color: theme.colorScheme.primary,
                                  decoration: TextDecoration.underline,
                                ),
                              )
                            : Text(
                                tomEnvMask,
                                style: mono.copyWith(
                                  color: theme.colorScheme.primary,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                      ),
                    ),
                  ),
          ),
          // The comment column: one width for every row, so the actions
          // line up whether or not a row has a comment.
          SizedBox(
            width: 240,
            child: line.comment.isEmpty
                ? null
                : Text(
                    '# ${line.comment}',
                    key: Key('tom-env-comment-${line.key}'),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
          ),
          if (reveal)
            TomIconButton(
              tomId: 'env.copyIconButton',
              tooltip: locks.tipFor(copyButton),
              onPressed: locks.allows(copyButton) ? onCopy : null,
              icon: const Icon(Icons.copy, size: 16),
            ),
          TomIconButton(
            key: Key('tom-env-delete-${line.key}'),
            tomId: 'env.deleteIconButton',
            tooltip: locks.tipFor(delete, edits: true),
            onPressed: locks.allows(delete, edits: true) ? onDelete : null,
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }
}

/// A text field that reports its value when committed (Enter or leaving it).
/// A read-only one takes no input but can still be selected and copied.
class _CommitText extends StatefulWidget {
  const _CommitText({
    super.key,
    required this.value,
    required this.style,
    required this.readOnly,
    required this.onCommit,
  });

  final String value;
  final TextStyle style;
  final bool readOnly;
  final ValueChanged<String> onCommit;

  @override
  State<_CommitText> createState() => _CommitTextState();
}

class _CommitTextState extends State<_CommitText> {
  late final TextEditingController _text = TextEditingController(
    text: widget.value,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_CommitText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _text.text != widget.value) {
      _text.text = widget.value;
    }
  }

  void _commit() {
    if (widget.readOnly || _text.text == widget.value) return;
    widget.onCommit(_text.text);
    // A refused commit leaves the file as it was: the field shows the file
    // again rather than keeping what was typed, which may be a pasted value.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _text.text != widget.value) _text.text = widget.value;
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    readOnly: widget.readOnly,
    style: widget.style,
    decoration: const InputDecoration(isDense: true, border: InputBorder.none),
    onSubmitted: (_) => _commit(),
  );
}

/// A value edited in a field that is masked while values are hidden.
class _ValueDialog extends TomStatefulWidget {
  _ValueDialog({
    required this.entryKey,
    required this.initial,
    required this.masked,
  });

  /// The entry's key, named in the title.
  final String entryKey;
  final String initial;
  final bool masked;

  @override
  State<_ValueDialog> createState() => _ValueDialogState();
}

class _ValueDialogState extends TomState<_ValueDialog> {
  late final TomTexts _texts = TomTexts(widget.constructionScope);

  late final TextEditingController _value = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final apply = _texts.grade('edit.applyButton');
    return TomAlertDialog(
      key: const Key('tom-env-value-dialog'),
      tomId: 'edit.valueDialog',
      params: {'key': widget.entryKey},
      content: SizedBox(
        width: 420,
        child: TomTextField(
          key: const Key('tom-env-value-field'),
          tomId: 'edit.valueField',
          controller: _value,
          obscureText: widget.masked,
          autofocus: true,
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
        tomLockedTip(
          apply.isInteractive
              ? null
              : _texts.text('common.notPermittedText.label'),
          TomFilledButton(
            key: const Key('tom-env-value-save'),
            tomId: 'edit.applyButton',
            onPressed: apply.isInteractive
                ? () => Navigator.pop(context, _value.text)
                : null,
          ),
        ),
      ],
    );
  }
}

/// A new entry: its key, and its value in a masked field while values are
/// hidden.
class _AddDialog extends TomStatefulWidget {
  _AddDialog({required this.masked});

  final bool masked;

  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends TomState<_AddDialog> {
  late final TomTexts _texts = TomTexts(widget.constructionScope);

  final TextEditingController _key = TextEditingController();
  final TextEditingController _value = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) {
    final valid = forgeIsEnvKey(_key.text.trim());
    final add = _texts.grade('add.addButton');
    return TomAlertDialog(
      key: const Key('tom-env-add-dialog'),
      tomId: 'add.addEntryDialog',
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TomTextField(
              key: const Key('tom-env-add-key'),
              tomId: 'add.keyField',
              controller: _key,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            TomTextField(
              key: const Key('tom-env-add-value'),
              tomId: 'add.valueField',
              controller: _value,
              obscureText: widget.masked,
            ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'common.cancelButton',
          onPressed: () => Navigator.pop(context),
        ),
        tomLockedTip(
          add.isInteractive
              ? null
              : _texts.text('common.notPermittedText.label'),
          TomFilledButton(
            key: const Key('tom-env-add-confirm'),
            tomId: 'add.addButton',
            onPressed: valid && add.isInteractive
                ? () => Navigator.pop(context, (_key.text.trim(), _value.text))
                : null,
          ),
        ),
      ],
    );
  }
}
