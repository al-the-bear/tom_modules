/// The todo details editor: every field of a todo in one place.
///
/// The row stays a line — checkbox, title, badges — and this dialog is where a
/// todo's facets are edited: whose it is, status, priority, due date,
/// estimate, tags, the description, the dependencies, blockers, decisions,
/// scope and references. What other todos it blocks and the last queue run's
/// answer are shown, never edited: the first is derived, the second written
/// by the run.
/// It is one surface for every host: each opens it and writes what it returns
/// through its own one write path, so a todo is edited the same way wherever
/// it is shown.
///
/// The dialog edits a **copy** and returns it; it never writes. Cancel returns
/// null and changes nothing.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'package:tom_file_editors/tom_file_editors.dart';

import '../todo_file/todo_references.dart';
import 'todo_agent.dart';
import 'todo_badges.dart';

/// A todo the dependency picker can offer: its id, its title, and where it
/// lives, so two todos with the same title can be told apart.
class TomTodoCandidate {
  const TomTodoCandidate({
    required this.id,
    required this.title,
    required this.where,
  });

  final String id;
  final String title;
  final String where;
}

/// Copies every editable field of [from] onto [to] — the one place that knows
/// what "the details" are, so the three hosts cannot apply a different subset.
void tomCopyTodoDetails(TomItem from, TomItem to) {
  final copy = from.copy();
  to
    ..headline = copy.headline
    ..description = copy.description
    ..status = copy.status
    ..priority = copy.priority
    ..due = copy.due
    ..estimate = copy.estimate
    ..tags = copy.tags
    ..dependencies = copy.dependencies
    ..blockedBy = copy.blockedBy
    ..blockedUntil = copy.blockedUntil
    ..notes = copy.notes
    ..created = copy.created
    ..updated = copy.updated
    ..completedDate = copy.completedDate
    ..author = copy.author
    ..completedBy = copy.completedBy;
  to.links.external = copy.links.external;
  (to.workflow ??= TomItemWorkflow())
    ..userAction = copy.workflow?.userAction ?? false
    ..scope = copy.workflow?.scope
    ..decisions = copy.workflow?.decisions ?? []
    ..archived = copy.workflow?.archived
    ..deleted = copy.workflow?.deleted
    ..role = copy.workflow?.role
    ..guidelines = copy.workflow?.guidelines ?? {};
}

/// One decision's three fields in the editor.
class _DecisionFields {
  _DecisionFields(TomTodoDecision d)
    : summary = TextEditingController(text: d.summary),
      question = TextEditingController(text: d.decisionNeeded),
      answer = TextEditingController(text: d.decision ?? '');

  final TextEditingController summary;
  final TextEditingController question;
  final TextEditingController answer;

  TomTodoDecision toDecision() => TomTodoDecision(
    summary: summary.text.trim(),
    decisionNeeded: question.text.trim(),
    decision: answer.text.trim().isEmpty ? null : answer.text.trim(),
  );

  void dispose() {
    summary.dispose();
    question.dispose();
    answer.dispose();
  }
}

/// One reference's fields in the editor.
class _ReferenceFields {
  _ReferenceFields(TomTodoReference r)
    : path = TextEditingController(text: r.path ?? ''),
      url = TextEditingController(text: r.url ?? ''),
      description = TextEditingController(text: r.description ?? ''),
      type = TextEditingController(text: r.type ?? ''),
      lines = TextEditingController(text: r.lines ?? '');

  final TextEditingController path;
  final TextEditingController url;
  final TextEditingController description;
  final TextEditingController type;
  final TextEditingController lines;

  static String? _value(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  /// Null when the row is empty; a reference needs a path, a URL or a
  /// description (the schema's rule).
  TomTodoReference? toReference() {
    final reference = TomTodoReference(
      path: _value(path),
      url: _value(url),
      description: _value(description),
      type: _value(type),
      lines: _value(lines),
    );
    return reference.path == null &&
            reference.url == null &&
            reference.description == null
        ? null
        : reference;
  }

  bool get isBlank =>
      [path, url, description, type, lines].every((c) => c.text.trim().isEmpty);

  void dispose() {
    for (final c in [path, url, description, type, lines]) {
      c.dispose();
    }
  }
}

/// Opens the details editor for [todo] and returns the edited copy, or null
/// when the user cancelled.
///
/// [candidates] are the todos a dependency may name; [todo] itself is never
/// offered. A dependency naming a todo that is not among them is kept and
/// shown as missing rather than dropped.
///
/// [author] is the identity the edit is made as (`TomIdentity.
/// attributionOf`): a status moved to `completed` here records it as
/// `completed_by`, null when no identity is set.
///
/// [agentOffers] are the roles and guideline choices the *Agent* section
/// offers (the host's: its workspace's `_ai`), filled in when they arrive —
/// the editor does not wait for them; without them both are typed.
///
/// [readOnly] shows the todo without letting it change — a host whose user
/// may only read the file: every field can be selected and copied but takes
/// no input, nothing is added or removed, there is no Save, and the dialog
/// always returns null.
///
/// [scope] is the scope the editor reads its words and grades under (the
/// `details.*` elements); default the scope current now, and the package's
/// own ([tomTodoUiScope]) when that is the root. A field graded `none` is
/// left out, one below `full` takes no input.
Future<TomItem?> showTomTodoDetails(
  BuildContext context, {
  required TomItem todo,
  required List<TomTodoCandidate> candidates,
  String? author,
  Future<TomTodoAgentOffers?>? agentOffers,
  bool readOnly = false,
  TomScope? scope,
}) {
  final uiScope = tomTodoUiScopeFor(scope ?? TomScope.current);
  return showDialog<TomItem>(
    context: context,
    builder: (context) => uiScope.runInScope(() {
      final editor = _TodoDetailsEditor(
        todo: todo,
        candidates: candidates,
        author: author,
        agentOffers: agentOffers,
        readOnly: readOnly,
      );
      // A phone gets the whole screen: a form this long in a centred dialog
      // leaves a strip of fields between two margins.
      return MediaQuery.sizeOf(context).width < 600
          ? Dialog.fullscreen(child: editor)
          : Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 640,
                  maxHeight: 720,
                ),
                child: editor,
              ),
            );
    }),
  );
}

class _TodoDetailsEditor extends TomStatefulWidget {
  _TodoDetailsEditor({
    required this.todo,
    required this.candidates,
    required this.author,
    required this.agentOffers,
    required this.readOnly,
  });

  final TomItem todo;
  final List<TomTodoCandidate> candidates;
  final String? author;
  final Future<TomTodoAgentOffers?>? agentOffers;
  final bool readOnly;

  @override
  State<_TodoDetailsEditor> createState() => _TodoDetailsEditorState();
}

class _TodoDetailsEditorState extends TomState<_TodoDetailsEditor> {
  /// The texts outside widgets: the status and priority words, a missing
  /// dependency's name.
  late final TomTexts texts = TomTexts(widget.constructionScope);
  late final String _estimatePath = TomCtr.resolvePath(
    'details.estimateField',
    widget.constructionScope,
  )!;
  late final String _blockedUntilPath = TomCtr.resolvePath(
    'details.blockedUntilField',
    widget.constructionScope,
  )!;

  late final TomItem _draft = widget.todo.copy();
  late final TextEditingController _title = TextEditingController(
    text: _draft.headline,
  );
  late final TextEditingController _description = TextEditingController(
    text: _draft.description ?? '',
  );
  late final TextEditingController _estimate = TextEditingController(
    text: _draft.estimate ?? '',
  );
  final TextEditingController _tag = TextEditingController();
  late final TextEditingController _notes = TextEditingController(
    text: _draft.notes ?? '',
  );
  late final TextEditingController _blockedUntil = TextEditingController(
    text: _draft.blockedUntil.join('\n'),
  );
  late final TextEditingController _scopeProjects = TextEditingController(
    text: (_draft.workflow?.scope?.projects ?? []).join(', '),
  );
  late final TextEditingController _scopeModule = TextEditingController(
    text: _draft.workflow?.scope?.module ?? '',
  );
  late final TextEditingController _scopeArea = TextEditingController(
    text: _draft.workflow?.scope?.area ?? '',
  );
  late final TextEditingController _scopePath = TextEditingController(
    text: _draft.workflow?.scope?.path ?? '',
  );
  late final TextEditingController _scopeFiles = TextEditingController(
    text: (_draft.workflow?.scope?.files ?? []).join('\n'),
  );
  late final List<_DecisionFields> _decisions = [
    for (final d in _draft.workflow?.decisions ?? const <TomTodoDecision>[])
      _DecisionFields(d),
  ];
  late final List<_ReferenceFields> _references = [
    for (final r in _draft.links.external) _ReferenceFields(r),
  ];
  late final TomTodoAgentDraft _agent = TomTodoAgentDraft.of(_draft)
    ..addListener(_agentChanged);

  void _agentChanged() {
    if (mounted) setState(() {});
  }

  /// The *Agent* section, constructed under the editor's scope.
  late final TomTodoAgentSection _agentSection = widget.constructionScope
      .runInScope(
        () => TomTodoAgentSection(
          draft: _agent,
          offers: widget.agentOffers,
          readOnly: widget.readOnly,
        ),
      );

  /// Whether the estimate is no duration the model stores.
  bool _estimateInvalid = false;

  /// The first `blocked_until` line the model refuses, or null.
  String? _blockedUntilRefused;

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _estimate,
      _tag,
      _notes,
      _blockedUntil,
      _scopeProjects,
      _scopeModule,
      _scopeArea,
      _scopePath,
      _scopeFiles,
    ]) {
      c.dispose();
    }
    for (final d in _decisions) {
      d.dispose();
    }
    for (final r in _references) {
      r.dispose();
    }
    _agent.dispose();
    super.dispose();
  }

  static List<String> _lines(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  /// The first `blocked_until` line the model refuses, validated as the
  /// model validates them; null when every line is a condition.
  String? _checkBlockedUntil(String text) {
    for (final line in _lines(text)) {
      try {
        TomItem.checkBlockedUntil(line);
      } on FormatException {
        return line;
      }
    }
    return null;
  }

  /// Whether the estimate is refused by the model.
  ///
  /// Validated by the model's own constructor rather than a pattern of this
  /// dialog's, so the dialog cannot accept a value the codec would refuse.
  bool _checkEstimate(String text) {
    if (text.trim().isEmpty) return false;
    try {
      TomItem(id: 'check', headline: 'check', estimate: text.trim());
      return false;
    } on Object {
      return true;
    }
  }

  bool get _canSave =>
      _title.text.trim().isNotEmpty &&
      !_estimateInvalid &&
      _blockedUntilRefused == null &&
      _decisions.every((d) => d.summary.text.trim().isNotEmpty) &&
      _agent.roleIsValid &&
      _references.every((r) => r.isBlank || r.toReference() != null);

  void _addTag() {
    final tag = _tag.text.trim().replaceFirst(RegExp('^#'), '');
    if (tag.isEmpty) return;
    setState(() {
      if (!_draft.tags.contains(tag)) _draft.tags.add(tag);
      _tag.clear();
    });
  }

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  void _save() {
    if (widget.readOnly) return;
    final scope = TomTodoScope(
      projects: [
        for (final p in _scopeProjects.text.split(','))
          if (p.trim().isNotEmpty) p.trim(),
      ],
      module: _text(_scopeModule),
      area: _text(_scopeArea),
      path: _text(_scopePath),
      files: _lines(_scopeFiles.text),
    );
    _draft
      ..headline = _title.text.trim()
      ..description = _description.text.trim().isEmpty
          ? null
          : _description.text
      ..estimate = _estimate.text.trim().isEmpty ? null : _estimate.text.trim()
      ..notes = _notes.text.trim().isEmpty ? null : _notes.text
      ..blockedUntil = _lines(_blockedUntil.text);
    _draft.links.external = [for (final r in _references) ?r.toReference()];
    (_draft.workflow ??= TomItemWorkflow())
      ..scope = scope.isEmpty ? null : scope
      ..decisions = [for (final d in _decisions) d.toDecision()];
    _agent.applyTo(_draft);
    // The schema's decision rule, applied in the same edit: an open question
    // makes the todo decision-needed, answering the last one moves it back to
    // not-started — so the answer and the status are one undo entry.
    tomApplyDecisionRule(_draft, previous: widget.todo);
    // The status the form ended on, applied as one change from the stored
    // one, so completing records the date and the completer and reopening
    // clears them — the same rule as the checkbox.
    final today = DateTime.now();
    final next = _draft.status;
    _draft
      ..status = widget.todo.status
      ..changeStatus(next, on: today, by: widget.author)
      ..updated = today;
    Navigator.of(context).pop(_draft);
  }

  TomTodoCandidate? _candidate(String id) {
    for (final c in widget.candidates) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.due ?? DateTime.now(),
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (picked != null && mounted) setState(() => _draft.due = picked);
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final readOnly = widget.readOnly;
    // The tag field draws a hint, not a component's label: its grade is
    // asked by its path.
    final tagGrade = TomAuthorization.resolveAuth(
      texts.path('details.tagField'),
    );
    final offered = [
      if (!readOnly)
        for (final c in widget.candidates)
          if (c.id != _draft.id && !_draft.dependencies.contains(c.id)) c,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: TomText(
            tomId: 'details.headingText',
            style: theme.textTheme.titleLarge,
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TomTextField(
                  key: const Key('tom-todo-details-title'),
                  tomId: 'details.titleField',
                  controller: _title,
                  readOnly: readOnly,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TomDropdownMenu<TomTodoStatus>(
                      key: const Key('tom-todo-details-status'),
                      tomId: 'details.statusSelect',
                      enabled: !readOnly,
                      initialSelection: _draft.status,
                      onSelected: (s) {
                        if (s != null) setState(() => _draft.status = s);
                      },
                      dropdownMenuEntries: [
                        for (final s in TomTodoStatus.values)
                          DropdownMenuEntry(
                            value: s,
                            label: tomTodoStatusText(texts, s),
                          ),
                      ],
                    ),
                    TomDropdownMenu<TomTodoPriority?>(
                      key: const Key('tom-todo-details-priority'),
                      tomId: 'details.prioritySelect',
                      enabled: !readOnly,
                      initialSelection: _draft.priority,
                      onSelected: (p) => setState(() => _draft.priority = p),
                      dropdownMenuEntries: [
                        DropdownMenuEntry(
                          value: null,
                          label: tomTodoPriorityText(texts, null),
                        ),
                        for (final p in TomTodoPriority.values)
                          DropdownMenuEntry(
                            value: p,
                            label: tomTodoPriorityText(texts, p),
                          ),
                      ],
                    ),
                    TomInputChip(
                      key: const Key('tom-todo-details-due'),
                      tomId: 'details.dueChip',
                      params: {
                        'due': _draft.due == null
                            ? null
                            : TomItem.encodeDate(_draft.due!),
                      },
                      avatar: const Icon(Icons.event, size: 18),
                      onPressed: readOnly ? null : _pickDue,
                      onDeleted: readOnly || _draft.due == null
                          ? null
                          : () => setState(() => _draft.due = null),
                    ),
                    SizedBox(
                      width: 200,
                      child: TomTextField(
                        key: const Key('tom-todo-details-estimate'),
                        tomId: 'details.estimateField',
                        controller: _estimate,
                        readOnly: readOnly,
                        decoration: InputDecoration(
                          errorText: _estimateInvalid
                              ? TomCtr.text(_estimatePath, 'error.duration')
                              : null,
                          errorMaxLines: 2,
                        ),
                        onChanged: (text) => setState(
                          () => _estimateInvalid = _checkEstimate(text),
                        ),
                      ),
                    ),
                  ],
                ),
                TomSwitchListTile(
                  key: const Key('tom-todo-details-user-action'),
                  tomId: 'details.userActionSwitch',
                  contentPadding: EdgeInsets.zero,
                  value: _draft.workflow?.userAction ?? false,
                  onChanged: readOnly
                      ? null
                      : (v) => setState(
                          () =>
                              (_draft.workflow ??= TomItemWorkflow())
                                      .userAction =
                                  v,
                        ),
                ),
                const SizedBox(height: 8),
                TomText(
                  tomId: 'details.tagsText',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final tag in _draft.tags)
                      // A tag is data, not a text of this package.
                      InputChip(
                        key: Key('tom-todo-details-tag-$tag'),
                        label: Text('#$tag'),
                        onDeleted: readOnly
                            ? null
                            : () => setState(() => _draft.tags.remove(tag)),
                      ),
                    if (!readOnly && tagGrade.isVisible)
                      SizedBox(
                        width: 160,
                        // A hint and no label: a label, even one that never
                        // floats, takes room above the field and moves it off
                        // the chips' line. The field is graded as
                        // `details.tagField`, its hint is `details.tagHintText`.
                        child: TextField(
                          key: const Key('tom-todo-details-tag-input'),
                          controller: _tag,
                          readOnly: !tagGrade.isInteractive,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: texts.text('details.tagHintText.label'),
                          ),
                          onSubmitted: (_) => _addTag(),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TomTextField(
                  key: const Key('tom-todo-details-description'),
                  tomId: 'details.descriptionField',
                  controller: _description,
                  readOnly: readOnly,
                  minLines: 4,
                  maxLines: 12,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TomText(
                  tomId: 'details.dependsOnText',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final id in _draft.dependencies)
                      InputChip(
                        key: Key('tom-todo-details-dependency-$id'),
                        avatar: Icon(
                          _candidate(id) == null ? Icons.link_off : Icons.link,
                          size: 18,
                        ),
                        // A target that cannot be found is named, not dropped:
                        // it may be in a document that is not open, or come
                        // back with an undo.
                        label: Text(
                          _candidate(id)?.title ??
                              texts.text(
                                'details.missingDependencyText.label',
                                params: {'id': id},
                              ),
                        ),
                        tooltip: _candidate(id)?.where,
                        onDeleted: readOnly
                            ? null
                            : () => setState(
                                () => _draft.dependencies.remove(id),
                              ),
                      ),
                    if (offered.isNotEmpty)
                      TomPopupMenuButton<String>(
                        key: const Key('tom-todo-details-add-dependency'),
                        tomId: 'details.addDependencySelect',
                        onSelected: (id) =>
                            setState(() => _draft.dependencies.add(id)),
                        itemBuilder: (context) => [
                          for (final c in offered)
                            PopupMenuItem(
                              value: c.id,
                              child: Text('${c.title} — ${c.where}'),
                            ),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.add, size: 18),
                          label: TomText(tomId: 'details.addDependencyText'),
                        ),
                      ),
                  ],
                ),
                _agentSection,
                const SizedBox(height: 16),
                ..._blockerFields(theme),
                if (_draft.blocking.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ..._blockingList(theme),
                ],
                const SizedBox(height: 16),
                ..._decisionFields(theme),
                const SizedBox(height: 16),
                TomTextField(
                  key: const Key('tom-todo-details-notes'),
                  tomId: 'details.notesField',
                  controller: _notes,
                  readOnly: readOnly,
                  minLines: 2,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_draft.workflow?.lastAnswer case final answer?
                    when answer.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _lastAnswer(theme, answer),
                ],
                const SizedBox(height: 8),
                _scopeTile(),
                _referencesTile(),
                _record(theme),
                if ((_draft.workflow?.processes ?? const <TomTodoProcess>[])
                    .isNotEmpty)
                  _processes(theme),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (readOnly)
                TomTextButton(
                  key: const Key('tom-todo-details-cancel'),
                  tomId: 'details.closeButton',
                  onPressed: () => Navigator.of(context).pop(),
                )
              else
                TomTextButton(
                  key: const Key('tom-todo-details-cancel'),
                  tomId: 'common.cancelButton',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              if (!readOnly) ...[
                const SizedBox(width: 8),
                TomFilledButton(
                  key: const Key('tom-todo-details-save'),
                  tomId: 'details.saveButton',
                  onPressed: _canSave ? _save : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _blockerFields(ThemeData theme) {
    final readOnly = widget.readOnly;
    final offered = [
      if (!readOnly)
        for (final c in widget.candidates)
          if (c.id != _draft.id && !_draft.blockedBy.contains(c.id)) c,
    ];
    final refused = _blockedUntilRefused;
    return [
      TomText(
        tomId: 'details.blockedByText',
        style: theme.textTheme.labelLarge,
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final id in _draft.blockedBy)
            InputChip(
              key: Key('tom-todo-details-blocker-$id'),
              avatar: const Icon(Icons.block, size: 18),
              label: Text(_candidate(id)?.title ?? id),
              tooltip: _candidate(id)?.where,
              onDeleted: readOnly
                  ? null
                  : () => setState(() => _draft.blockedBy.remove(id)),
            ),
          if (offered.isNotEmpty)
            TomPopupMenuButton<String>(
              key: const Key('tom-todo-details-add-blocker'),
              tomId: 'details.addBlockerSelect',
              onSelected: (id) => setState(() => _draft.blockedBy.add(id)),
              itemBuilder: (context) => [
                for (final c in offered)
                  PopupMenuItem(
                    value: c.id,
                    child: Text('${c.title} — ${c.where}'),
                  ),
              ],
              child: Chip(
                avatar: const Icon(Icons.add, size: 18),
                label: TomText(tomId: 'details.addBlockerText'),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TomTextField(
        key: const Key('tom-todo-details-blocked-until'),
        tomId: 'details.blockedUntilField',
        controller: _blockedUntil,
        readOnly: readOnly,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(
          errorText: refused == null
              ? null
              : TomCtr.text(_blockedUntilPath, 'error.condition', {
                  'line': refused,
                }),
          errorMaxLines: 2,
        ),
        onChanged: (text) =>
            setState(() => _blockedUntilRefused = _checkBlockedUntil(text)),
      ),
    ];
  }

  /// The todos whose `blocked_by` names this one: derived, kept in step by
  /// the todo writers, so shown here and never edited. A todo the candidates
  /// know is named by its title, one in another quest by its reference.
  List<Widget> _blockingList(ThemeData theme) => [
    TomText(tomId: 'details.blocksText', style: theme.textTheme.labelLarge),
    const SizedBox(height: 4),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in _draft.blocking)
          Chip(
            key: Key('tom-todo-details-blocks-$id'),
            avatar: const Text('⛓️'),
            label: Text(_candidate(id)?.title ?? id),
          ),
      ],
    ),
  ];

  /// The final answer of the queue run that executed the todo (Markdown),
  /// written by the run and replaced by the next one.
  Widget _lastAnswer(ThemeData theme, String answer) => Container(
    key: const Key('tom-todo-details-last-answer'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: theme.colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TomText(tomId: 'details.answerText', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        // tom_file_editors' renderer, made in its package's scope, where the hosts
        // mount its words.
        SelectionArea(
          child: TomFileEditorTexts.atRoot(
            () => TomMarkdownBody(markdown: answer, compact: true),
          ),
        ),
      ],
    ),
  );

  List<Widget> _decisionFields(ThemeData theme) => [
    Row(
      children: [
        Expanded(
          child: TomText(
            tomId: 'details.decisionsText',
            style: theme.textTheme.labelLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!widget.readOnly)
          TomTextButton(
            key: const Key('tom-todo-details-add-decision'),
            tomId: 'details.addDecisionButton',
            onPressed: () => setState(
              () => _decisions.add(
                _DecisionFields(
                  TomTodoDecision(summary: '', decisionNeeded: ''),
                ),
              ),
            ),
            icon: const Icon(Icons.add),
          ),
      ],
    ),
    for (final (i, d) in _decisions.indexed)
      Card(
        key: Key('tom-todo-details-decision-$i'),
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TomTextField(
                      key: Key('tom-todo-details-decision-$i-summary'),
                      tomId: 'details.decision.summaryField',
                      controller: d.summary,
                      readOnly: widget.readOnly,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (!widget.readOnly)
                    TomIconButton(
                      tomId: 'details.decision.removeIconButton',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _decisions.removeAt(i).dispose();
                      }),
                    ),
                ],
              ),
              TomTextField(
                key: Key('tom-todo-details-decision-$i-question'),
                tomId: 'details.decision.questionField',
                controller: d.question,
                readOnly: widget.readOnly,
                minLines: 1,
                maxLines: 6,
              ),
              TomTextField(
                key: Key('tom-todo-details-decision-$i-answer'),
                tomId: 'details.decision.answerField',
                controller: d.answer,
                readOnly: widget.readOnly,
                minLines: 1,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ),
  ];

  Widget _scopeTile() => TomExpansionTile(
    key: const Key('tom-todo-details-scope'),
    tomId: 'details.scopeTile',
    tilePadding: EdgeInsets.zero,
    initiallyExpanded: !(_draft.workflow?.scope?.isEmpty ?? true),
    children: [
      TomTextField(
        tomId: 'details.scope.projectsField',
        controller: _scopeProjects,
        readOnly: widget.readOnly,
      ),
      TomTextField(
        tomId: 'details.scope.moduleField',
        controller: _scopeModule,
        readOnly: widget.readOnly,
      ),
      TomTextField(
        tomId: 'details.scope.areaField',
        controller: _scopeArea,
        readOnly: widget.readOnly,
      ),
      TomTextField(
        tomId: 'details.scope.pathField',
        controller: _scopePath,
        readOnly: widget.readOnly,
      ),
      TomTextField(
        tomId: 'details.scope.filesField',
        controller: _scopeFiles,
        readOnly: widget.readOnly,
        minLines: 1,
        maxLines: 6,
      ),
    ],
  );

  Widget _referencesTile() => TomExpansionTile(
    key: const Key('tom-todo-details-references'),
    tomId: 'details.referencesTile',
    params: {'count': _references.length},
    tilePadding: EdgeInsets.zero,
    initiallyExpanded: _references.isNotEmpty,
    children: [
      for (final (i, r) in _references.indexed)
        Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TomTextField(
                        key: Key('tom-todo-details-reference-$i-path'),
                        tomId: 'details.reference.pathField',
                        controller: r.path,
                        readOnly: widget.readOnly,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (!widget.readOnly)
                      TomIconButton(
                        tomId: 'details.reference.removeIconButton',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _references.removeAt(i).dispose();
                        }),
                      ),
                  ],
                ),
                TomTextField(
                  tomId: 'details.reference.urlField',
                  controller: r.url,
                  readOnly: widget.readOnly,
                  onChanged: (_) => setState(() {}),
                ),
                TomTextField(
                  tomId: 'details.reference.descriptionField',
                  controller: r.description,
                  readOnly: widget.readOnly,
                  onChanged: (_) => setState(() {}),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TomTextField(
                        tomId: 'details.reference.typeField',
                        controller: r.type,
                        readOnly: widget.readOnly,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TomTextField(
                        tomId: 'details.reference.linesField',
                        controller: r.lines,
                        readOnly: widget.readOnly,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      if (!widget.readOnly)
        Align(
          alignment: Alignment.centerLeft,
          child: TomTextButton(
            key: const Key('tom-todo-details-add-reference'),
            tomId: 'details.addReferenceButton',
            onPressed: () => setState(
              () => _references.add(_ReferenceFields(const TomTodoReference())),
            ),
            icon: const Icon(Icons.add),
          ),
        ),
    ],
  );

  /// Who and when — set by whoever wrote the todo, shown and never edited
  /// here. A save stamps `updated`, and `completed_date` when this save
  /// completes it.
  Widget _record(ThemeData theme) {
    String date(DateTime? d) => d == null ? '—' : TomItem.encodeDate(d);
    final style = theme.textTheme.bodySmall;
    return Padding(
      key: const Key('tom-todo-details-record'),
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          TomText(
            tomId: 'details.record.authorText',
            params: {'value': _draft.author ?? '—'},
            style: style,
          ),
          TomText(
            tomId: 'details.record.createdText',
            params: {'value': date(_draft.created)},
            style: style,
          ),
          TomText(
            tomId: 'details.record.updatedText',
            params: {'value': date(_draft.updated)},
            style: style,
          ),
          TomText(
            tomId: 'details.record.completedText',
            params: {'value': date(_draft.completedDate)},
            style: style,
          ),
          TomText(
            tomId: 'details.record.completedByText',
            params: {'value': _draft.completedBy ?? '—'},
            style: style,
          ),
        ],
      ),
    );
  }

  /// The processes started on the todo (`processes`), read-only: each its
  /// process, owner and run, its position (or a state-only process's
  /// status) and its history, newest last. The process engine moves them;
  /// a save keeps them as they are.
  Widget _processes(ThemeData theme) {
    final small = theme.textTheme.bodySmall;
    return Padding(
      key: const Key('tom-todo-details-processes'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TomText(
            tomId: 'details.processesText',
            style: theme.textTheme.labelLarge,
          ),
          for (final process
              in (_draft.workflow?.processes ?? const <TomTodoProcess>[]))
            Padding(
              key: Key('tom-todo-details-process-${process.process}'),
              padding: const EdgeInsets.only(top: 4, left: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TomText(
                    tomId: 'details.process.nameText',
                    params: {
                      'process': process.process,
                      'owner': process.owner ?? '—',
                      'run': process.run ?? '—',
                    },
                    style: theme.textTheme.titleSmall,
                  ),
                  if (process.status case final status?)
                    TomText(
                      tomId: 'details.process.statusText',
                      params: {'status': status},
                      style: small,
                    )
                  else
                    TomText(
                      tomId: 'details.process.positionText',
                      params: {
                        'position': tomTodoProcessPosition(process.position),
                      },
                      style: small,
                    ),
                  if (process.history.isNotEmpty) ...[
                    TomText(tomId: 'details.process.historyText', style: small),
                    for (final move in process.history)
                      TomText(
                        tomId: 'details.process.moveText',
                        params: {
                          'at': move.at,
                          'by': move.by ?? '—',
                          'to':
                              move.status ??
                              tomTodoProcessPosition(move.position),
                        },
                        style: small,
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
