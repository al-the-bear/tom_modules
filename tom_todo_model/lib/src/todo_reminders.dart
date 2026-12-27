/// How items ring and repeat (D8 §11.2; the rules shared with the VS Code
/// extension, `quest_todos.md` § Reminders). Plain Dart, for every item
/// whatever its types.
///
/// An item rings through three fields, each on its own:
///
/// - **`due`** once on its day, at a default time the application passes in
///   (09:00 unless changed); `due_reminded` records that it rang.
/// - **`remind`**, a reminder schedule (the [TomTodoRepeat] forms but
///   `manual`): at each moment while the item is open. `next_remind` is the
///   next one, written before the ring so it rings once across devices;
///   `remind_count` counts the reminders sent. Missed moments ring once.
///   `count` and `until` end the schedule.
/// - **`reminders`**: each entry once — an `at` instant, or `before` a
///   duration before `due` at its `time` — not before its `snoozed_until`;
///   `acknowledged` records that it rang or was dismissed.
///
/// Completed, cancelled and `waiting-for-repeat` items ring nothing. What one
/// item has due at a check rings as one notification ([TomRing]).
///
/// **Repetition** ([tomComplete]): a repeated item that is done goes to
/// `waiting-for-repeat` with its `next_repeat` and one more `repeat_count`;
/// its `due` becomes that day (`due_reminded` removed), its `before` entries
/// follow it, its `at` entries move by the same step, every entry loses
/// `acknowledged` and `snoozed_until`, and its open subtasks are reopened;
/// `count` and `until` end the series as `completed`. When `next_repeat` is
/// reached it is open again ([tomReturnWhenDue]).
///
/// Times are the device's local time; a moment is written as
/// `yyyy-MM-ddTHH:MM` with its offset ([tomFormatMoment]).
library;

import 'item.dart';
import 'todo.dart';
import 'todo_repeat.dart';

/// The time a date-only `due` rings at unless the application says
/// otherwise.
const tomDefaultReminderTime = '09:00';

final _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// [value] when it is a valid `HH:MM`, else [tomDefaultReminderTime].
String tomReminderTime(String? value) {
  final v = (value ?? '').trim();
  return _hhmm.hasMatch(v) ? v : tomDefaultReminderTime;
}

String _pad(int n) => n.abs().toString().padLeft(2, '0');

/// [moment] as the todo fields write a moment: its local time to the minute
/// with the local offset (`2026-12-27T09:00+01:00`).
String tomFormatMoment(DateTime moment) {
  final local = moment.toLocal();
  final offset = local.timeZoneOffset.inMinutes;
  final sign = offset >= 0 ? '+' : '-';
  return '${local.year.toString().padLeft(4, '0')}-${_pad(local.month)}-'
      '${_pad(local.day)}T${_pad(local.hour)}:${_pad(local.minute)}'
      '$sign${_pad(offset.abs() ~/ 60)}:${_pad(offset.abs() % 60)}';
}

/// A moment the todo fields hold, as a local [DateTime]; null when it does
/// not read.
DateTime? tomParseMoment(String? text) {
  if (text == null || !TomTodoRepeat.nextRepeatRe.hasMatch(text.trim())) {
    return null;
  }
  return DateTime.tryParse(text.trim())?.toLocal();
}

/// An instant with its offset (`at`, `snoozed_until`, `acknowledged`), as a
/// local [DateTime]; null when it does not read.
DateTime? _instant(String? text) {
  final t = (text ?? '').trim();
  if (t.isEmpty) return null;
  if (!RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$',
  ).hasMatch(t)) {
    return null;
  }
  return DateTime.tryParse(t)?.toLocal();
}

/// [now] as `acknowledged` is written: a UTC timestamp to the second.
String tomAcknowledgedStamp(DateTime now) {
  final u = now.toUtc();
  return '${u.year.toString().padLeft(4, '0')}-${_pad(u.month)}-${_pad(u.day)}'
      'T${_pad(u.hour)}:${_pad(u.minute)}:${_pad(u.second)}Z';
}

/// Whether an item of [status] may ring at all.
bool tomRingsAtAll(TomTodoStatus status) =>
    status != TomTodoStatus.completed &&
    status != TomTodoStatus.cancelled &&
    status != TomTodoStatus.waitingForRepeat;

/// Whether [item] is overdue on [today] (a local date): its `due` has passed
/// and it is still open. An overdue item rang once and stays in Today.
bool tomIsOverdue(TomItem item, DateTime today) {
  final due = item.due;
  if (due == null || !tomRingsAtAll(item.status)) return false;
  final day = DateTime(today.year, today.month, today.day);
  return DateTime(due.year, due.month, due.day).isBefore(day);
}

DateTime _atTime(DateTime day, String? time) {
  final parts = (time ?? '00:00').split(':').map(int.parse).toList();
  return DateTime(day.year, day.month, day.day, parts[0], parts[1]);
}

/// The local moment a date-only `due` rings: that day at [time].
DateTime tomDueMoment(DateTime due, String time) =>
    _atTime(DateTime(due.year, due.month, due.day), tomReminderTime(time));

final _duration = RegExp(
  r'^P(?!$)(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?(?:T(?=\d)(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
);

DateTime? _minusDuration(DateTime date, String text) {
  final m = _duration.firstMatch(text);
  if (m == null) return null;
  int n(int i) => m.group(i) == null ? 0 : int.parse(m.group(i)!);
  var d = date;
  if (n(1) != 0 || n(2) != 0) {
    d = DateTime(
      d.year,
      d.month - 12 * n(1) - n(2),
      d.day,
      d.hour,
      d.minute,
      d.second,
    );
  }
  d = DateTime(
    d.year,
    d.month,
    d.day - 7 * n(3) - n(4),
    d.hour,
    d.minute,
    d.second,
  );
  return d.subtract(Duration(hours: n(5), minutes: n(6), seconds: n(7)));
}

/// When [entry] rings: its `at`, or `due` at its `time` (the start of the
/// day without one) less `before`; null when it names no moment (a `before`
/// without a `due`).
DateTime? tomReminderEntryMoment(TomItemReminder entry, DateTime? due) {
  if (entry.at != null) return _instant(entry.at);
  final before = entry.before;
  if (before == null || due == null) return null;
  final time = entry.time != null && _hhmm.hasMatch(entry.time!)
      ? entry.time
      : '00:00';
  return _minusDuration(
    _atTime(DateTime(due.year, due.month, due.day), time),
    before,
  );
}

int _daysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;

const _weekdayNames = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// The repetition rule's arithmetic.
extension TomTodoRepeatSchedule on TomTodoRepeat {
  /// The first moment the rule names after [doneAt]. [anchor] is what a
  /// calendar rule counts its intervals from (the moment last due, else the
  /// day the item was created); `after` counts from [doneAt]. Null for a
  /// manual rule.
  DateTime? nextAfter(DateTime doneAt, {DateTime? anchor}) {
    final from = anchor ?? doneAt;
    bool later(DateTime? d) => d != null && d.isAfter(doneAt);
    switch (rule) {
      case TomTodoRepeatRule.manual:
        return null;
      case TomTodoRepeatRule.after:
        final d = DateTime(doneAt.year, doneAt.month, doneAt.day);
        switch (unit) {
          case 'days':
            return _atTime(DateTime(d.year, d.month, d.day + every), time);
          case 'weeks':
            return _atTime(DateTime(d.year, d.month, d.day + 7 * every), time);
          case 'months' || 'years':
            final months = unit == 'months' ? every : 12 * every;
            final total = d.year * 12 + (d.month - 1) + months;
            final y = total ~/ 12;
            final m = total % 12 + 1;
            return _atTime(
              DateTime(y, m, doneAt.day.clamp(1, _daysInMonth(y, m))),
              time,
            );
        }
        return _atTime(d, time);
      case TomTodoRepeatRule.daily:
        final start = DateTime(from.year, from.month, from.day);
        for (var k = 0; k < 100000; k++) {
          final c = _atTime(
            DateTime(start.year, start.month, start.day + k * every),
            time,
          );
          if (later(c)) return c;
        }
        return null;
      case TomTodoRepeatRule.weekly:
        final days = [for (final w in weekdays) _weekdayNames.indexOf(w)]
          ..sort();
        final monday = DateTime(
          from.year,
          from.month,
          from.day - (from.weekday - 1),
        );
        for (var k = 0; k < 20000; k++) {
          for (final offset in days) {
            final c = _atTime(
              DateTime(
                monday.year,
                monday.month,
                monday.day + 7 * k * every + offset,
              ),
              time,
            );
            if (later(c)) return c;
          }
        }
        return null;
      case TomTodoRepeatRule.monthly || TomTodoRepeatRule.yearly:
        final step = rule == TomTodoRepeatRule.monthly ? every : 12 * every;
        final startMonth = rule == TomTodoRepeatRule.monthly
            ? from.month - 1
            : (month ?? 1) - 1;
        for (var k = 0; k < 5000; k++) {
          final total = from.year * 12 + startMonth + k * step;
          final day = _dayInMonth(total ~/ 12, total % 12 + 1);
          final c = day == null ? null : _atTime(day, time);
          if (later(c)) return c;
        }
        return null;
    }
  }

  DateTime? _dayInMonth(int y, int m) {
    final last = _daysInMonth(y, m);
    if (lastDay) return DateTime(y, m, last);
    if (day != null) return DateTime(y, m, day!.clamp(1, last));
    bool working(DateTime d) => d.weekday <= DateTime.friday;
    if (workingDay != null) {
      if (workingDay == 'first') {
        for (var d = 1; d <= last; d++) {
          if (working(DateTime(y, m, d))) return DateTime(y, m, d);
        }
      } else {
        for (var d = last; d >= 1; d--) {
          if (working(DateTime(y, m, d))) return DateTime(y, m, d);
        }
      }
      return null;
    }
    if (nth != null && weekday != null) {
      final target = _weekdayNames.indexOf(weekday!) + 1;
      if (nth == -1) {
        for (var d = last; d >= 1; d--) {
          if (DateTime(y, m, d).weekday == target) return DateTime(y, m, d);
        }
        return null;
      }
      var seen = 0;
      for (var d = 1; d <= last; d++) {
        if (DateTime(y, m, d).weekday == target && ++seen == nth) {
          return DateTime(y, m, d);
        }
      }
      return null;
    }
    return null;
  }

  /// The moment after [now] the rule names, counted from [anchor]; null when
  /// it falls after `until`.
  DateTime? _nextMoment(DateTime now, DateTime anchor) {
    final next = nextAfter(now, anchor: anchor);
    if (next == null) return null;
    if (until != null &&
        tomFormatMoment(next).substring(0, 10).compareTo(until!) > 0) {
      return null;
    }
    return next;
  }
}

/// The first `next_remind` of a reminder schedule set (or brought back by a
/// repetition) at [now]; null when it names none before its `until`, or its
/// `count` is reached by [sent] reminders.
String? tomFirstRemind(TomTodoRepeat rule, DateTime now, {int sent = 0}) {
  if (rule.rule == TomTodoRepeatRule.manual) return null;
  if (rule.count != null && sent >= rule.count!) return null;
  final next = rule._nextMoment(now, now);
  return next == null ? null : tomFormatMoment(next);
}

/// What one item has due at a check: one notification.
class TomRing {
  const TomRing({
    required this.due,
    required this.remind,
    required this.entries,
    required this.since,
  });

  /// Its `due` rings.
  final bool due;

  /// Its `remind` schedule rings.
  final bool remind;

  /// The indices of its `reminders` entries that ring.
  final List<int> entries;

  /// The earliest moment of the three: since when it rings.
  final DateTime since;

  bool get isEmpty => !due && !remind && entries.isEmpty;
}

/// What [item] has due at [now], or null when nothing rings. A date-only
/// `due` rings at [dueTime].
TomRing? tomRingAt(
  TomItem item,
  DateTime now, {
  String dueTime = tomDefaultReminderTime,
}) {
  if (!tomRingsAtAll(item.status)) return null;
  final moments = <DateTime>[];
  var due = false;
  final itemDue = item.due;
  if (itemDue != null && (item.workflow?.dueReminded ?? '').trim().isEmpty) {
    final at = tomDueMoment(itemDue, dueTime);
    if (!at.isAfter(now)) {
      due = true;
      moments.add(at);
    }
  }
  var remind = false;
  final rule = item.remind;
  final next = tomParseMoment(item.nextRemind);
  if (rule != null &&
      rule.rule != TomTodoRepeatRule.manual &&
      next != null &&
      !next.isAfter(now)) {
    remind = true;
    moments.add(next);
  }
  final entries = <int>[];
  for (var i = 0; i < item.reminders.length; i++) {
    final entry = item.reminders[i];
    if ((entry.acknowledged ?? '').trim().isNotEmpty) continue;
    final at = tomReminderEntryMoment(entry, itemDue);
    if (at == null || at.isAfter(now)) continue;
    final snoozed = _instant(entry.snoozedUntil);
    if (snoozed != null && snoozed.isAfter(now)) continue;
    entries.add(i);
    moments.add(snoozed ?? at);
  }
  if (!due && !remind && entries.isEmpty) return null;
  moments.sort();
  return TomRing(
    due: due,
    remind: remind,
    entries: entries,
    since: moments.first,
  );
}

/// The moments after [now] at which [item] will ring, earliest first.
List<DateTime> tomUpcomingRings(
  TomItem item,
  DateTime now, {
  String dueTime = tomDefaultReminderTime,
}) {
  if (!tomRingsAtAll(item.status)) return const [];
  final out = <DateTime>[];
  final itemDue = item.due;
  if (itemDue != null && (item.workflow?.dueReminded ?? '').trim().isEmpty) {
    final at = tomDueMoment(itemDue, dueTime);
    if (at.isAfter(now)) out.add(at);
  }
  final next = tomParseMoment(item.nextRemind);
  if (item.remind != null && next != null && next.isAfter(now)) out.add(next);
  for (final entry in item.reminders) {
    if ((entry.acknowledged ?? '').trim().isNotEmpty) continue;
    final at = tomReminderEntryMoment(entry, itemDue);
    if (at == null) continue;
    final snoozed = _instant(entry.snoozedUntil);
    final moment = snoozed != null && snoozed.isAfter(at) ? snoozed : at;
    if (moment.isAfter(now)) out.add(moment);
  }
  return out..sort();
}

/// The [limit] nearest moments after [now] across [items] (key, item), each
/// with its key, earliest first — what a platform that schedules a bounded
/// number of local notifications (iOS: 64) is given.
List<(K, DateTime)> tomNearestRings<K>(
  Iterable<(K, TomItem)> items,
  DateTime now, {
  int limit = 64,
  String dueTime = tomDefaultReminderTime,
}) {
  final all = <(K, DateTime)>[
    for (final (key, item) in items)
      for (final moment in tomUpcomingRings(item, now, dueTime: dueTime))
        (key, moment),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return all.take(limit).toList();
}

TomItemReminder _entry(
  TomItemReminder e, {
  String? at,
  Object? snoozedUntil = _keep,
  Object? acknowledged = _keep,
}) => TomItemReminder(
  at: at ?? e.at,
  before: e.before,
  time: e.time,
  snoozedUntil: identical(snoozedUntil, _keep)
      ? e.snoozedUntil
      : snoozedUntil as String?,
  acknowledged: identical(acknowledged, _keep)
      ? e.acknowledged
      : acknowledged as String?,
);

const Object _keep = Object();

/// Records that [ring] rang at [now]: `due_reminded` for the due date,
/// `acknowledged` on the entries that rang, and the schedule advanced — one
/// more `remind_count` and the next moment after [now] (missed moments ring
/// as this one; a calendar rule keeps its schedule, `after` counts from
/// [now]; `next_remind` goes once the rule has ended). Written before the
/// notification goes out, so it rings once across devices.
void tomRecordRing(TomItem item, TomRing ring, DateTime now) {
  if (ring.due) {
    (item.workflow ??= TomItemWorkflow()).dueReminded = tomFormatMoment(now);
  }
  if (ring.entries.isNotEmpty) {
    final stamp = tomAcknowledgedStamp(now);
    item.reminders = [
      for (var i = 0; i < item.reminders.length; i++)
        ring.entries.contains(i)
            ? _entry(item.reminders[i], acknowledged: stamp)
            : item.reminders[i],
    ];
  }
  if (ring.remind) {
    final sent = (item.remindCount ?? 0) + 1;
    item.remindCount = sent;
    final rule = item.remind;
    if (rule == null ||
        rule.rule == TomTodoRepeatRule.manual ||
        (rule.count != null && sent >= rule.count!)) {
      item.nextRemind = null;
      return;
    }
    final anchor = rule.rule == TomTodoRepeatRule.after
        ? now
        : (tomParseMoment(item.nextRemind) ?? now);
    final next = rule._nextMoment(now, anchor);
    item.nextRemind = next == null ? null : tomFormatMoment(next);
  }
}

/// **Dismiss**: [ring] is acknowledged without snoozing — the same record
/// as a ring, so the item rings again only by its next moment.
void tomDismiss(TomItem item, TomRing ring, DateTime now) =>
    tomRecordRing(item, ring, now);

/// The moment a snooze [step] names at [now]: `5m`, `1h`, `tomorrow` (at
/// [defaultTime]), an `HH:MM` (today, else tomorrow) or a local
/// `yyyy-MM-dd HH:MM`; null when it does not read or is not later than
/// [now].
DateTime? tomSnoozeMoment(
  String step,
  DateTime now, {
  String defaultTime = tomDefaultReminderTime,
}) {
  final text = step.trim();
  if (text == '5m') return now.add(const Duration(minutes: 5));
  if (text == '1h') return now.add(const Duration(hours: 1));
  if (text == 'tomorrow') {
    final t = tomReminderTime(defaultTime).split(':').map(int.parse).toList();
    return DateTime(now.year, now.month, now.day + 1, t[0], t[1]);
  }
  final time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(text);
  if (time != null) {
    final h = int.parse(time.group(1)!);
    final m = int.parse(time.group(2)!);
    final today = DateTime(now.year, now.month, now.day, h, m);
    return today.isAfter(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1, h, m);
  }
  final local = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[ T]([01]\d|2[0-3]):([0-5]\d)$',
  ).firstMatch(text);
  DateTime? moment;
  if (local != null) {
    int g(int i) => int.parse(local.group(i)!);
    moment = DateTime(g(1), g(2), g(3), g(4), g(5));
  } else if (TomTodoRepeat.nextRepeatRe.hasMatch(text)) {
    moment = DateTime.tryParse(text)?.toLocal();
  }
  if (moment == null || !moment.isAfter(now)) return null;
  return moment;
}

/// **Snooze** [ring] until [until]: the entries that rang get
/// `snoozed_until` and lose `acknowledged`; the schedule's `next_remind`
/// becomes [until]; the due date, which rings once, gets a one-shot `{at}`
/// entry at [until].
void tomSnooze(TomItem item, TomRing ring, DateTime until) {
  final moment = tomFormatMoment(until);
  item.reminders = [
    for (var i = 0; i < item.reminders.length; i++)
      ring.entries.contains(i)
          ? _entry(item.reminders[i], snoozedUntil: moment, acknowledged: null)
          : item.reminders[i],
    if (ring.due) TomItemReminder(at: moment),
  ];
  if (ring.remind) item.nextRemind = moment;
}

/// What [tomComplete] did.
class TomCompletion {
  const TomCompletion({required this.repeated, this.reopened = const []});

  /// The item waits for its next repetition (`waiting-for-repeat`) rather
  /// than being completed for good.
  final bool repeated;

  /// The ids of the subtasks it reopened (its inline children).
  final List<String> reopened;
}

DateTime _midnight(DateTime d) => DateTime(d.year, d.month, d.day);

/// Moves [item]'s due date and reminders with a repetition to [next]: a
/// `due` becomes that day (losing `due_reminded`, its `before` entries
/// following by their definition), its `at` entries move forward by the
/// same step — the days between the old `due` and the new one, else the
/// time between [lastScheduled] and [next] — and every entry loses
/// `acknowledged` and `snoozed_until`. The step is calendar days plus
/// wall-clock minutes, so a reminder keeps its local time across a
/// daylight-saving change.
void tomMoveWithRepeat(TomItem item, DateTime next, DateTime? lastScheduled) {
  final oldDue = item.due;
  var days = 0;
  var minutes = 0;
  var moveAt = false;
  if (oldDue != null) {
    days = _midnight(next)
        .difference(DateTime(oldDue.year, oldDue.month, oldDue.day))
        .inHours
        .div24();
    moveAt = true;
    item.due = DateTime.utc(next.year, next.month, next.day);
    item.workflow?.dueReminded = null;
  } else if (lastScheduled != null) {
    days = _midnight(next).difference(_midnight(lastScheduled)).inHours.div24();
    minutes =
        (next.hour * 60 + next.minute) -
        (lastScheduled.hour * 60 + lastScheduled.minute);
    moveAt = true;
  }
  item.reminders = [
    for (final e in item.reminders)
      () {
        final cleared = _entry(e, snoozedUntil: null, acknowledged: null);
        final moment = _instant(cleared.at);
        if (!moveAt || moment == null) return cleared;
        final moved = DateTime(
          moment.year,
          moment.month,
          moment.day + days,
          moment.hour,
          moment.minute + minutes,
        );
        return _entry(cleared, at: tomFormatMoment(moved));
      }(),
  ];
}

extension on int {
  /// Hours as whole days, rounded (a daylight-saving day is 23 or 25 hours).
  int div24() => (this / 24).round();
}

/// The open subtasks of [item]: its inline children not done.
List<TomItem> tomOpenSubtasks(TomItem item) => [
  for (final child in item.container?.children ?? const <TomItemChild>[])
    if (child is TomItemInline &&
        child.item.status != TomTodoStatus.completed &&
        child.item.status != TomTodoStatus.cancelled)
      child.item,
];

/// **Complete** [item] at [now] ([by] records the completer): a repeated
/// item goes to `waiting-for-repeat` with its next moment, one more
/// `repeat_count`, its due date and reminders moved ([tomMoveWithRepeat])
/// and its subtasks reopened; a manual rule waits to be repeated by hand;
/// a rule whose `count` or `until` has ended completes it for good, as an
/// item without a rule. With [completeSubtasks] the open subtasks are
/// completed too (the user said so when asked, D8 §11.2).
TomCompletion tomComplete(
  TomItem item,
  DateTime now, {
  String? by,
  bool completeSubtasks = false,
}) {
  if (completeSubtasks) {
    for (final sub in tomOpenSubtasks(item)) {
      sub.changeStatus(TomTodoStatus.completed, on: now, by: by);
    }
  }
  final repeat = item.repeat;
  if (repeat != null) {
    final done = (item.repeatCount ?? 0) + 1;
    final ended = repeat.count != null && done >= repeat.count!;
    final lastDue = tomParseMoment(item.nextRepeat);
    final created = item.created;
    final anchor =
        lastDue ??
        (created == null
            ? null
            : DateTime(created.year, created.month, created.day));
    final next = ended ? null : repeat.nextAfter(now, anchor: anchor ?? now);
    final pastUntil =
        next != null &&
        repeat.until != null &&
        tomFormatMoment(next).substring(0, 10).compareTo(repeat.until!) > 0;
    if (!ended && !pastUntil) {
      item.changeStatus(TomTodoStatus.waitingForRepeat, on: now, by: by);
      item.repeatCount = done;
      item.nextRepeat = next == null ? null : tomFormatMoment(next);
      if (next != null) {
        final lastScheduled =
            lastDue ??
            (created == null
                ? null
                : DateTime(
                    created.year,
                    created.month,
                    created.day,
                    next.hour,
                    next.minute,
                  ));
        tomMoveWithRepeat(item, next, lastScheduled);
      }
      final reopened = <String>[];
      for (final child in item.container?.children ?? const <TomItemChild>[]) {
        if (child is TomItemInline &&
            child.item.status == TomTodoStatus.completed) {
          child.item.changeStatus(TomTodoStatus.notStarted, on: now);
          reopened.add(child.item.id);
        }
      }
      return TomCompletion(repeated: true, reopened: reopened);
    }
  }
  item.changeStatus(TomTodoStatus.completed, on: now, by: by);
  return const TomCompletion(repeated: false);
}

/// A `waiting-for-repeat` [item] whose `next_repeat` has come by [now] is
/// open again (`not-started`), its reminder schedule starting again from
/// [now]. Answers whether it was released. A manual rule never is: it is
/// repeated by hand ([tomRepeatByHand]).
bool tomReturnWhenDue(TomItem item, DateTime now) {
  if (item.status != TomTodoStatus.waitingForRepeat) return false;
  final next = tomParseMoment(item.nextRepeat);
  if (next == null || next.isAfter(now)) return false;
  item.changeStatus(TomTodoStatus.notStarted, on: now);
  final rule = item.remind;
  if (rule != null) {
    item.nextRemind = tomFirstRemind(rule, now, sent: item.remindCount ?? 0);
  }
  return true;
}

/// A manual repeated [item] repeated by hand at [now]: open again, its due
/// date (when it has one) moved to today with its reminders.
void tomRepeatByHand(TomItem item, DateTime now) {
  tomMoveWithRepeat(item, now, null);
  item.changeStatus(TomTodoStatus.notStarted, on: now);
}

/// A workspace group todo's own rule (`status: group` with `comprised_of`):
/// it completes itself once every member is done. Answers whether [group]
/// changed.
bool tomSettleGroup(TomItem group, Iterable<TomItem> members, DateTime now) {
  if (!group.isGroup) return false;
  final list = members.toList();
  if (list.isEmpty) return false;
  final allDone = list.every(
    (m) =>
        m.status == TomTodoStatus.completed ||
        m.status == TomTodoStatus.cancelled,
  );
  if (!allDone) return false;
  group.changeStatus(TomTodoStatus.completed, on: now);
  return true;
}
