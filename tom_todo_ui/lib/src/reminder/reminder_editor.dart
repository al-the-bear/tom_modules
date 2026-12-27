/// The reminder editor of the Reminders area (webwork D8 §11.1, §11.2):
/// `due` (a time set here writes the first `reminders` entry), the
/// `reminders` entries, `repeat`, `remind` (its next moment and count
/// read-only), `priority`, `flag`, subtasks one level deep, `description`
/// and links. It edits a copy and answers it; the host writes it to the
/// item's home store.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;
import '../todo/todo_badges.dart' show tomTodoPriorityText;

/// The repetition forms the editor offers.
enum TomReminderRepeatChoice { none, daily, weekly, monthly, yearly }

/// The choice [rule] reads as in the editor (a rule it cannot name — every
/// two weeks, the nth weekday — reads as its form).
TomReminderRepeatChoice tomReminderRepeatChoiceOf(TomTodoRepeat? rule) =>
    switch (rule?.rule) {
      null || TomTodoRepeatRule.manual || TomTodoRepeatRule.after =>
        rule == null
            ? TomReminderRepeatChoice.none
            : TomReminderRepeatChoice.daily,
      TomTodoRepeatRule.daily => TomReminderRepeatChoice.daily,
      TomTodoRepeatRule.weekly => TomReminderRepeatChoice.weekly,
      TomTodoRepeatRule.monthly => TomReminderRepeatChoice.monthly,
      TomTodoRepeatRule.yearly => TomReminderRepeatChoice.yearly,
    };

const _weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// The rule [choice] writes, anchored on [day] (the due date, else today):
/// weekly on its weekday, monthly on its day, yearly on its day and month.
TomTodoRepeat? tomReminderRepeatFor(
  TomReminderRepeatChoice choice,
  DateTime day,
) => switch (choice) {
  TomReminderRepeatChoice.none => null,
  TomReminderRepeatChoice.daily => TomTodoRepeat(rule: TomTodoRepeatRule.daily),
  TomReminderRepeatChoice.weekly => TomTodoRepeat(
    rule: TomTodoRepeatRule.weekly,
    weekdays: [_weekdays[day.weekday - 1]],
  ),
  TomReminderRepeatChoice.monthly => TomTodoRepeat(
    rule: TomTodoRepeatRule.monthly,
    day: day.day,
  ),
  TomReminderRepeatChoice.yearly => TomTodoRepeat(
    rule: TomTodoRepeatRule.yearly,
    day: day.day,
    month: day.month,
  ),
};

/// Opens the reminder editor on a copy of [item]; answers the edited copy
/// on Save, null on Cancel. With [readOnly] (its home is read-only) every
/// field is shown and nothing can be changed. [now] is the moment new
/// entries default to.
Future<TomItem?> showTomReminderEditor(
  BuildContext context, {
  required TomItem item,
  required DateTime now,
  bool readOnly = false,
  String dueTime = tomDefaultReminderTime,
}) {
  final uiScope = tomTodoUiScopeFor(TomScope.current);
  return showDialog<TomItem>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
          child: TomReminderEditor(
            item: item,
            now: now,
            readOnly: readOnly,
            dueTime: dueTime,
            onDone: (edited) => Navigator.of(context).pop(edited),
          ),
        ),
      ),
    ),
  );
}

/// The editor's form; [onDone] gets the edited copy, or null on Cancel.
class TomReminderEditor extends TomStatefulWidget {
  TomReminderEditor({
    super.key,
    required this.item,
    required this.now,
    required this.onDone,
    this.readOnly = false,
    this.dueTime = tomDefaultReminderTime,
  });

  final TomItem item;
  final DateTime now;
  final ValueChanged<TomItem?> onDone;
  final bool readOnly;
  final String dueTime;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomReminderEditor> createState() => _TomReminderEditorState();
}

class _TomReminderEditorState extends TomState<TomReminderEditor> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  late final TomItem _draft = widget.item.copy();
  late final TextEditingController _title = TextEditingController(
    text: _draft.headline,
  );
  late final TextEditingController _description = TextEditingController(
    text: _draft.description ?? '',
  );
  final TextEditingController _subtask = TextEditingController();
  final TextEditingController _link = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _subtask.dispose();
    _link.dispose();
    super.dispose();
  }

  bool get _readOnly => widget.readOnly;

  DateTime get _anchorDay {
    final due = _draft.due;
    if (due != null) return due;
    return DateTime(widget.now.year, widget.now.month, widget.now.day);
  }

  List<TomItem> get _subtasks => [
    for (final child in _draft.container?.children ?? const <TomItemChild>[])
      if (child is TomItemInline) child.item,
  ];

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.due ?? widget.now,
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (picked != null && mounted) setState(() => _draft.due = picked);
  }

  /// A time set with the due date writes the first `reminders` entry (D8
  /// §11.2): an `{at}` on the due day.
  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null || !mounted) return;
    final day = _anchorDay;
    final at = tomFormatMoment(
      DateTime(day.year, day.month, day.day, picked.hour, picked.minute),
    );
    setState(() {
      _draft.due ??= DateTime.utc(day.year, day.month, day.day);
      final rest = _draft.reminders.length > 1
          ? _draft.reminders.sublist(1)
          : const <TomItemReminder>[];
      _draft.reminders = [TomItemReminder(at: at), ...rest];
    });
  }

  Future<void> _addReminder() async {
    final day = await showDatePicker(
      context: context,
      initialDate: widget.now,
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null || !mounted) return;
    addReminderAt(
      DateTime(day.year, day.month, day.day, time.hour, time.minute),
    );
  }

  /// Adds an `{at}` entry at [moment].
  void addReminderAt(DateTime moment) => setState(
    () => _draft.reminders = [
      ..._draft.reminders,
      TomItemReminder(at: tomFormatMoment(moment)),
    ],
  );

  void _addSubtask() {
    final title = _subtask.text.trim();
    if (title.isEmpty) return;
    final id =
        '${_draft.id}-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    setState(() {
      final container = _draft.container ??= TomItemContainer();
      container.children = [
        ...container.children,
        TomItemInline(
          TomItem(id: id, headline: title, status: TomTodoStatus.notStarted)
            ..addType(TomItemType.reminder),
        ),
      ];
      _subtask.clear();
    });
  }

  void _addLink() {
    final ref = _link.text.trim();
    if (ref.isEmpty) return;
    setState(() {
      _draft.links.related = [
        ..._draft.links.related,
        TomItemRelated(ref: ref),
      ];
      _link.clear();
    });
  }

  void _save() {
    _draft
      ..headline = _title.text.trim()
      ..description = _description.text.trim().isEmpty
          ? null
          : _description.text;
    widget.onDone(_draft);
  }

  String _entryText(TomItemReminder entry) {
    final at =
        tomParseMoment(entry.snoozedUntil) ??
        tomReminderEntryMoment(entry, _draft.due);
    if (at == null) return entry.before ?? entry.at ?? '';
    final local = at.toLocal();
    final day = TomItem.encodeDate(
      DateTime.utc(local.year, local.month, local.day),
    );
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return texts.text(
      'reminderDetails.reminderEntryText.label',
      params: {'day': day, 'time': time},
    );
  }

  String _repeatText(TomReminderRepeatChoice choice) => switch (choice) {
    TomReminderRepeatChoice.none => texts.text(
      'reminderDetails.repeatNoneText.label',
    ),
    TomReminderRepeatChoice.daily => texts.text(
      'reminderDetails.repeatDailyText.label',
    ),
    TomReminderRepeatChoice.weekly => texts.text(
      'reminderDetails.repeatWeeklyText.label',
    ),
    TomReminderRepeatChoice.monthly => texts.text(
      'reminderDetails.repeatMonthlyText.label',
    ),
    TomReminderRepeatChoice.yearly => texts.text(
      'reminderDetails.repeatYearlyText.label',
    ),
  };

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final readOnly = _readOnly;
    final firstEntry = _draft.reminders.isEmpty ? null : _draft.reminders.first;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: TomText(
            tomId: 'reminderDetails.headingText',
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
                  key: const Key('tom-reminder-editor-title'),
                  tomId: 'reminderDetails.titleField',
                  controller: _title,
                  readOnly: readOnly,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TomInputChip(
                      key: const Key('tom-reminder-editor-due'),
                      tomId: 'reminderDetails.dueChip',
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
                    TomInputChip(
                      key: const Key('tom-reminder-editor-time'),
                      tomId: 'reminderDetails.timeChip',
                      params: {
                        'time': firstEntry == null
                            ? null
                            : _entryText(firstEntry),
                      },
                      avatar: const Icon(Icons.schedule, size: 18),
                      onPressed: readOnly ? null : _pickTime,
                    ),
                    TomDropdownMenu<TomTodoPriority?>(
                      key: const Key('tom-reminder-editor-priority'),
                      tomId: 'reminderDetails.prioritySelect',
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
                  ],
                ),
                TomSwitchListTile(
                  key: const Key('tom-reminder-editor-flag'),
                  tomId: 'reminderDetails.flagSwitch',
                  contentPadding: EdgeInsets.zero,
                  value: _draft.flag,
                  onChanged: readOnly
                      ? null
                      : (v) => setState(() => _draft.flag = v),
                ),
                const SizedBox(height: 8),
                TomText(
                  tomId: 'reminderDetails.remindersText',
                  style: theme.textTheme.titleSmall,
                ),
                for (final (i, entry) in _draft.reminders.indexed)
                  Row(
                    key: ValueKey('tom-reminder-editor-entry-$i'),
                    children: [
                      const Icon(Icons.notifications_none, size: 16),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_entryText(entry))),
                      if (!readOnly)
                        TomIconButton(
                          key: ValueKey('tom-reminder-editor-entry-$i-remove'),
                          tomId: 'reminderDetails.removeReminderIconButton',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(
                            () => _draft.reminders = [
                              for (final (j, e) in _draft.reminders.indexed)
                                if (j != i) e,
                            ],
                          ),
                        ),
                    ],
                  ),
                if (!readOnly)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TomTextButton(
                      key: const Key('tom-reminder-editor-add-reminder'),
                      tomId: 'reminderDetails.addReminderButton',
                      onPressed: _addReminder,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    TomDropdownMenu<TomReminderRepeatChoice>(
                      key: const Key('tom-reminder-editor-repeat'),
                      tomId: 'reminderDetails.repeatSelect',
                      enabled: !readOnly,
                      initialSelection: tomReminderRepeatChoiceOf(
                        _draft.repeat,
                      ),
                      onSelected: (c) => setState(
                        () => _draft.repeat = c == null
                            ? null
                            : tomReminderRepeatFor(c, _anchorDay),
                      ),
                      dropdownMenuEntries: [
                        for (final c in TomReminderRepeatChoice.values)
                          DropdownMenuEntry(value: c, label: _repeatText(c)),
                      ],
                    ),
                    TomDropdownMenu<TomReminderRepeatChoice>(
                      key: const Key('tom-reminder-editor-remind'),
                      tomId: 'reminderDetails.remindSelect',
                      enabled: !readOnly,
                      initialSelection: tomReminderRepeatChoiceOf(
                        _draft.remind,
                      ),
                      onSelected: (c) => setState(() {
                        _draft.remind = c == null
                            ? null
                            : tomReminderRepeatFor(c, _anchorDay);
                        _draft.nextRemind = _draft.remind == null
                            ? null
                            : tomFirstRemind(_draft.remind!, widget.now);
                      }),
                      dropdownMenuEntries: [
                        for (final c in TomReminderRepeatChoice.values)
                          DropdownMenuEntry(value: c, label: _repeatText(c)),
                      ],
                    ),
                  ],
                ),
                if (_draft.remind != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TomText(
                      key: const Key('tom-reminder-editor-remind-state'),
                      tomId: 'reminderDetails.remindStateText',
                      params: {
                        'next': _draft.nextRemind ?? '',
                        'count': _draft.remindCount ?? 0,
                      },
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 12),
                TomText(
                  tomId: 'reminderDetails.subtasksText',
                  style: theme.textTheme.titleSmall,
                ),
                for (final sub in _subtasks)
                  Row(
                    key: ValueKey('tom-reminder-editor-subtask-${sub.id}'),
                    children: [
                      TomCheckbox(
                        key: ValueKey(
                          'tom-reminder-editor-subtask-${sub.id}-check',
                        ),
                        tomId: 'reminderDetails.subtaskCheckbox',
                        value: sub.status == TomTodoStatus.completed,
                        onChanged: readOnly
                            ? null
                            : (v) => setState(
                                () => sub.status = v == true
                                    ? TomTodoStatus.completed
                                    : TomTodoStatus.notStarted,
                              ),
                      ),
                      Expanded(child: Text(sub.headline)),
                      if (!readOnly)
                        TomIconButton(
                          key: ValueKey(
                            'tom-reminder-editor-subtask-${sub.id}-remove',
                          ),
                          tomId: 'reminderDetails.removeSubtaskIconButton',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(
                            () => _draft.container!.children = [
                              for (final c in _draft.container!.children)
                                if (c is! TomItemInline || c.item.id != sub.id)
                                  c,
                            ],
                          ),
                        ),
                    ],
                  ),
                if (!readOnly)
                  TomTextField(
                    key: const Key('tom-reminder-editor-subtask-field'),
                    tomId: 'reminderDetails.subtaskField',
                    controller: _subtask,
                    onSubmitted: (_) => _addSubtask(),
                  ),
                const SizedBox(height: 12),
                TomTextField(
                  key: const Key('tom-reminder-editor-description'),
                  tomId: 'reminderDetails.descriptionField',
                  controller: _description,
                  readOnly: readOnly,
                  minLines: 2,
                  maxLines: 8,
                ),
                const SizedBox(height: 12),
                TomText(
                  tomId: 'reminderDetails.linksText',
                  style: theme.textTheme.titleSmall,
                ),
                for (final (i, link) in _draft.links.related.indexed)
                  Row(
                    key: ValueKey('tom-reminder-editor-link-$i'),
                    children: [
                      const Icon(Icons.link, size: 16),
                      const SizedBox(width: 8),
                      Expanded(child: Text(link.label ?? link.ref)),
                      if (!readOnly)
                        TomIconButton(
                          key: ValueKey('tom-reminder-editor-link-$i-remove'),
                          tomId: 'reminderDetails.removeLinkIconButton',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(
                            () => _draft.links.related = [
                              for (final (j, l) in _draft.links.related.indexed)
                                if (j != i) l,
                            ],
                          ),
                        ),
                    ],
                  ),
                if (!readOnly)
                  TomTextField(
                    key: const Key('tom-reminder-editor-link-field'),
                    tomId: 'reminderDetails.linkField',
                    controller: _link,
                    onSubmitted: (_) => _addLink(),
                  ),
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
                  key: const Key('tom-reminder-editor-cancel'),
                  tomId: 'reminderDetails.closeButton',
                  onPressed: () => widget.onDone(null),
                )
              else
                TomTextButton(
                  key: const Key('tom-reminder-editor-cancel'),
                  tomId: 'common.cancelButton',
                  onPressed: () => widget.onDone(null),
                ),
              if (!readOnly) ...[
                const SizedBox(width: 8),
                TomFilledButton(
                  key: const Key('tom-reminder-editor-save'),
                  tomId: 'reminderDetails.saveButton',
                  onPressed: _title.text.trim().isEmpty ? null : _save,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
