/// What dropping an item card into a condition column means.
///
/// A condition column cannot be pinned into; a drop there means "make this
/// item match". The planner derives what it can from the condition — a
/// `status` or `priority` facet naming exactly one value — checks the item as
/// it would then be against the whole condition, and refuses with a reason
/// when the item still would not match. It changes nothing itself: the host
/// applies the plan where the item is stored.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

import 'board.dart';
import 'board_source.dart';

/// Why a drop is refused. A UI words it from its own texts; the plan's
/// [BoardDropPlan.reason] is the English developer message for a log.
enum BoardDropRefusal {
  /// A manual column pins a card; it derives no change.
  manualColumn,

  /// The column's condition names nothing, so it shows no card.
  noCondition,

  /// The item would still not match the column's condition, and nothing more
  /// is derivable from it.
  stillNoMatch,
}

/// A drop's outcome: the changes to make, or the reason there are none.
class BoardDropPlan {
  final bool accepted;

  /// Why the drop is refused; null when accepted.
  final BoardDropRefusal? refusal;

  /// The refusal as an English developer message, for a log or an error;
  /// null when accepted. A UI words [refusal] instead.
  final String? reason;

  /// The status to set; null leaves it.
  final TomTodoStatus? status;

  /// The priority to set; null leaves it.
  final TomTodoPriority? priority;

  const BoardDropPlan.accept({this.status, this.priority})
    : accepted = true,
      refusal = null,
      reason = null;

  const BoardDropPlan.refuse(
    BoardDropRefusal this.refusal,
    String this.reason,
  ) : accepted = false,
      status = null,
      priority = null;

  /// Whether applying the plan changes [item].
  bool changes(TomItem item) =>
      (status != null && status != item.status) ||
      (priority != null && priority != item.priority);

  /// Applies the plan to [item] (an accepted plan only).
  void applyTo(TomItem item, {required DateTime on, String? by}) {
    if (!accepted) {
      throw StateError('Cannot apply a refused drop plan: $reason');
    }
    if (status != null) item.changeStatus(status!, on: on, by: by);
    if (priority != null) item.priority = priority;
  }
}

abstract final class BoardDrop {
  /// Plans dropping [item] of [record] into [column]; [today] resolves the
  /// condition's relative dates.
  static BoardDropPlan plan({
    required BoardColumn column,
    required TomItem item,
    required BoardRecord record,
    DateTime? today,
  }) {
    if (column.manual) {
      // A manual column pins; it derives no change. The caller pins instead.
      return const BoardDropPlan.refuse(
        BoardDropRefusal.manualColumn,
        'A manual column pins the card rather than editing it.',
      );
    }
    final condition = column.match!;
    if (condition.isEmpty) {
      // Such a column shows nothing, so accepting would move the card into a
      // column it then does not appear in.
      return BoardDropPlan.refuse(
        BoardDropRefusal.noCondition,
        '"${column.name}" has no condition yet, so it shows no cards; edit '
        'its condition from the column menu first.',
      );
    }
    final statuses = condition.values(BoardItemKeys.status);
    final priorities = condition.values(BoardItemKeys.priority);
    final status = statuses.length == 1
        ? TomTodoStatus.fromWire(statuses.single)
        : null;
    final priority = priorities.length == 1
        ? TomTodoPriority.fromWire(priorities.single)
        : null;

    final now = today ?? DateTime.now();
    final query = condition.lower(
      today: DateTime.utc(now.year, now.month, now.day),
    );
    // Evaluated against the item as it would be, without touching it.
    final candidate = item.copy()
      ..status = status ?? item.status
      ..priority = priority ?? item.priority;
    if (!query.matches(record.itemLookup(candidate))) {
      return BoardDropPlan.refuse(
        BoardDropRefusal.stillNoMatch,
        'This card cannot be moved into "${column.name}": the column\'s '
        'condition would still not match it, and no further change is '
        'derivable from the condition.',
      );
    }
    return BoardDropPlan.accept(status: status, priority: priority);
  }
}
