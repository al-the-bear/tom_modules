/// The reversal of one **human-authored** annotation write (D11 §3), in the
/// shape D2 §7 uses for a document edit.
///
/// ## Why this exists at all
///
/// A comment is not in the document, so a host's document mutation cannot describe one
/// and the document's recorder never sees it. Until this type existed that made
/// annotation authoring the one editing surface in the product with no way back
/// — and the failure was worse than an absent undo, because a gesture that
/// touches *both* a section body and an annotation (the D8 §7.2 board drop on a
/// pinned card) reversed only the half the document owned, which looks like the
/// undo worked.
///
/// ## Why it is not a document mutation
///
/// Both of D11's options were on the table (woneprpd21). A new mutation kind
/// that names a store is a D2 §2.3 spec change, and it puts a store reference
/// inside a type whose whole contract is "the document computes its own
/// inverses". A second recorder the shell has to drain in the right order is
/// two orderings to keep in step. So neither: this is a *second producer* into
/// the **one** `ForgeUndoManager` the document's stack already owns
/// (the host's undo stack records it beside its own entries). Interleaving is then correct by
/// construction — one manager, one order — and the D2 §7 contract is untouched.
///
/// ## The one rule
///
/// Every write carries **the content and its provenance together**. D11
/// §7.2 reconciles on the `updated` stamp, so restoring a
/// payload while leaving a newer `updated` behind would let an undone edit win
/// a later merge against the very value it was undone back to. That is why the
/// reversal stores the annotation *as it was* rather than the fields that
/// changed.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:meta/meta.dart';

import 'annotation.dart';
import 'comment.dart';
import 'annotation_store.dart';

/// One reversible annotation write.
///
/// [before] and [after] are the annotation on either side of the write, and
/// which of them is null says what the write was: a null [before] is a
/// creation, a null [after] a removal, and two non-null values an edit. Both
/// null is not constructible — there would be nothing to reverse.
sealed class TomAnnotationEdit {
  final TomAnnotationStore store;
  final String anchor;

  /// What the undo menu shows. Supplied by the caller, because "Resolve
  /// comment" and "Edit comment" are the same store call and a user reaching
  /// for undo is looking for the gesture, not the mechanism.
  ///
  /// A `String`, or a text reference of the host's (Webwork's `ForgeText`)
  /// that the history resolves when it shows the entry: this package is
  /// below every text-reference type, so it carries the host's as it is.
  final Object label;

  const TomAnnotationEdit({
    required this.store,
    required this.anchor,
    required this.label,
  });

  TomAnnotationKind get kind;

  /// The annotation's id, whichever side it survives on.
  String get annotationId;

  /// Applies the reversal and returns the way back.
  ///
  /// Returning the flip rather than mutating in place is what lets undo and
  /// redo be literally the same call, exactly as a host undo stack's
  /// `_Reversible` does for documents — one code path, so a redo of a redo
  /// cannot drift from the undo it mirrors.
  Future<TomAnnotationEdit> undo();
}

/// The shared algorithm: three store calls chosen by which side is null.
abstract base class _Edit<T extends Object> extends TomAnnotationEdit {
  final T? before;
  final T? after;

  _Edit({
    required super.store,
    required super.anchor,
    required super.label,
    required this.before,
    required this.after,
  }) : assert(
         before != null || after != null,
         'an edit with neither side is not a write',
       );

  @protected
  String idOf(T value);
  @protected
  Future<void> writeAdd(T value);
  @protected
  Future<void> writeUpdate(T value);
  @protected
  Future<void> writeRemove(String id);

  /// The same edit with its two sides swapped — the way back from [undo].
  @protected
  TomAnnotationEdit withSides(T? before, T? after);

  @override
  String get annotationId => idOf((before ?? after)!);

  @override
  Future<TomAnnotationEdit> undo() async {
    final b = before;
    final a = after;
    if (b == null) {
      await writeRemove(idOf(a!));
    } else if (a == null) {
      await writeAdd(b);
    } else {
      await writeUpdate(b);
    }
    return withSides(a, b);
  }
}

/// A comment written, edited, resolved or deleted from the §8.1 panel.
final class TomCommentEdit extends _Edit<TomComment> {
  TomCommentEdit({
    required super.store,
    required super.anchor,
    required super.label,
    required super.before,
    required super.after,
  });

  @override
  TomAnnotationKind get kind => TomAnnotationKind.comment;

  @override
  @protected
  String idOf(TomComment value) => value.id;

  @override
  @protected
  Future<void> writeAdd(TomComment v) => store.addComment(anchor, v);

  @override
  @protected
  Future<void> writeUpdate(TomComment v) => store.updateComment(anchor, v);

  @override
  @protected
  Future<void> writeRemove(String id) => store.removeComment(anchor, id);

  @override
  @protected
  TomAnnotationEdit withSides(TomComment? b, TomComment? a) => TomCommentEdit(
    store: store,
    anchor: anchor,
    label: label,
    before: b,
    after: a,
  );

  /// Writes [comment] and returns the reversal.
  static Future<TomCommentEdit> add(
    TomAnnotationStore store,
    String anchor,
    TomComment comment, {
    Object label = 'Add comment',
  }) async {
    await store.addComment(anchor, comment);
    return TomCommentEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: null,
      after: comment,
    );
  }

  /// Replaces the stored comment with [comment], or returns null when it is
  /// gone or unchanged.
  ///
  /// Null on "unchanged" is not tidiness. `updated` is what D11 §7.2
  /// reconciles on, so writing an identical comment would move this device
  /// ahead of a remote edit it never saw — a merge won by touching something
  /// and changing nothing — and would hand the user an undo entry for a write
  /// nobody made.
  ///
  /// Which is why [editedAt] and [editor] are stamped **here** and not by the
  /// caller. A caller that stamped first would hand over a comment that
  /// differs from the stored one in exactly the field the stamp just moved,
  /// and every re-submitted body would read as a change. The stamp is a
  /// consequence of having changed something, so it is applied after that has
  /// been established.
  ///
  /// The stamp records the editor in `editedBy` and keeps the comment's
  /// `author` (D11 §8.1 rule 7) — the same rule
  /// [TomTodoAnnotationEdit.update] applies to a todo's item, with the
  /// same handling of a missing [editor].
  static Future<TomCommentEdit?> update(
    TomAnnotationStore store,
    String anchor,
    TomComment comment, {
    Object label = 'Edit comment',
    DateTime? editedAt,
    String? editor,
  }) async {
    _checkStamp(editedAt, editor);
    final previous = _find(store, anchor, comment.id);
    if (previous == null || previous == comment) return null;
    final next = editedAt == null
        ? comment
        : comment.editedAt(editedAt, editor: editor);
    await store.updateComment(anchor, next);
    return TomCommentEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: next,
    );
  }

  /// Deletes the comment, or returns null when it is already gone.
  static Future<TomCommentEdit?> remove(
    TomAnnotationStore store,
    String anchor,
    String commentId, {
    Object label = 'Delete comment',
  }) async {
    final previous = _find(store, anchor, commentId);
    if (previous == null) return null;
    await store.removeComment(anchor, commentId);
    return TomCommentEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: null,
    );
  }

  static TomComment? _find(
    TomAnnotationStore store,
    String anchor,
    String id,
  ) => store
      .annotationsFor(anchor)
      .comments
      .where((c) => c.id == id)
      .firstOrNull;
}

/// An anchored todo written, edited or deleted from the §8.1 panel.
final class TomTodoAnnotationEdit extends _Edit<TomAnnotatedTodo> {
  TomTodoAnnotationEdit({
    required super.store,
    required super.anchor,
    required super.label,
    required super.before,
    required super.after,
  });

  @override
  TomAnnotationKind get kind => TomAnnotationKind.todo;

  @override
  @protected
  String idOf(TomAnnotatedTodo value) => value.id;

  @override
  @protected
  Future<void> writeAdd(TomAnnotatedTodo v) => store.addTodo(anchor, v);

  @override
  @protected
  Future<void> writeUpdate(TomAnnotatedTodo v) => store.updateTodo(anchor, v);

  @override
  @protected
  Future<void> writeRemove(String id) => store.removeTodo(anchor, id);

  @override
  @protected
  TomAnnotationEdit withSides(TomAnnotatedTodo? b, TomAnnotatedTodo? a) =>
      TomTodoAnnotationEdit(
        store: store,
        anchor: anchor,
        label: label,
        before: b,
        after: a,
      );

  static Future<TomTodoAnnotationEdit> add(
    TomAnnotationStore store,
    String anchor,
    TomAnnotatedTodo todo, {
    Object label = 'Add todo',
  }) async {
    await store.addTodo(anchor, todo);
    return TomTodoAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: null,
      after: todo,
    );
  }

  /// [editedAt] and [editor] stamp the item's `updated` and `edited_by`,
  /// and are applied **after** the unchanged check for the reason
  /// [TomCommentEdit.update] gives: a caller that stamped first would make
  /// every re-submitted title a change. The item's `author` and `created` are
  /// kept from the stored todo, whatever [todo] carries (D11 §8.1 rule 7). A null [editor] with an [editedAt] records the edit as
  /// unattributed (`editedBy` cleared) instead of crediting it to whoever
  /// edited last, which would be a wrong name rather than a missing one. An
  /// [editor] with no [editedAt] throws: it names an edit that is not
  /// stamped.
  static Future<TomTodoAnnotationEdit?> update(
    TomAnnotationStore store,
    String anchor,
    TomAnnotatedTodo todo, {
    Object label = 'Edit todo',
    DateTime? editedAt,
    String? editor,
  }) async {
    _checkStamp(editedAt, editor);
    final previous = _find(store, anchor, todo.id);
    if (previous == null || previous == todo) return null;
    final kept = previous.withItem(todo.item).anchoredAt(todo.blockId);
    final next = editedAt == null
        ? kept
        : kept.editedAt(editedAt, editor: editor);
    await store.updateTodo(anchor, next);
    return TomTodoAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: next,
    );
  }

  static Future<TomTodoAnnotationEdit?> remove(
    TomAnnotationStore store,
    String anchor,
    String todoId, {
    Object label = 'Delete todo',
  }) async {
    final previous = _find(store, anchor, todoId);
    if (previous == null) return null;
    await store.removeTodo(anchor, todoId);
    return TomTodoAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: null,
    );
  }

  static TomAnnotatedTodo? _find(
    TomAnnotationStore store,
    String anchor,
    String id,
  ) => store.annotationsFor(anchor).todos.where((t) => t.id == id).firstOrNull;
}

/// A sidecar appointment written, edited or deleted from the §8.1 panel.
final class TomAppointmentAnnotationEdit extends _Edit<CalendarAppointment> {
  TomAppointmentAnnotationEdit({
    required super.store,
    required super.anchor,
    required super.label,
    required super.before,
    required super.after,
  });

  @override
  TomAnnotationKind get kind => TomAnnotationKind.appointment;

  @override
  @protected
  String idOf(CalendarAppointment value) => value.id;

  @override
  @protected
  Future<void> writeAdd(CalendarAppointment v) =>
      store.addAppointment(anchor, v);

  @override
  @protected
  Future<void> writeUpdate(CalendarAppointment v) =>
      store.updateAppointment(anchor, v);

  @override
  @protected
  Future<void> writeRemove(String id) => store.removeAppointment(anchor, id);

  @override
  @protected
  TomAnnotationEdit withSides(CalendarAppointment? b, CalendarAppointment? a) =>
      TomAppointmentAnnotationEdit(
        store: store,
        anchor: anchor,
        label: label,
        before: b,
        after: a,
      );

  static Future<TomAppointmentAnnotationEdit> add(
    TomAnnotationStore store,
    String anchor,
    CalendarAppointment appointment, {
    Object label = 'Add appointment',
  }) async {
    await store.addAppointment(anchor, appointment);
    return TomAppointmentAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: null,
      after: appointment,
    );
  }

  static Future<TomAppointmentAnnotationEdit?> update(
    TomAnnotationStore store,
    String anchor,
    CalendarAppointment appointment, {
    Object label = 'Edit appointment',
  }) async {
    final previous = _find(store, anchor, appointment.id);
    if (previous == null || previous == appointment) return null;
    await store.updateAppointment(anchor, appointment);
    return TomAppointmentAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: appointment,
    );
  }

  static Future<TomAppointmentAnnotationEdit?> remove(
    TomAnnotationStore store,
    String anchor,
    String appointmentId, {
    Object label = 'Delete appointment',
  }) async {
    final previous = _find(store, anchor, appointmentId);
    if (previous == null) return null;
    await store.removeAppointment(anchor, appointmentId);
    return TomAppointmentAnnotationEdit(
      store: store,
      anchor: anchor,
      label: label,
      before: previous,
      after: null,
    );
  }

  static CalendarAppointment? _find(
    TomAnnotationStore store,
    String anchor,
    String id,
  ) => store
      .annotationsFor(anchor)
      .appointments
      .where((a) => a.id == id)
      .firstOrNull;
}

/// An editor names an edit, so it comes with the edit's time (D11 §8.1 rule
/// 7). A time with no editor is an unattributed edit and is allowed.
void _checkStamp(DateTime? editedAt, String? editor) {
  if (editor != null && editedAt == null) {
    throw ArgumentError(
      'An annotation editor ($editor) was given without the time of the '
      'edit',
    );
  }
}
