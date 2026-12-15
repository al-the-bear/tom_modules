/// What the checklist asks of its host: one edit per user act, typed.
///
/// The checklist keeps no model of the list. Each act becomes one
/// [TomChecklistEdit] — an insert, a new title, a status change, a reorder, a
/// removal or new details — carrying the history label it is recorded under
/// and [TomChecklistEdit.applyTo], which applies it to a list of items. A
/// host stores its list wherever it lives, so applying an edit and storing
/// the result is one write and one undo entry; a host that treats the kinds
/// differently switches over the sealed type.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_details.dart';

/// One edit of a checklist's items.
sealed class TomChecklistEdit {
  const TomChecklistEdit(this.label);

  /// The history label the edit is recorded under, in the reader's language.
  final String label;

  /// Applies the edit to [items] in place.
  void applyTo(List<TomItem> items);
}

/// [todos] inserted after the item [after]: at the top when [after] is
/// null, at the end when no item has that id.
final class TomChecklistInsert extends TomChecklistEdit {
  const TomChecklistInsert(super.label, {required this.todos, this.after});

  final List<TomItem> todos;
  final String? after;

  @override
  void applyTo(List<TomItem> items) {
    final at = after == null
        ? 0
        : switch (items.indexWhere((item) => item.id == after)) {
            < 0 => items.length,
            final i => i + 1,
          };
    items.insertAll(at, todos);
  }
}

/// The item [id] retitled [title].
final class TomChecklistRetitle extends TomChecklistEdit {
  const TomChecklistRetitle(
    super.label, {
    required this.id,
    required this.title,
  });

  final String id;
  final String title;

  @override
  void applyTo(List<TomItem> items) {
    for (final item in items) {
      if (item.id == id) item.headline = title;
    }
  }
}

/// The item [id] moved to [status] on [on], by [by] (D8 §2.1: completing
/// records who and when, reopening clears it).
final class TomChecklistStatusChange extends TomChecklistEdit {
  const TomChecklistStatusChange(
    super.label, {
    required this.id,
    required this.status,
    required this.on,
    this.by,
  });

  final String id;
  final TomTodoStatus status;
  final DateTime on;
  final String? by;

  @override
  void applyTo(List<TomItem> items) {
    for (final item in items) {
      if (item.id == id) item.changeStatus(status, on: on, by: by);
    }
  }
}

/// The item [id] moved to sit immediately before [before], or last when
/// [before] is null or names no item.
///
/// Expressed as ids rather than indices: the rows shown can be a subset of
/// the list (a collapsed done group), and two rows with the same title and
/// status are equal, so an index found again by equality could move the
/// wrong one.
final class TomChecklistReorder extends TomChecklistEdit {
  const TomChecklistReorder(super.label, {required this.id, this.before});

  final String id;
  final String? before;

  @override
  void applyTo(List<TomItem> items) {
    final from = items.indexWhere((item) => item.id == id);
    if (from < 0) return;
    final moved = items.removeAt(from);
    final to = before == null
        ? -1
        : items.indexWhere((item) => item.id == before);
    items.insert(to < 0 ? items.length : to, moved);
  }
}

/// The items [ids] removed: deleted, emptied, cut or moved out.
final class TomChecklistRemove extends TomChecklistEdit {
  const TomChecklistRemove(super.label, {required this.ids});

  final Set<String> ids;

  @override
  void applyTo(List<TomItem> items) =>
      items.removeWhere((item) => ids.contains(item.id));
}

/// The item [id]'s details replaced by [edited]'s, as the details editor
/// returned them — one edit however many fields changed.
final class TomChecklistDetails extends TomChecklistEdit {
  const TomChecklistDetails(
    super.label, {
    required this.id,
    required this.edited,
  });

  final String id;
  final TomItem edited;

  @override
  void applyTo(List<TomItem> items) {
    for (final item in items) {
      if (item.id == id) tomCopyTodoDetails(edited, item);
    }
  }
}
