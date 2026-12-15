/// The annotation panel (D11 §8.1): the comments, anchored todos and
/// appointments on one anchor, and the one place a comment is written from.
///
/// It reaches its host only through [TomAnnotationPanelHost]: the store, the
/// anchor resolver, the author, the clock, the host's editors and its
/// history. The two behaviours a plausible panel gets wrong are refusals to
/// tidy: resolving a comment **collapses** it rather than removing it, and an
/// annotation whose position no longer resolves degrades in **presentation
/// only** — the place may come back through an undo or a merge.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:uuid/uuid.dart';

import 'annotation_editors.dart';
import 'annotation_host.dart';

enum _DraftKind { comment, reply, edit }

/// What the composer is writing: a new comment, a reply to [targetId], or an
/// edit of [targetId].
class _Draft {
  final _DraftKind kind;
  final String? targetId;

  const _Draft(this.kind, {this.targetId});
}

/// The annotations on [anchor], with their authoring controls.
class TomAnnotationPanel extends TomStatefulWidget {
  /// The anchor whose annotations are shown — the host's string.
  final String anchor;

  /// Everything the panel needs from its host.
  final TomAnnotationPanelHost host;

  /// Shows the annotations without offering to change them.
  final bool readOnly;

  TomAnnotationPanel({
    super.key,
    required this.anchor,
    required this.host,
    this.readOnly = false,
  });

  @override
  State<TomAnnotationPanel> createState() => TomAnnotationPanelState();
}

class TomAnnotationPanelState extends TomState<TomAnnotationPanel> {
  static const _uuid = Uuid();

  late final TomTexts _texts = TomTexts(widget.constructionScope);

  final TextEditingController _body = TextEditingController();
  _Draft? _draft;
  bool _showResolved = false;

  /// The store and anchor whose thread was last asked for, so a rebuild does
  /// not ask again.
  TomAnnotationStore? _askedStore;
  String? _askedAnchor;

  bool _threadInFlight = false;

  /// Why the thread could not be read, while it could not.
  Object? _threadFailure;

  /// Asks [store] for the anchor's thread once per store and anchor. A
  /// backend that keeps threads remotely loads it lazily; the others answer
  /// at once.
  void _ask(TomAnnotationStore store) {
    if (identical(store, _askedStore) && _askedAnchor == widget.anchor) {
      return;
    }
    _askedStore = store;
    _askedAnchor = widget.anchor;
    _threadInFlight = true;
    _threadFailure = null;
    final anchor = widget.anchor;
    unawaited(
      store.loadAnchor(anchor).then(
        (_) {
          if (!mounted || anchor != widget.anchor) return;
          setState(() {
            _threadInFlight = false;
            _threadFailure = store.offlineFailures[anchor];
          });
        },
        onError: (Object error) {
          if (!mounted || anchor != widget.anchor) return;
          setState(() {
            _threadInFlight = false;
            _threadFailure = error;
          });
        },
      ),
    );
  }

  void _retryThread() => setState(() {
    _askedStore = null;
    _askedAnchor = null;
  });

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TomAnnotationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.anchor != widget.anchor) {
      _threadInFlight = false;
      _threadFailure = null;
      _closeDraft();
    }
  }

  TomAnchorResolver get _anchors => widget.host.anchors;

  bool get _anchorLevelOnly => _anchors.anchorLevelOnly(widget.anchor);

  /// The position a new comment anchors on: the one selected, unless the
  /// anchor takes anchor-level annotations only.
  String? get _selectedPosition =>
      _anchorLevelOnly ? null : _anchors.selectedPosition(widget.anchor);

  /// The first line of the text at [position], cut to an excerpt; null when
  /// it has none.
  String? _excerpt(String position) {
    if (_anchorLevelOnly) return null;
    final line = _anchors
        .textAt(widget.anchor, position)
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    if (line.isEmpty) return null;
    return line.length <= _excerptLength
        ? line
        : '${line.substring(0, _excerptLength - 1)}…';
  }

  static const _excerptLength = 60;

  String _anchorSentence(String? position) {
    if (position == null) return _texts.text('panel.anchorWholeText.label');
    final excerpt = _excerpt(position);
    return excerpt == null
        ? _texts.text('panel.anchorNoTextText.label')
        : _texts.text(
            'panel.anchorExcerptText.label',
            params: {'excerpt': excerpt},
          );
  }

  String? _draftPosition(_Draft draft) {
    switch (draft.kind) {
      case _DraftKind.comment:
        return _selectedPosition;
      case _DraftKind.reply:
      case _DraftKind.edit:
        return widget.host.store
            ?.annotationsFor(widget.anchor)
            .comments
            .where((c) => c.id == draft.targetId)
            .firstOrNull
            ?.blockId;
    }
  }

  void _closeDraft() {
    _body.clear();
    _draft = null;
  }

  DateTime get _now => DateTime.now().toUtc();

  String get _author => widget.host.author;

  /// Runs one authoring [write] and records its edit on the host's history,
  /// then flushes. A flush that fails is reported, not thrown: the local
  /// effect and the history entry both stand.
  Future<void> _write(
    TomAnnotationStore store,
    Future<TomAnnotationEdit?> Function() write,
  ) async {
    final host = widget.host;
    final anchor = widget.anchor;
    final edit = await write();
    if (edit == null) return;
    host.record(edit);
    try {
      await store.flush();
    } catch (error) {
      host.deliveryFailed(
        store.scope,
        anchor: anchor,
        label: edit.label,
        error: error,
      );
    }
    host.refresh();
    if (mounted) setState(() {});
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final store = widget.host.store;
    if (store == null) {
      return _notice(theme, _texts.text('panel.notConfiguredText.label'));
    }
    _ask(store);

    final bucket = store.annotationsFor(widget.anchor);
    bool resolves(String position) =>
        _anchors.resolvesPosition(widget.anchor, position);
    final editors = widget.host.editors;

    return Column(
      key: const Key('tom-annotation-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(theme, store, editors),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              if (_draft != null) _composer(theme, store),
              ..._comments(theme, store, bucket, resolves),
              ..._todos(theme, store, bucket, editors, resolves),
              ..._appointments(theme, store, bucket, editors),
              if (_threadInFlight)
                Padding(
                  key: const Key('tom-annotations-loading'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      ),
                      const SizedBox(width: 8),
                      TomText(
                        tomId: 'panel.loadingText',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                )
              else if (_threadFailure != null)
                Padding(
                  key: const Key('tom-annotations-failed'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_off,
                        size: 14,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TomText(
                          tomId: 'panel.unreachableText',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      TomTextButton(
                        key: const Key('tom-annotations-retry'),
                        tomId: 'panel.retryButton',
                        onPressed: _retryThread,
                      ),
                    ],
                  ),
                )
              else if (bucket.isEmpty && _draft == null)
                Padding(
                  key: const Key('tom-annotations-none'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: TomText(
                    tomId: 'panel.noneText',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notice(ThemeData theme, String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
      ),
    ),
  );

  Widget _header(
    ThemeData theme,
    TomAnnotationStore store,
    TomAnnotationEditorRegistry editors,
  ) {
    final position = _selectedPosition;
    final label = _anchors.labelOf(widget.anchor).trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: label.isEmpty
                    ? TomText(
                        key: const Key('tom-annotation-title'),
                        tomId: 'panel.untitledText',
                        style: theme.textTheme.titleSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Text(
                        label,
                        key: const Key('tom-annotation-title'),
                        style: theme.textTheme.titleSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              TomIconButton(
                key: const Key('tom-annotation-add-comment'),
                tomId: 'panel.addCommentIconButton',
                iconSize: 18,
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: widget.readOnly
                    ? null
                    : () => setState(() {
                        _body.clear();
                        _draft = const _Draft(_DraftKind.comment);
                      }),
              ),
              TomIconButton(
                key: const Key('tom-annotation-add-todo'),
                tomId: 'panel.addTodoIconButton',
                iconSize: 18,
                icon: const Icon(Icons.add_task),
                onPressed: widget.readOnly || editors.todoBuilder == null
                    ? null
                    : () => _addTodo(store),
              ),
              TomIconButton(
                key: const Key('tom-annotation-add-appointment'),
                tomId: 'panel.addAppointmentIconButton',
                iconSize: 18,
                icon: const Icon(Icons.event_outlined),
                onPressed: widget.readOnly || editors.appointmentEditor == null
                    ? null
                    : () => _addAppointment(store, editors.appointmentEditor!),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _anchorSentence(position),
                    key: const Key('tom-annotation-anchor'),
                    style: theme.textTheme.labelSmall,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TomIconButton(
                  key: const Key('tom-annotation-jump'),
                  tomId: 'panel.jumpIconButton',
                  iconSize: 14,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.my_location),
                  onPressed: _anchors.resolves(widget.anchor)
                      ? () => _anchors.jumpTo(widget.anchor, position)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Comments ─────────────────────────────────────────────────────────────

  Widget _composer(ThemeData theme, TomAnnotationStore store) {
    final draft = _draft!;
    InputDecoration decoration(String hint) => InputDecoration(
      isDense: true,
      border: const OutlineInputBorder(),
      hintText: hint,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _anchorSentence(_draftPosition(draft)),
              key: const Key('tom-comment-draft-anchor'),
              style: theme.textTheme.labelSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextField(
            key: const Key('tom-comment-draft'),
            controller: _body,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            decoration: switch (draft.kind) {
              _DraftKind.comment => decoration(
                _texts.text('panel.commentField.hint'),
              ),
              _DraftKind.reply => decoration(
                _texts.text('panel.replyField.hint'),
              ),
              _DraftKind.edit => decoration(
                _texts.text('panel.editField.hint'),
              ),
            },
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (!_anchorLevelOnly)
                TomTextButton(
                  key: const Key('tom-annotation-quote'),
                  tomId: 'panel.quoteButton',
                  onPressed: _quote,
                ),
              const Spacer(),
              TomTextButton(
                key: const Key('tom-comment-cancel'),
                tomId: 'panel.cancelButton',
                onPressed: () => setState(_closeDraft),
              ),
              TomFilledButton(
                key: const Key('tom-comment-submit'),
                tomId: 'panel.saveButton',
                onPressed: () => _submitComment(store),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Puts the text the draft anchors on in front of it, as a quote.
  void _quote() {
    final draft = _draft;
    if (_anchorLevelOnly || draft == null) return;
    final position = _draftPosition(draft);
    final quoted = position == null
        ? _anchors.labelOf(widget.anchor)
        : _anchors.textAt(widget.anchor, position);
    if (quoted.isEmpty) return;
    final prefix = quoted.split('\n').map((line) => '> $line').join('\n');
    _body.text = _body.text.isEmpty ? '$prefix\n' : '$prefix\n${_body.text}';
    setState(() {});
  }

  Future<void> _submitComment(TomAnnotationStore store) async {
    final draft = _draft;
    final body = _body.text.trim();
    if (draft == null || body.isEmpty) return;
    final author = _author;
    final position = _draftPosition(draft);

    setState(_closeDraft);
    await _write(store, () async {
      switch (draft.kind) {
        case _DraftKind.edit:
          final existing = store
              .annotationsFor(widget.anchor)
              .comments
              .where((c) => c.id == draft.targetId)
              .firstOrNull;
          if (existing == null) return null;
          return TomCommentEdit.update(
            store,
            widget.anchor,
            existing.copyWith(body: body),
            editedAt: _now,
            editor: author,
            label: _texts.text('history.editCommentText.label'),
          );
        case _DraftKind.comment:
        case _DraftKind.reply:
          return TomCommentEdit.add(
            store,
            widget.anchor,
            TomComment(
              id: _uuid.v4(),
              created: _now,
              author: author,
              blockId: position,
              body: body,
              replyTo: draft.targetId,
            ),
            label: draft.kind == _DraftKind.reply
                ? _texts.text('history.replyText.label')
                : _texts.text('history.addCommentText.label'),
          );
      }
    });
  }

  List<Widget> _comments(
    ThemeData theme,
    TomAnnotationStore store,
    TomAnchorAnnotations bucket,
    bool Function(String position) resolves,
  ) {
    final all = TomComment.sorted(bucket.comments);
    if (all.isEmpty) return const [];
    final byId = {for (final c in all) c.id: c};

    // The root of a reply chain; a cycle or a missing parent ends the walk.
    String rootOf(TomComment c) {
      var current = c;
      final seen = <String>{current.id};
      while (current.replyTo != null) {
        final parent = byId[current.replyTo];
        if (parent == null || !seen.add(parent.id)) break;
        current = parent;
      }
      return current.id;
    }

    final roots = all.where((c) => rootOf(c) == c.id).toList();
    final repliesByRoot = <String, List<TomComment>>{};
    for (final c in all) {
      final root = rootOf(c);
      if (root != c.id) repliesByRoot.putIfAbsent(root, () => []).add(c);
    }
    final openRoots = roots.where((r) => !r.resolved).toList();
    final resolvedRoots = roots.where((r) => r.resolved).toList();
    final resolvedReplies = [
      for (final r in openRoots)
        ...?repliesByRoot[r.id]?.where((c) => c.resolved),
    ];
    final resolvedCount = all.where((c) => c.resolved).length;
    final openInResolved = [
      for (final r in resolvedRoots)
        ...?repliesByRoot[r.id]?.where((c) => !c.resolved),
    ].length;

    _CommentTile tile(TomComment c, {required bool isReply}) => _CommentTile(
      comment: c,
      isReply: isReply,
      openInResolvedThread:
          isReply && !c.resolved && (byId[rootOf(c)]?.resolved ?? false),
      orphanedAnchor: c.blockId != null && !resolves(c.blockId!),
      anchorExcerpt: c.blockId == null ? null : _excerpt(c.blockId!),
      readOnly: widget.readOnly,
      onJump: c.blockId == null || !resolves(c.blockId!)
          ? null
          : () => _anchors.jumpTo(widget.anchor, c.blockId),
      onEdit: c.resolved
          ? null
          : () => setState(() {
              _body.text = c.body;
              _draft = _Draft(_DraftKind.edit, targetId: c.id);
            }),
      onReply: isReply || c.resolved
          ? null
          : () => setState(() {
              _body.clear();
              _draft = _Draft(_DraftKind.reply, targetId: c.id);
            }),
      onResolve: () => _write(
        store,
        () => TomCommentEdit.update(
          store,
          widget.anchor,
          c.copyWith(resolved: !c.resolved),
          editedAt: _now,
          editor: _author,
          label: c.resolved
              ? _texts.text('history.reopenCommentText.label')
              : _texts.text('history.resolveCommentText.label'),
        ),
      ),
      onDelete: () => _write(
        store,
        () => TomCommentEdit.remove(
          store,
          widget.anchor,
          c.id,
          label: _texts.text('history.deleteCommentText.label'),
        ),
      ),
    );

    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: TomText(
          tomId: 'panel.commentsText',
          style: theme.textTheme.labelSmall,
        ),
      ),
      for (final root in openRoots) ...[
        tile(root, isReply: false),
        for (final reply in repliesByRoot[root.id] ?? const <TomComment>[])
          if (!reply.resolved) tile(reply, isReply: true),
      ],
      if (resolvedRoots.isNotEmpty || resolvedReplies.isNotEmpty)
        ExpansionTile(
          key: const Key('tom-resolved-comments'),
          initiallyExpanded: _showResolved,
          onExpansionChanged: (value) => _showResolved = value,
          tilePadding: EdgeInsets.zero,
          title: TomText(
            key: const Key('tom-resolved-comments-title'),
            tomId: 'panel.resolvedText',
            params: {'count': resolvedCount, 'open': openInResolved},
            style: theme.textTheme.labelSmall,
          ),
          children: [
            for (final root in resolvedRoots) ...[
              tile(root, isReply: false),
              for (final reply in repliesByRoot[root.id] ?? const <TomComment>[])
                tile(reply, isReply: true),
            ],
            for (final reply in resolvedReplies) tile(reply, isReply: false),
          ],
        ),
    ];
  }

  // ── Todos ────────────────────────────────────────────────────────────────

  Future<void> _addTodo(TomAnnotationStore store) => _write(
    store,
    () => TomTodoAnnotationEdit.add(
      store,
      widget.anchor,
      TomAnnotatedTodo(
        todo: TomItem(id: _uuid.v4(), headline: '')
          ..recordCreation(
            on: _now,
            author: TomIdentity.attributionOf(_author),
          ),
        envelope: TomAnnotationEnvelope(
          created: _now,
          author: _author,
          blockId: _selectedPosition,
        ),
      ),
      label: _texts.text('history.addTodoText.label'),
    ),
  );

  List<Widget> _todos(
    ThemeData theme,
    TomAnnotationStore store,
    TomAnchorAnnotations bucket,
    TomAnnotationEditorRegistry editors,
    bool Function(String position) resolves,
  ) {
    final todos = TomAnnotatedTodo.sorted(bucket.todos);
    if (todos.isEmpty) return const [];
    final builder = editors.todoBuilder;
    final subject = _anchors.subjectOf(widget.anchor);

    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: TomText(
          tomId: 'panel.todosText',
          style: theme.textTheme.labelSmall,
        ),
      ),
      for (final annotated in todos)
        Row(
          children: [
            if (annotated.envelope.blockId != null)
              resolves(annotated.envelope.blockId!)
                  ? _AnchorBadge(
                      id: annotated.id,
                      excerpt: _excerpt(annotated.envelope.blockId!),
                    )
                  : _OrphanBadge(id: annotated.id),
            Expanded(
              child: builder == null
                  ? (annotated.todo.headline.isEmpty
                        ? TomText(
                            tomId: 'panel.untitledItemText',
                            style: theme.textTheme.bodySmall,
                          )
                        : Text(
                            annotated.todo.headline,
                            style: theme.textTheme.bodySmall,
                          ))
                  : builder(
                      context,
                      TomAnnotationTodoContext(
                        todo: annotated.todo,
                        readOnly: widget.readOnly,
                        anchor: widget.anchor,
                        subject: subject,
                        author: TomIdentity.attributionOf(_author),
                        onChanged: (edited) => _write(
                          store,
                          () => TomTodoAnnotationEdit.update(
                            store,
                            widget.anchor,
                            annotated.withTodo(edited),
                            editedAt: _now,
                            editor: _author,
                            label: _texts.text('history.editTodoText.label'),
                          ),
                        ),
                      ),
                    ),
            ),
            TomIconButton(
              key: Key('tom-annotated-todo-delete-${annotated.id}'),
              tomId: 'panel.removeTodoIconButton',
              iconSize: 16,
              icon: const Icon(Icons.close),
              onPressed: widget.readOnly
                  ? null
                  : () => _write(
                      store,
                      () => TomTodoAnnotationEdit.remove(
                        store,
                        widget.anchor,
                        annotated.id,
                        label: _texts.text('history.removeTodoText.label'),
                      ),
                    ),
            ),
          ],
        ),
    ];
  }

  // ── Appointments ─────────────────────────────────────────────────────────

  Future<void> _addAppointment(
    TomAnnotationStore store,
    TomAnnotationAppointmentEditor edit,
  ) async {
    final clock = widget.host.clock;
    final now = clock.now().toUtc();
    final start = DateTime.utc(now.year, now.month, now.day, now.hour);
    final draft = CalendarAppointment(
      id: _uuid.v4(),
      title: '',
      start: start,
      end: start.add(const Duration(hours: 1)),
      createdIn: CalendarAppointment.encodeOffset(clock.frame.offsetAt(start)),
    );
    final result = await edit(context, draft);
    if (result == null) return;
    await _write(
      store,
      () => TomAppointmentAnnotationEdit.add(
        store,
        widget.anchor,
        result,
        label: _texts.text('history.addAppointmentText.label'),
      ),
    );
  }

  List<Widget> _appointments(
    ThemeData theme,
    TomAnnotationStore store,
    TomAnchorAnnotations bucket,
    TomAnnotationEditorRegistry editors,
  ) {
    final appointments = List.of(bucket.appointments)
      ..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.id.compareTo(b.id);
      });
    if (appointments.isEmpty) return const [];
    final edit = editors.appointmentEditor;

    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: TomText(
          tomId: 'panel.appointmentsText',
          style: theme.textTheme.labelSmall,
        ),
      ),
      for (final appointment in appointments)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: appointment.title.isEmpty
              ? TomText(
                  tomId: 'panel.untitledItemText',
                  style: theme.textTheme.bodySmall,
                )
              : Text(
                  appointment.title,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          subtitle: Text(
            calendarDescribeTimes(appointment, local: widget.host.clock.frame),
            style: theme.textTheme.labelSmall,
          ),
          onTap: widget.readOnly || edit == null
              ? null
              : () => _editAppointment(store, edit, appointment),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TomIconButton(
                key: Key('tom-appointment-edit-${appointment.id}'),
                tomId: 'panel.editAppointmentIconButton',
                iconSize: 16,
                icon: const Icon(Icons.edit_outlined),
                onPressed: widget.readOnly || edit == null
                    ? null
                    : () => _editAppointment(store, edit, appointment),
              ),
              TomIconButton(
                key: Key('tom-appointment-delete-${appointment.id}'),
                tomId: 'panel.removeAppointmentIconButton',
                iconSize: 16,
                icon: const Icon(Icons.close),
                onPressed: widget.readOnly
                    ? null
                    : () => _write(
                        store,
                        () => TomAppointmentAnnotationEdit.remove(
                          store,
                          widget.anchor,
                          appointment.id,
                          label: _texts.text(
                            'history.removeAppointmentText.label',
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
    ];
  }

  Future<void> _editAppointment(
    TomAnnotationStore store,
    TomAnnotationAppointmentEditor edit,
    CalendarAppointment appointment,
  ) async {
    final result = await edit(context, appointment.copy());
    if (result == null) return;
    await _write(
      store,
      () => TomAppointmentAnnotationEdit.update(
        store,
        widget.anchor,
        result,
        label: _texts.text('history.editAppointmentText.label'),
      ),
    );
  }
}

/// One comment: its author (and editor), its badges, its actions, its body.
class _CommentTile extends TomStatelessWidget {
  final TomComment comment;
  final bool isReply;

  /// An open reply inside a resolved thread: said, so it is not missed.
  final bool openInResolvedThread;
  final bool orphanedAnchor;
  final String? anchorExcerpt;
  final bool readOnly;
  final VoidCallback? onJump;
  final VoidCallback? onEdit;
  final VoidCallback? onReply;
  final VoidCallback onResolve;
  final VoidCallback onDelete;

  _CommentTile({
    required this.comment,
    required this.isReply,
    this.openInResolvedThread = false,
    required this.orphanedAnchor,
    this.anchorExcerpt,
    required this.readOnly,
    required this.onJump,
    required this.onEdit,
    required this.onReply,
    required this.onResolve,
    required this.onDelete,
  });

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final editedByOther =
        comment.editedBy != null && comment.editedBy != comment.author;
    return Padding(
      key: Key('tom-comment-${isReply ? 'reply-' : ''}${comment.id}'),
      padding: EdgeInsets.fromLTRB(isReply ? 16 : 0, 4, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (orphanedAnchor)
                _OrphanBadge(id: comment.id)
              else if (comment.blockId != null)
                InkWell(
                  onTap: onJump,
                  child: _AnchorBadge(id: comment.id, excerpt: anchorExcerpt),
                ),
              Expanded(
                child: editedByOther
                    ? TomText(
                        key: Key('tom-comment-author-${comment.id}'),
                        tomId: 'panel.editedByText',
                        params: {
                          'author': comment.author,
                          'editor': comment.editedBy,
                        },
                        style: theme.textTheme.labelSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Text(
                        comment.author,
                        key: Key('tom-comment-author-${comment.id}'),
                        style: theme.textTheme.labelSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              if (openInResolvedThread)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TomText(
                    key: Key('tom-comment-open-in-resolved-${comment.id}'),
                    tomId: 'panel.openText',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              if (!readOnly) ...[
                if (onReply != null)
                  TomIconButton(
                    key: Key('tom-comment-reply-to-${comment.id}'),
                    tomId: 'panel.replyIconButton',
                    iconSize: 14,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.reply),
                    onPressed: onReply,
                  ),
                if (onEdit != null)
                  TomIconButton(
                    key: Key('tom-comment-edit-${comment.id}'),
                    tomId: 'panel.editCommentIconButton',
                    iconSize: 14,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: onEdit,
                  ),
                comment.resolved
                    ? TomIconButton(
                        key: Key('tom-comment-resolve-${comment.id}'),
                        tomId: 'panel.reopenIconButton',
                        iconSize: 14,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.check_circle),
                        onPressed: onResolve,
                      )
                    : TomIconButton(
                        key: Key('tom-comment-resolve-${comment.id}'),
                        tomId: 'panel.resolveIconButton',
                        iconSize: 14,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.check_circle_outline),
                        onPressed: onResolve,
                      ),
                TomIconButton(
                  key: Key('tom-comment-delete-${comment.id}'),
                  tomId: 'panel.deleteCommentIconButton',
                  iconSize: 14,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close),
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
          Text(comment.body, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// The mark of an annotation anchored on a position that still resolves.
class _AnchorBadge extends TomStatelessWidget {
  final String id;
  final String? excerpt;

  _AnchorBadge({required this.id, required this.excerpt});

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts(TomScope.current);
    return Tooltip(
      key: Key('tom-anchor-position-$id'),
      message: excerpt == null
          ? texts.text('panel.anchoredNoTextText.label')
          : texts.text(
              'panel.anchoredExcerptText.label',
              params: {'excerpt': excerpt},
            ),
      child: Icon(
        Icons.link,
        size: 14,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

/// The mark of an annotation whose position no longer resolves. It is shown,
/// never removed: the place may come back through an undo or a merge.
class _OrphanBadge extends TomStatelessWidget {
  final String id;

  _OrphanBadge({required this.id});

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts(TomScope.current);
    return Tooltip(
      key: Key('tom-anchor-orphaned-$id'),
      message: texts.text('panel.orphanedText.label'),
      child: Icon(
        Icons.link_off,
        size: 14,
        color: Theme.of(context).colorScheme.tertiary,
      ),
    );
  }
}
