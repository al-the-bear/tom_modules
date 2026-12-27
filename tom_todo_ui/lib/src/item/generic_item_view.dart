/// The generic item view (Webwork D2 §2.6, D4 §2.1): every field of an
/// item as a group, what it has and what it could have, and its types.
///
/// The stored types are added and removed here; the computed ones are shown
/// read-only with what they come from. A field the item's home store cannot
/// hold is disabled with the reason ("Not stored in todo files"), an
/// extension the item lacks can be added, a read-only home disables
/// everything, and a password item shows no values at all (S9: the caller
/// says so with [TomGenericItemView.concealValues], this package knows no
/// item kinds).
///
/// The view edits a copy: each valid edit is answered through
/// [TomGenericItemView.onChanged] with the whole item, read back through
/// [TomItem.fromMap], so a value the model refuses is shown at its field and
/// never handed out. It never writes; the host writes what it gets through
/// its one write path.
///
/// Constructed under `tom_todo_ui`'s scope: its words are the entries
/// `generic.*` of `tom_todo_ui_en.json`; the view is graded as the editor
/// `generic.itemEditor` (read: every field disabled; none: not built), its
/// buttons as their elements.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/utilities.dart'
    show tomEmitYamlDocument, tomYamlToPlain;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:yaml/yaml.dart' as yaml;

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;
import 'item_field_labels.dart';
import 'item_fields.dart';
import 'person_offers.dart';

/// Every field of [item] as a group, editable as [home] allows.
class TomGenericItemView extends TomStatefulWidget {
  TomGenericItemView({
    super.key,
    required this.item,
    required this.home,
    required this.onChanged,
    this.typeContext = const TomItemTypeContext(),
    this.concealValues = false,
    this.peopleOffers = const [],
  });

  /// The item shown. Never mutated: the view edits a copy.
  final TomItem item;

  /// What the item's home store holds and whether it can be written.
  final TomItemHomeCapabilities home;

  /// Each valid edit, as the whole item.
  final ValueChanged<TomItem> onChanged;

  /// What the computed types are read from (the kinds of the containers).
  final TomItemTypeContext typeContext;

  /// A password item (S9): no value is shown, nothing is edited.
  final bool concealValues;

  /// The people `assignees` and `people` offer (the host's contacts): with
  /// any, each of the two fields gets Add person.
  final List<TomPersonOffer> peopleOffers;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomGenericItemView> createState() => _TomGenericItemViewState();
}

class _TomGenericItemViewState extends TomState<TomGenericItemView> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  late Map<String, Object?> _map = widget.item.toMap();
  late TomItem _item = widget.item.copy();
  final Map<String, String> _errors = {};
  final Map<String, TextEditingController> _controllers = {};
  final Set<TomItemFieldExtension> _added = {};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _editable(TomAuthState grade) =>
      grade == TomAuthState.full &&
      !widget.home.readOnly &&
      !widget.concealValues;

  // ── Edits ────────────────────────────────────────────────────────────

  /// Sets [key] to [value] (null removes it) when the model takes the
  /// result; else shows why at the field.
  void _set(String key, Object? value) {
    final next = Map<String, Object?>.of(_map);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _apply(key, () => TomItem.fromMap(next), next);
  }

  void _apply(
    String key,
    TomItem Function() build, [
    Map<String, Object?>? next,
  ]) {
    try {
      final item = build();
      setState(() {
        _item = item;
        _map = next ?? item.toMap();
        _errors.remove(key);
      });
      widget.onChanged(item.copy());
    } on Object catch (error) {
      setState(() => _errors[key] = _reasonOf(error));
    }
  }

  String _reasonOf(Object error) => texts.text(
    'generic.invalidMessage.text',
    params: {
      'error': switch (error) {
        FormatException(:final message) => message,
        ArgumentError(:final message) => '$message',
        _ => '$error',
      },
    },
  );

  /// Reads [text] as the value of [key]'s kind; throws a [FormatException]
  /// for a value the kind cannot be.
  Object? _parse(String key, TomItemFieldKind kind, String text) {
    final trimmed = text.trim();
    switch (kind) {
      case TomItemFieldKind.line:
        return trimmed.isEmpty ? null : trimmed;
      case TomItemFieldKind.text:
        return trimmed.isEmpty ? null : text;
      case TomItemFieldKind.number:
        if (trimmed.isEmpty) return null;
        return int.tryParse(trimmed) ??
            (throw FormatException('"$trimmed" is no whole number'));
      case TomItemFieldKind.date:
        if (trimmed.isEmpty) return null;
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed) ||
            DateTime.tryParse(trimmed) == null) {
          throw FormatException('"$trimmed" is no date yyyy-MM-dd');
        }
        return trimmed;
      case TomItemFieldKind.list:
        final lines = [
          for (final line in text.split('\n'))
            if (line.trim().isNotEmpty) line.trim(),
        ];
        return lines.isEmpty ? null : lines;
      case TomItemFieldKind.structured:
        if (trimmed.isEmpty) return null;
        return tomYamlToPlain(yaml.loadYaml(text));
      case TomItemFieldKind.identity ||
          TomItemFieldKind.derived ||
          TomItemFieldKind.status ||
          TomItemFieldKind.priority ||
          TomItemFieldKind.flag:
        throw StateError('$key is not edited as text');
    }
  }

  void _edited(String key, TomItemFieldKind kind, String text) {
    final Object? value;
    try {
      value = _parse(key, kind, text);
    } on Object catch (error) {
      setState(() => _errors[key] = _reasonOf(error));
      return;
    }
    _set(key, value);
  }

  /// Adds a person the user picks from the host's offers to [key]
  /// (`assignees` or `people`), and shows the new value in its field.
  Future<void> _addPerson(String key) async {
    final choice = await showTomPersonPicker(
      context,
      offers: widget.peopleOffers,
      withRole: key == 'people',
    );
    if (choice == null || !mounted) return;
    final value = tomAddPerson(key, _map[key], choice.offer, role: choice.role);
    _set(key, value);
    if (!_errors.containsKey(key)) {
      _controllers[key]?.text = _textOf(TomItemFieldKind.structured, value);
    }
  }

  static String _textOf(TomItemFieldKind kind, Object? value) {
    if (value == null) return '';
    return switch (kind) {
      TomItemFieldKind.list when value is List => value.join('\n'),
      TomItemFieldKind.structured => tomEmitYamlDocument(value).trimRight(),
      _ => '$value',
    };
  }

  TextEditingController _controller(String key, TomItemFieldKind kind) =>
      _controllers.putIfAbsent(
        key,
        () => TextEditingController(text: _textOf(kind, _map[key])),
      );

  // ── Types ────────────────────────────────────────────────────────────

  void _addType(TomItemType type) =>
      _apply('item_types', () => _item.copy()..addType(type));

  void _removeType(String wire) => _apply('item_types', () {
    final item = _item.copy();
    item.itemTypes = [
      for (final t in item.itemTypes)
        if (t != wire) t,
    ];
    item.check();
    return TomItem.fromMap(item.toMap());
  });

  // ── Words ────────────────────────────────────────────────────────────

  String _typeLabel(TomItemType type) => switch (type) {
    TomItemType.todo => texts.text('generic.types.todoText.label'),
    TomItemType.reminder => texts.text('generic.types.reminderText.label'),
    TomItemType.issue => texts.text('generic.types.issueText.label'),
    TomItemType.dependencyChange => texts.text(
      'generic.types.dependencyChangeText.label',
    ),
    TomItemType.journalEntry => texts.text(
      'generic.types.journalEntryText.label',
    ),
    TomItemType.mindmapNode => texts.text(
      'generic.types.mindmapNodeText.label',
    ),
    TomItemType.email => texts.text('generic.types.emailText.label'),
  };

  String _computedFrom(TomItemType type) => switch (type) {
    TomItemType.journalEntry => texts.text(
      'generic.types.fromJournalText.label',
    ),
    TomItemType.mindmapNode => texts.text(
      'generic.types.fromMindmapText.label',
    ),
    _ => texts.text('generic.types.fromMailText.label'),
  };

  String _notHeld() => switch (widget.home.kind) {
    TomItemHomeKind.document => texts.text('generic.notInDocumentMessage.text'),
    TomItemHomeKind.todoFile => texts.text('generic.notInTodoFileMessage.text'),
    TomItemHomeKind.collaboration => texts.text(
      'generic.notInCollaborationMessage.text',
    ),
    TomItemHomeKind.issues => texts.text('generic.notInIssuesMessage.text'),
    TomItemHomeKind.mail => texts.text('generic.notInMailMessage.text'),
    TomItemHomeKind.other => texts.text('generic.notInStoreMessage.text'),
  };

  String _groupTitle(String id) => switch (id) {
    'identity' => texts.text('generic.groups.identityText.label'),
    'text' => texts.text('generic.groups.textText.label'),
    'classification' => texts.text('generic.groups.classificationText.label'),
    'planning' => texts.text('generic.groups.planningText.label'),
    'dependencies' => texts.text('generic.groups.dependenciesText.label'),
    'links' => texts.text('generic.groups.linksText.label'),
    'context' => texts.text('generic.groups.contextText.label'),
    'provenance' => texts.text('generic.groups.provenanceText.label'),
    'body' => texts.text('generic.groups.bodyText.label'),
    'container' => texts.text('generic.groups.containerText.label'),
    'people' => texts.text('generic.groups.peopleText.label'),
    'mail' => texts.text('generic.groups.mailText.label'),
    'issue' => texts.text('generic.groups.issueText.label'),
    _ => texts.text('generic.groups.workflowText.label'),
  };

  String _statusLabel(TomTodoStatus status) => switch (status) {
    TomTodoStatus.notStarted => texts.text(
      'generic.status.notStartedText.label',
    ),
    TomTodoStatus.inProgress => texts.text(
      'generic.status.inProgressText.label',
    ),
    TomTodoStatus.blocked => texts.text('generic.status.blockedText.label'),
    TomTodoStatus.decisionNeeded => texts.text(
      'generic.status.decisionNeededText.label',
    ),
    TomTodoStatus.failed => texts.text('generic.status.failedText.label'),
    TomTodoStatus.waitingForRepeat => texts.text(
      'generic.status.waitingForRepeatText.label',
    ),
    TomTodoStatus.group => texts.text('generic.status.groupText.label'),
    TomTodoStatus.none => texts.text('generic.status.noneText.label'),
    TomTodoStatus.completed => texts.text('generic.status.completedText.label'),
    TomTodoStatus.cancelled => texts.text('generic.status.cancelledText.label'),
  };

  String _priorityLabel(TomTodoPriority? priority) => switch (priority) {
    null => texts.text('generic.priority.noneText.label'),
    TomTodoPriority.low => texts.text('generic.priority.lowText.label'),
    TomTodoPriority.medium => texts.text('generic.priority.mediumText.label'),
    TomTodoPriority.high => texts.text('generic.priority.highText.label'),
    TomTodoPriority.critical => texts.text(
      'generic.priority.criticalText.label',
    ),
  };

  // ── Building ─────────────────────────────────────────────────────────

  @override
  Widget buildContent(BuildContext context) {
    final grade = TomAuthorization.resolveAuth(
      texts.path('generic.itemEditor'),
    );
    if (grade == TomAuthState.none) return const SizedBox.shrink();
    final editable = _editable(grade);
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('generic-item-view'),
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.concealValues)
          _banner(theme, texts.text('generic.concealedMessage.text'))
        else if (widget.home.readOnly)
          _banner(theme, texts.text('generic.readOnlyMessage.text')),
        for (final group in tomItemFieldGroups)
          _group(context, group, editable),
      ],
    );
  }

  Widget _banner(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      key: const ValueKey('generic-item-banner'),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  bool _hasExtension(TomItemFieldGroup group) =>
      group.keys.any(_map.containsKey) || _added.contains(group.extension);

  bool _holdsGroup(TomItemFieldGroup group) =>
      group.keys.any(widget.home.holds);

  Widget _group(BuildContext context, TomItemFieldGroup group, bool editable) {
    final theme = Theme.of(context);
    final extension = group.extension;
    final present = extension == null || _hasExtension(group);
    return Padding(
      key: ValueKey('item-group-${group.id}'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_groupTitle(group.id), style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          if (group.id == 'identity') _types(theme, editable),
          if (!present)
            if (_holdsGroup(group))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TomTextButton(
                  key: ValueKey('item-add-${group.id}'),
                  tomId: 'generic.addExtensionButton',
                  params: {'extension': _groupTitle(group.id)},
                  onPressed: editable
                      ? () => setState(() => _added.add(extension))
                      : null,
                ),
              )
            else
              _reason(theme, _notHeld(), ValueKey('item-reason-${group.id}'))
          else
            for (final key in group.keys) _field(context, key, editable),
        ],
      ),
    );
  }

  Widget _types(ThemeData theme, bool editable) {
    final held = widget.home.holds('item_types');
    final computed = [
      for (final type in _item.types(widget.typeContext))
        if (type.computed) type,
    ];
    final canEdit = editable && held;
    return Padding(
      key: const ValueKey('item-types'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final wire in _item.itemTypes)
                if (TomItemType.tryWire(wire)?.computed != true)
                  Row(
                    key: ValueKey('item-type-$wire'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Chip(
                        label: Text(
                          widget.concealValues
                              ? texts.text('generic.hiddenText.label')
                              : switch (TomItemType.tryWire(wire)) {
                                  final TomItemType type => _typeLabel(type),
                                  null => wire,
                                },
                        ),
                      ),
                      if (canEdit)
                        TomIconButton(
                          key: ValueKey('item-remove-type-$wire'),
                          tomId: 'generic.removeTypeIconButton',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => _removeType(wire),
                        ),
                    ],
                  ),
              if (!widget.concealValues)
                for (final type in computed)
                  Tooltip(
                    message: _computedFrom(type),
                    child: Chip(
                      key: ValueKey('item-computed-type-${type.wire}'),
                      label: Text(_typeLabel(type)),
                      avatar: const Icon(Icons.auto_awesome, size: 14),
                    ),
                  ),
            ],
          ),
          if (!widget.concealValues)
            for (final type in computed)
              _reason(
                theme,
                '${_typeLabel(type)}: ${_computedFrom(type)}',
                ValueKey('item-computed-from-${type.wire}'),
              ),
          if (canEdit && !widget.concealValues)
            Wrap(
              spacing: 6,
              children: [
                for (final type in TomItemType.values)
                  if (type.stored && !_item.hasStoredType(type))
                    TomTextButton(
                      key: ValueKey('item-add-type-${type.wire}'),
                      tomId: 'generic.addTypeButton',
                      params: {'type': _typeLabel(type)},
                      onPressed: () => _addType(type),
                    ),
              ],
            ),
          if (!held) _reason(theme, _notHeld(), const ValueKey('types-reason')),
          if (_errors['item_types'] case final error?)
            _reason(
              theme,
              error,
              const ValueKey('types-error'),
              color: theme.colorScheme.error,
            ),
        ],
      ),
    );
  }

  Widget _reason(ThemeData theme, String text, Key key, {Color? color}) =>
      Padding(
        key: key,
        padding: const EdgeInsets.only(top: 2, bottom: 4),
        child: Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: color ?? theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );

  Widget _field(BuildContext context, String key, bool editable) {
    final kind = tomItemFieldKind(key);
    final held = widget.home.holds(key);
    final label = tomItemFieldLabel(texts, key);
    final helper = !held
        ? _notHeld()
        : switch (kind) {
            TomItemFieldKind.identity => texts.text(
              'generic.identityMessage.text',
            ),
            TomItemFieldKind.derived => texts.text(
              'generic.derivedMessage.text',
            ),
            _ => null,
          };
    final enabled =
        editable &&
        held &&
        kind != TomItemFieldKind.identity &&
        kind != TomItemFieldKind.derived;
    final error = _errors[key];
    final fieldKey = ValueKey('item-field-$key');
    if (widget.concealValues) {
      return ListTile(
        key: fieldKey,
        dense: true,
        contentPadding: EdgeInsets.zero,
        enabled: false,
        title: Text(label),
        subtitle: Text(texts.text('generic.hiddenText.label')),
      );
    }
    final value = _map[key];
    switch (kind) {
      case TomItemFieldKind.flag:
        return SwitchListTile(
          key: fieldKey,
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: helper == null ? null : Text(helper),
          value: value == true,
          onChanged: enabled ? (on) => _set(key, on ? true : null) : null,
        );
      case TomItemFieldKind.status:
        return Padding(
          key: fieldKey,
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: value as String? ?? _item.status.wire,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              errorText: error,
            ),
            items: [
              for (final s in TomTodoStatus.values)
                DropdownMenuItem(value: s.wire, child: Text(_statusLabel(s))),
            ],
            onChanged: enabled ? (wire) => _set(key, wire) : null,
          ),
        );
      case TomItemFieldKind.priority:
        return Padding(
          key: fieldKey,
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: value as String?,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              errorText: error,
            ),
            items: [
              DropdownMenuItem<String?>(child: Text(_priorityLabel(null))),
              for (final p in TomTodoPriority.values)
                DropdownMenuItem(value: p.wire, child: Text(_priorityLabel(p))),
            ],
            onChanged: enabled ? (wire) => _set(key, wire) : null,
          ),
        );
      case TomItemFieldKind.identity ||
          TomItemFieldKind.derived ||
          TomItemFieldKind.line ||
          TomItemFieldKind.text ||
          TomItemFieldKind.date ||
          TomItemFieldKind.number ||
          TomItemFieldKind.list ||
          TomItemFieldKind.structured:
        // A value the table calls a line but the item holds as a structure
        // (a later format's shape) is edited as YAML, never flattened.
        final effective =
            (value is Map || (value is List && kind != TomItemFieldKind.list))
            ? TomItemFieldKind.structured
            : kind;
        final multiline =
            effective == TomItemFieldKind.text ||
            effective == TomItemFieldKind.list ||
            effective == TomItemFieldKind.structured;
        final textField = Padding(
          key: fieldKey,
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: _controller(key, effective),
            enabled: enabled,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 8 : 1,
            keyboardType: effective == TomItemFieldKind.number
                ? TextInputType.number
                : null,
            style: effective == TomItemFieldKind.structured
                ? const TextStyle(fontFamily: 'monospace')
                : null,
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              helperMaxLines: 2,
              errorText: error,
              errorMaxLines: 3,
              hintText: effective == TomItemFieldKind.date
                  ? texts.text('generic.dateHintText.label')
                  : null,
            ),
            onChanged: (text) => _edited(key, effective, text),
          ),
        );
        if (enabled &&
            widget.peopleOffers.isNotEmpty &&
            (key == 'assignees' || key == 'people')) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              textField,
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TomTextButton(
                  key: ValueKey('item-add-person-$key'),
                  tomId: 'generic.addPersonButton',
                  onPressed: () => _addPerson(key),
                ),
              ),
            ],
          );
        }
        return textField;
    }
  }
}

/// Shows [TomGenericItemView] full screen over [item]; answers the edited
/// item on Save, null on Cancel. Nothing is written: the host writes what
/// it gets.
Future<TomItem?> showTomGenericItemView(
  BuildContext context, {
  required TomItem item,
  required TomItemHomeCapabilities home,
  TomItemTypeContext typeContext = const TomItemTypeContext(),
  bool concealValues = false,
  List<TomPersonOffer> peopleOffers = const [],
  TomScope? scope,
}) {
  final uiScope = tomTodoUiScopeFor(scope ?? TomScope.current);
  return showDialog<TomItem>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => Dialog.fullscreen(
        key: const ValueKey('generic-item-dialog'),
        child: _GenericItemDialog(
          item: item,
          home: home,
          typeContext: typeContext,
          concealValues: concealValues,
          peopleOffers: peopleOffers,
        ),
      ),
    ),
  );
}

class _GenericItemDialog extends TomStatefulWidget {
  _GenericItemDialog({
    required this.item,
    required this.home,
    required this.typeContext,
    required this.concealValues,
    required this.peopleOffers,
  });

  final TomItem item;
  final TomItemHomeCapabilities home;
  final TomItemTypeContext typeContext;
  final bool concealValues;
  final List<TomPersonOffer> peopleOffers;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<_GenericItemDialog> createState() => _GenericItemDialogState();
}

class _GenericItemDialogState extends TomState<_GenericItemDialog> {
  TomItem? _edited;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final canSave =
        _edited != null && !widget.home.readOnly && !widget.concealValues;
    final view = widget.constructionScope.runInScope(
      () => TomGenericItemView(
        item: widget.item,
        home: widget.home,
        typeContext: widget.typeContext,
        concealValues: widget.concealValues,
        peopleOffers: widget.peopleOffers,
        onChanged: (item) => setState(() => _edited = item),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: TomText(
                  tomId: 'generic.headingText',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              TomTextButton(
                key: const ValueKey('generic-item-cancel'),
                tomId: 'generic.cancelButton',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),
              TomFilledButton(
                key: const ValueKey('generic-item-save'),
                tomId: 'generic.saveButton',
                onPressed: canSave
                    ? () => Navigator.of(context).pop(_edited)
                    : null,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: view),
      ],
    );
  }
}
