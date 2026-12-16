/// A task as iCalendar carries it — a `VTODO`.
library;

/// The RFC 5545 `STATUS` of a `VTODO`.
enum CalendarTaskStatus {
  /// `NEEDS-ACTION`: work has not started.
  needsAction('NEEDS-ACTION'),

  /// `IN-PROCESS`.
  inProcess('IN-PROCESS'),

  /// `COMPLETED`.
  completed('COMPLETED'),

  /// `CANCELLED`.
  cancelled('CANCELLED');

  const CalendarTaskStatus(this.wire);

  /// The value as RFC 5545 writes it.
  final String wire;

  /// The status [wire] names, or null for one RFC 5545 does not define.
  static CalendarTaskStatus? fromWire(String wire) {
    for (final status in values) {
      if (status.wire == wire.toUpperCase()) return status;
    }
    return null;
  }
}

/// One alarm of a task — a `VALARM` (RFC 5545 §3.6.6, RFC 9074): when it
/// rings, exactly one of [beforeEnd] (relative to `DUE`), [afterStart]
/// (relative to `DTSTART`) and [at] (an instant).
///
/// A value: two alarms are equal when every field is.
final class CalendarTaskAlarm {
  /// An alarm.
  CalendarTaskAlarm({
    this.uid,
    this.beforeEnd,
    this.afterStart,
    DateTime? at,
    this.atText,
    DateTime? acknowledged,
    DateTime? snoozedUntil,
  }) : at = at?.toUtc(),
       acknowledged = acknowledged?.toUtc(),
       snoozedUntil = snoozedUntil?.toUtc() {
    final ways = [beforeEnd, afterStart, at].where((w) => w != null).length;
    if (ways != 1) {
      throw ArgumentError(
        'an alarm rings by exactly one of beforeEnd, afterStart and at',
      );
    }
  }

  /// The alarm's `UID` (RFC 9074); the codec mints `<task>-alarm-<n>` when
  /// absent.
  final String? uid;

  /// `TRIGGER;RELATED=END`: the offset from the task's due moment, negative
  /// before it.
  final Duration? beforeEnd;

  /// `TRIGGER` relative to `DTSTART` (RFC 5545's default relation).
  final Duration? afterStart;

  /// `TRIGGER;VALUE=DATE-TIME`: the instant, UTC.
  final DateTime? at;

  /// The instant [at] as its producer wrote it, with its offset — carried as
  /// the alarm's `<prefix>-AT` so the producer's own import restores it.
  final String? atText;

  /// RFC 9074 `ACKNOWLEDGED`: when the alarm was dismissed, UTC.
  final DateTime? acknowledged;

  /// RFC 9074 snooze: when the alarm rings again — written as a second
  /// `VALARM` with `RELATED-TO;RELTYPE=SNOOZE` naming this one's `UID`.
  final DateTime? snoozedUntil;

  /// A copy with [uid] set.
  CalendarTaskAlarm withUid(String uid) => CalendarTaskAlarm(
    uid: uid,
    beforeEnd: beforeEnd,
    afterStart: afterStart,
    at: at,
    atText: atText,
    acknowledged: acknowledged,
    snoozedUntil: snoozedUntil,
  );

  @override
  bool operator ==(Object other) =>
      other is CalendarTaskAlarm &&
      other.uid == uid &&
      other.beforeEnd == beforeEnd &&
      other.afterStart == afterStart &&
      other.at == at &&
      other.atText == atText &&
      other.acknowledged == acknowledged &&
      other.snoozedUntil == snoozedUntil;

  @override
  int get hashCode => Object.hash(
    uid,
    beforeEnd,
    afterStart,
    at,
    atText,
    acknowledged,
    snoozedUntil,
  );

  @override
  String toString() =>
      'CalendarTaskAlarm(${beforeEnd ?? afterStart ?? at}${uid == null ? '' : ' $uid'})';
}

/// One task: the fields a `VTODO` carries, plus the producer's own facets the
/// codec writes as extension properties.
///
/// A value: two tasks are equal when every field is.
final class CalendarTask {
  /// The `UID`.
  final String id;

  /// The `SUMMARY`.
  final String title;

  final String? description;

  final CalendarTaskStatus status;

  /// The RFC 5545 §3.8.1.9 priority: 1 (highest) to 9 (lowest), or null for
  /// "undefined" (0 on the wire).
  final int? priority;

  /// The due **date**, as UTC midnight; [dueTime] is its time, when it has
  /// one.
  final DateTime? due;

  /// The due time, `HH:MM`, a **floating** wall clock — the time wherever the
  /// reader is (RFC 5545 §3.3.5 form 1); null for a date-only due. With a
  /// [recurrence] it is also the time of `DTSTART`.
  final String? dueTime;

  /// The day the task may be begun (`DTSTART;VALUE=DATE`), as UTC midnight.
  /// With a [recurrence] `DTSTART` is the series' first occurrence (the due
  /// moment), and this day travels as `<prefix>-START`.
  final DateTime? start;

  /// The `RRULE` value, verbatim; the series starts at the due moment.
  final String? recurrence;

  /// How many times a repeated task has been done (`<prefix>-REPEAT-COUNT`).
  /// The written `COUNT` is reduced by it — the series moved forward, as
  /// task programs advance a repeating task — and the producer's import adds
  /// it back.
  final int? repeatCount;

  /// The producer's rule for a repetition an RRULE cannot state, verbatim
  /// (`<prefix>-REPEAT`).
  final String? repeat;

  /// The producer's reminder schedule, verbatim (`<prefix>-REMIND`).
  final String? remind;

  /// Flagged (`<prefix>-FLAG:TRUE`).
  final bool flagged;

  /// The alarms, in order — one `VALARM` each (and one more per snooze).
  final List<CalendarTaskAlarm> alarms;

  /// How long the task is expected to take, as the producer writes it.
  final String? estimate;

  final List<String> tags;

  /// The ids of the tasks this one waits for.
  final List<String> dependencies;

  /// The producer's other facets — anything RFC 5545 has no property for —
  /// carried as one JSON object so an export of its own tasks stays lossless.
  /// The codec does not look inside.
  final Map<String, Object?>? fields;

  CalendarTask({
    required this.id,
    required this.title,
    this.description,
    this.status = CalendarTaskStatus.needsAction,
    this.priority,
    DateTime? due,
    this.dueTime,
    DateTime? start,
    this.recurrence,
    this.repeatCount,
    this.repeat,
    this.remind,
    this.flagged = false,
    List<CalendarTaskAlarm> alarms = const [],
    this.estimate,
    List<String> tags = const [],
    List<String> dependencies = const [],
    this.fields,
  }) : due = due == null ? null : DateTime.utc(due.year, due.month, due.day),
       start = start == null
           ? null
           : DateTime.utc(start.year, start.month, start.day),
       alarms = List.unmodifiable(alarms),
       tags = List.unmodifiable(tags),
       dependencies = List.unmodifiable(dependencies) {
    final p = priority;
    if (p != null && (p < 1 || p > 9)) {
      throw ArgumentError.value(p, 'priority', 'is 1 to 9, or null');
    }
    final t = dueTime;
    if (t != null && !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(t)) {
      throw ArgumentError.value(t, 'dueTime', 'is HH:MM');
    }
    if (t != null && due == null) {
      throw ArgumentError.value(t, 'dueTime', 'needs a due date');
    }
    final n = repeatCount;
    if (n != null && n < 0) {
      throw ArgumentError.value(n, 'repeatCount', 'is 0 or more');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CalendarTask &&
      other.id == id &&
      other.title == title &&
      other.description == description &&
      other.status == status &&
      other.priority == priority &&
      other.due == due &&
      other.dueTime == dueTime &&
      other.start == start &&
      other.recurrence == recurrence &&
      other.repeatCount == repeatCount &&
      other.repeat == repeat &&
      other.remind == remind &&
      other.flagged == flagged &&
      _sameAlarms(other.alarms, alarms) &&
      other.estimate == estimate &&
      _sameList(other.tags, tags) &&
      _sameList(other.dependencies, dependencies) &&
      _sameJson(other.fields, fields);

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    status,
    priority,
    due,
    dueTime,
    start,
    recurrence,
    repeatCount,
    repeat,
    remind,
    flagged,
    Object.hashAll(alarms),
    estimate,
    Object.hashAll(tags),
    Object.hashAll(dependencies),
  );

  @override
  String toString() => 'CalendarTask($id "$title" ${status.wire})';

  static bool _sameAlarms(
    List<CalendarTaskAlarm> a,
    List<CalendarTaskAlarm> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameJson(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_sameJson(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameJson(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
