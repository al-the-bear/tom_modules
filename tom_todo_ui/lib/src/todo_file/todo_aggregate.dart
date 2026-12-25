/// Every todo file under a root, as one list.
///
/// Scanned lazily — a background walk that fills the list as it finds files
/// and never enters a hidden folder — and filtered by status, priority, tags,
/// quest, file subkind, blocked and decision-needed. Archived and deleted
/// siblings are included only while the source says so. Choosing a
/// row opens its file with the todo selected.
library;

import 'package:tom_basics/utilities.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart';
import '../todo/todo_badges.dart';
import 'todo_references.dart';

/// Where the aggregate view reads its todo files from, as one host has them.
abstract interface class TomTodoAggregateSource {
  /// The tree under the root, walked for `*.todo.yaml` files.
  TomFileSystem get tree;

  /// Whether the `-archived` / `-deleted` siblings are included — a root's
  /// own choice, where its host keeps one.
  bool get includeSiblings;

  /// Opens [id] of the todo file at [path] under the root.
  void openTodo(String path, String id);
}

/// One todo found by the walk.
class TomAggregateTodo {
  const TomAggregateTodo({
    required this.todo,
    required this.path,
    required this.name,
    required this.quest,
  });

  final TomItem todo;

  /// The file's path under the root.
  final String path;

  /// The file's parsed name: family, sibling, quest.
  final TomTodoFileName? name;

  /// The `quest:` key, or the quest the file name carries.
  final String? quest;
}

/// The walk: every `*.todo.yaml` under [tree]'s root, and the todos in it.
///
/// [includeSiblings] is the root's `todoSiblings` choice. At most [limit]
/// files are read, so a root pointed at a home folder ends rather than runs.
Stream<List<TomAggregateTodo>> tomScanTodoFiles(
  TomFileSystem tree, {
  required bool includeSiblings,
  int limit = 2000,
}) async* {
  final queue = <String>[''];
  var files = 0;
  while (queue.isNotEmpty && files < limit) {
    final dir = queue.removeAt(0);
    final List<TomFileEntry> entries;
    try {
      entries = await tree.list(tree.uriOf(dir));
    } on Object {
      continue;
    }
    final found = <TomAggregateTodo>[];
    for (final entry in entries) {
      if (entry.name.startsWith('.') || entry.name == 'node_modules') continue;
      if (entry.isDirectory) {
        if (entry.expandable) queue.add(entry.path);
        continue;
      }
      if (!entry.name.endsWith('.todo.yaml')) continue;
      final name = TomTodoFileName.parse(entry.name);
      if (!includeSiblings &&
          name != null &&
          name.sibling != TomTodoFileSibling.live) {
        continue;
      }
      files++;
      try {
        final content = await tree.read(tree.uriOf(entry.path));
        final file = TomTodoFile.parse(tomDecodeTextBytes(content.bytes).text);
        for (final todo in file.items) {
          found.add(
            TomAggregateTodo(
              todo: todo,
              path: entry.path,
              name: name,
              quest: file.quest ?? name?.quest,
            ),
          );
        }
      } on Object {
        // A file that is not a todo file contributes nothing.
      }
    }
    if (found.isNotEmpty) yield found;
  }
}

/// The aggregate view over [root].
///
/// Its words and grades are read under the scope it is constructed in (the
/// package's own, [tomTodoUiScope], when that is none): the `aggregate.*`
/// elements; a filter graded `none` is left out.
class TomTodoAggregateView extends TomStatefulWidget {
  TomTodoAggregateView({super.key, required this.source, this.references});

  final TomTodoAggregateSource source;

  /// Where the records of reference entries are read: a pointer row shows
  /// its record (title, status, its quest named); null shows pointers
  /// unresolved.
  final TomTodoReferenceSource? references;

  /// The scope it was constructed in, or the package's own at the root.
  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomTodoAggregateView> createState() => _AggregateState();
}

class _AggregateState extends TomState<TomTodoAggregateView> {
  /// The status, priority and file-kind words.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  final List<TomAggregateTodo> _todos = [];

  /// The pointers among [_todos], resolved once the walk ended: keyed
  /// `<quest>/<id>`.
  Map<String, TomTodoResolution> _refs = const {};
  StreamSubscription<List<TomAggregateTodo>>? _scan;
  bool _scanning = false;

  TomTodoStatus? _status;
  TomTodoPriority? _priority;
  String? _quest;
  TomTodoFileFamily? _family;
  bool _blocked = false;
  bool _decision = false;
  bool _hideDone = true;
  final TextEditingController _tag = TextEditingController();

  @override
  void initState() {
    super.initState();
    _rescan();
  }

  @override
  void dispose() {
    unawaited(_scan?.cancel());
    _tag.dispose();
    super.dispose();
  }

  void _rescan() {
    unawaited(_scan?.cancel());
    setState(() {
      _todos.clear();
      _scanning = true;
    });
    _scan =
        tomScanTodoFiles(
          widget.source.tree,
          includeSiblings: widget.source.includeSiblings,
        ).listen(
          (batch) {
            if (mounted) setState(() => _todos.addAll(batch));
          },
          onDone: () {
            if (mounted) setState(() => _scanning = false);
            unawaited(_resolveReferences());
          },
        );
  }

  Future<void> _resolveReferences() async {
    final source = widget.references;
    if (source == null) return;
    final pointers = [
      for (final row in _todos)
        if (row.todo.isPointer && row.quest != null) (row.quest!, row.todo),
    ];
    final refs = await TomTodoReferences.resolveAll(source, pointers);
    if (mounted) setState(() => _refs = refs);
  }

  /// The record a pointer row stands for, when it resolves to a live or
  /// archived one; null for any other row.
  TomTodoLocated? _recordOf(TomAggregateTodo row) {
    if (!row.todo.isPointer) return null;
    final res = _refs['${row.quest}/${row.todo.id}'];
    return res != null && res.isResolved && !res.isDeleted ? res.record : null;
  }

  /// What a row shows and is filtered by: a pointer's record, else the todo.
  TomItem _shown(TomAggregateTodo row) => _recordOf(row)?.item ?? row.todo;

  bool _matches(TomAggregateTodo row) {
    final t = _shown(row);
    if (_status != null && t.status != _status) return false;
    if (_priority != null && t.priority != _priority) return false;
    if (_quest != null && row.quest != _quest) return false;
    if (_family != null && row.name?.family != _family) return false;
    if (_blocked && t.status != TomTodoStatus.blocked && !t.hasBlocker) {
      return false;
    }
    if (_decision &&
        t.status != TomTodoStatus.decisionNeeded &&
        !t.hasOpenDecision) {
      return false;
    }
    if (_hideDone && t.isDone) return false;
    final tag = _tag.text.trim().toLowerCase();
    if (tag.isNotEmpty && !t.tags.any((x) => x.toLowerCase().contains(tag))) {
      return false;
    }
    return true;
  }

  String _familyText(TomTodoFileFamily family) => switch (family) {
    TomTodoFileFamily.quest => texts.text('aggregate.questFilesText.label'),
    TomTodoFileFamily.session => texts.text('aggregate.sessionFilesText.label'),
    TomTodoFileFamily.issues => texts.text('aggregate.issueFilesText.label'),
    TomTodoFileFamily.other => texts.text('aggregate.otherFilesText.label'),
  };

  @override
  Widget buildContent(BuildContext context) {
    final scope = widget.constructionScope;
    final rows = _todos.where(_matches).toList();
    final quests = {
      for (final t in _todos)
        if (t.quest != null) t.quest!,
    }.toList()..sort();
    final theme = Theme.of(context);
    return Column(
      key: const Key('tom-todo-aggregate'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TomDropdownButton<TomTodoStatus?>(
                tomId: 'aggregate.statusSelect',
                value: _status,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: TomText(tomId: 'common.anyStatusOption'),
                  ),
                  for (final v in TomTodoStatus.values)
                    DropdownMenuItem(
                      value: v,
                      child: Text(tomTodoStatusText(texts, v)),
                    ),
                ],
                onChanged: (v) => setState(() => _status = v),
              ),
              TomDropdownButton<TomTodoPriority?>(
                tomId: 'aggregate.prioritySelect',
                value: _priority,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: TomText(tomId: 'aggregate.anyPriorityOption'),
                  ),
                  for (final v in TomTodoPriority.values)
                    DropdownMenuItem(
                      value: v,
                      child: Text(tomTodoPriorityText(texts, v)),
                    ),
                ],
                onChanged: (v) => setState(() => _priority = v),
              ),
              TomDropdownButton<String?>(
                tomId: 'aggregate.questSelect',
                value: _quest,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: TomText(tomId: 'aggregate.anyQuestOption'),
                  ),
                  // A quest's name is data.
                  for (final q in quests)
                    DropdownMenuItem(value: q, child: Text(q)),
                ],
                onChanged: (v) => setState(() => _quest = v),
              ),
              TomDropdownButton<TomTodoFileFamily?>(
                tomId: 'aggregate.fileSelect',
                value: _family,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: TomText(tomId: 'aggregate.anyFileOption'),
                  ),
                  for (final f in TomTodoFileFamily.values)
                    DropdownMenuItem(value: f, child: Text(_familyText(f))),
                ],
                onChanged: (v) => setState(() => _family = v),
              ),
              SizedBox(
                width: 140,
                child: TomTextField(
                  key: const Key('tom-todo-aggregate-tag'),
                  tomId: 'aggregate.tagSearchField',
                  controller: _tag,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              TomFilterChip(
                tomId: 'aggregate.blockedChip',
                selected: _blocked,
                onSelected: (v) => setState(() => _blocked = v),
              ),
              TomFilterChip(
                tomId: 'aggregate.decisionNeededChip',
                selected: _decision,
                onSelected: (v) => setState(() => _decision = v),
              ),
              TomFilterChip(
                tomId: 'common.hideDoneChip',
                selected: _hideDone,
                onSelected: (v) => setState(() => _hideDone = v),
              ),
              TomIconButton(
                tomId: 'aggregate.rescanIconButton',
                onPressed: _rescan,
                icon: const Icon(Icons.refresh, size: 18),
              ),
              if (_scanning)
                TomText(
                  key: const Key('tom-todo-aggregate-count'),
                  tomId: 'aggregate.scanningText',
                  params: {'shown': rows.length, 'total': _todos.length},
                  style: theme.textTheme.labelSmall,
                )
              else
                TomText(
                  key: const Key('tom-todo-aggregate-count'),
                  tomId: 'aggregate.countText',
                  params: {'shown': rows.length, 'total': _todos.length},
                  style: theme.textTheme.labelSmall,
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => scope.runInScope(() {
              final row = rows[i];
              final t = _shown(row);
              final record = _recordOf(row);
              // The title, the id, the path and the tags are data.
              return ListTile(
                key: Key('tom-todo-aggregate-row-${row.todo.id}'),
                dense: true,
                leading: row.todo.isPointer && record == null
                    ? Icon(
                        Icons.link_off,
                        size: 18,
                        color: theme.colorScheme.error,
                      )
                    : TomTodoStatusIcon(status: t.status),
                title: Text(
                  row.todo.isPointer && record == null
                      ? row.todo.ref!
                      : t.headline.isEmpty
                      ? (t.description ?? '')
                      : t.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: row.todo.isPointer && record == null
                    ? TomText(
                        key: Key('tom-todo-aggregate-pointer-${row.todo.id}'),
                        tomId: 'aggregate.unresolvedPointerText',
                        params: {'ref': row.todo.ref, 'path': row.path},
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : row.todo.isPointer
                    ? TomText(
                        key: Key('tom-todo-aggregate-pointer-${row.todo.id}'),
                        tomId: 'aggregate.pointerText',
                        params: {'ref': row.todo.ref, 'path': row.path},
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Text(
                        [
                          t.id,
                          row.path,
                          if (t.priority != null)
                            tomTodoPriorityText(texts, t.priority),
                          if (t.tags.isNotEmpty) t.tags.join(', '),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                onTap: () => widget.source.openTodo(row.path, t.id),
              );
            }),
          ),
        ),
      ],
    );
  }
}

/// A status as an icon, for lists where the row's checkbox does not fit;
/// its tooltip is the status's word, read under the scope it is constructed
/// in (the package's own, [tomTodoUiScope], when that is none).
class TomTodoStatusIcon extends StatelessWidget {
  TomTodoStatusIcon({super.key, required this.status})
    : _scope = tomTodoUiScopeFor(TomScope.current);

  final TomTodoStatus status;

  final TomScope _scope;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final texts = TomTexts(_scope);
    final (icon, color) = switch (status) {
      TomTodoStatus.notStarted => (Icons.radio_button_unchecked, null),
      TomTodoStatus.inProgress => (Icons.timelapse, scheme.primary),
      TomTodoStatus.blocked => (Icons.block, scheme.error),
      TomTodoStatus.decisionNeeded => (Icons.help_outline, scheme.tertiary),
      // The work did not succeed: open, to be replanned.
      TomTodoStatus.failed => (Icons.error_outline, scheme.error),
      TomTodoStatus.waitingForRepeat => (Icons.event_repeat, scheme.secondary),
      TomTodoStatus.completed => (Icons.check_circle, scheme.primary),
      TomTodoStatus.cancelled => (Icons.cancel_outlined, scheme.outline),
      // A group of todos (its members in `comprised_of`), not work itself.
      TomTodoStatus.group => (Icons.account_tree_outlined, scheme.secondary),
      // An item currently not treated as a todo: neither open work nor done.
      TomTodoStatus.none => (Icons.remove_circle_outline, scheme.outline),
    };
    return Tooltip(
      message: tomTodoStatusText(texts, status),
      child: Icon(icon, size: 18, color: color),
    );
  }
}
