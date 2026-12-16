/// A repeated todo's rule: when it comes back after it was done.
///
/// Stored as the todo's `repeat:` map (the workspace `todo.schema.json`
/// `repeat` definition). A repeated todo that is done does not become
/// `completed`: it goes to `waiting-for-repeat`, with `next_repeat` the
/// moment it is due again (computed by the VS Code extension's repeated-todo
/// controller, which also moves it back to `not-started` when that moment has
/// come). A `manual` rule has no moment: the todo waits until it is repeated
/// by hand.
///
/// This class is data: it reads, validates and writes the rule — as the
/// stored map, as an RFC 5545 `RRULE` ([toRRule], [fromRRule]) and as the
/// `key=value` pairs an iCalendar extension property carries ([toPairs],
/// [fromPairs]). It does not compute dates.
library;

/// The kinds of rule.
enum TomTodoRepeatRule {
  /// No moment: repeated by hand.
  manual('manual'),

  /// [TomTodoRepeat.every] [TomTodoRepeat.unit]s after the todo was done.
  after('after'),

  /// Every [TomTodoRepeat.every] days.
  daily('daily'),

  /// Every [TomTodoRepeat.every] weeks on [TomTodoRepeat.weekdays].
  weekly('weekly'),

  /// Every [TomTodoRepeat.every] months on a day of the month.
  monthly('monthly'),

  /// Every [TomTodoRepeat.every] years in [TomTodoRepeat.month] on a day of
  /// that month.
  yearly('yearly');

  const TomTodoRepeatRule(this.wire);

  final String wire;

  static TomTodoRepeatRule fromWire(String value) => values.firstWhere(
    (r) => r.wire == value,
    orElse: () => throw FormatException('Unknown repeat rule: "$value"'),
  );
}

/// The day of a month a `monthly` or `yearly` rule names — exactly one of:
/// [day] (1–31; a month without that day takes its last), [lastDay], the
/// [nth] [weekday] (1–5, or -1 for the last), or the first / last working day
/// ([workingDay], Monday to Friday).
class TomTodoRepeat {
  TomTodoRepeatRule rule;

  /// The interval: every N days / weeks / months / years. At least 1.
  int every;

  /// For `after`: `days`, `weeks`, `months` or `years`.
  String? unit;

  /// For `weekly`: `mon` … `sun`.
  List<String> weekdays;

  /// For `monthly` / `yearly`: a day of the month, 1–31.
  int? day;

  /// For `monthly` / `yearly`: the last day of the month.
  bool lastDay;

  /// For `monthly` / `yearly`: the nth (1–5, -1 = last) [weekday] of the month.
  int? nth;
  String? weekday;

  /// For `monthly` / `yearly`: `first` or `last` working day of the month.
  String? workingDay;

  /// For `yearly`: the month, 1–12.
  int? month;

  /// The time of day, `HH:MM`, local; absent: the start of the day.
  String? time;

  /// The last day a repetition may be due on, `yyyy-MM-dd`.
  String? until;

  /// The number of repetitions after which the todo is done for good.
  int? count;

  TomTodoRepeat({
    required this.rule,
    this.every = 1,
    this.unit,
    List<String> weekdays = const [],
    this.day,
    this.lastDay = false,
    this.nth,
    this.weekday,
    this.workingDay,
    this.month,
    this.time,
    this.until,
    this.count,
  }) : weekdays = List.of(weekdays) {
    check();
  }

  static const Set<String> weekdayNames = {
    'mon',
    'tue',
    'wed',
    'thu',
    'fri',
    'sat',
    'sun',
  };
  static const Set<String> units = {'days', 'weeks', 'months', 'years'};
  static final RegExp _timeRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
  static final RegExp _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// The fields a `repeat:` map may carry.
  static const Set<String> fields = {
    'rule',
    'every',
    'unit',
    'weekdays',
    'day',
    'nth',
    'weekday',
    'working_day',
    'month',
    'time',
    'until',
    'count',
  };

  /// Throws a [FormatException] when the rule is not one the schema allows.
  void check() {
    void fail(String why) => throw FormatException('Todo "repeat": $why');
    if (every < 1) fail('"every" must be 1 or more, not $every');
    if (time != null && !_timeRe.hasMatch(time!)) {
      fail('"time" must be HH:MM, not "$time"');
    }
    if (until != null && !_dateRe.hasMatch(until!)) {
      fail('"until" must be yyyy-MM-dd, not "$until"');
    }
    if (count != null && count! < 1) {
      fail('"count" must be 1 or more, not $count');
    }
    for (final w in weekdays) {
      if (!weekdayNames.contains(w)) fail('unknown weekday "$w"');
    }
    if (weekday != null && !weekdayNames.contains(weekday)) {
      fail('unknown weekday "$weekday"');
    }
    switch (rule) {
      case TomTodoRepeatRule.manual:
      case TomTodoRepeatRule.daily:
        break;
      case TomTodoRepeatRule.after:
        if (unit == null || !units.contains(unit)) {
          fail('"after" needs "unit": days, weeks, months or years');
        }
      case TomTodoRepeatRule.weekly:
        if (weekdays.isEmpty) fail('"weekly" needs "weekdays"');
      case TomTodoRepeatRule.monthly:
      case TomTodoRepeatRule.yearly:
        final ways = [
          day != null,
          lastDay,
          nth != null,
          workingDay != null,
        ].where((x) => x).length;
        if (ways != 1) {
          fail(
            '"${rule.wire}" needs exactly one of "day" (1–31 or last), "nth" with "weekday", "working_day"',
          );
        }
        if (day != null && (day! < 1 || day! > 31)) {
          fail('"day" must be 1–31 or last, not $day');
        }
        if (nth != null && (nth == 0 || nth! < -1 || nth! > 5)) {
          fail('"nth" must be 1–5 or last, not $nth');
        }
        if (nth != null && weekday == null) fail('"nth" needs "weekday"');
        if (workingDay != null &&
            workingDay != 'first' &&
            workingDay != 'last') {
          fail('"working_day" must be first or last');
        }
        if (rule == TomTodoRepeatRule.yearly &&
            (month == null || month! < 1 || month! > 12)) {
          fail('"yearly" needs "month" 1–12');
        }
    }
  }

  /// The stored form, fields in the schema's order, each only when set.
  Map<String, Object?> toMap() => {
    'rule': rule.wire,
    if (every != 1) 'every': every,
    if (unit != null) 'unit': unit,
    if (weekdays.isNotEmpty) 'weekdays': List.of(weekdays),
    if (lastDay) 'day': 'last' else if (day != null) 'day': day,
    if (nth != null) 'nth': nth == -1 ? 'last' : nth,
    if (weekday != null) 'weekday': weekday,
    if (workingDay != null) 'working_day': workingDay,
    if (month != null) 'month': month,
    if (time != null) 'time': time,
    if (until != null) 'until': until,
    if (count != null) 'count': count,
  };

  static int? _int(Object? v, String field) {
    if (v == null) return null;
    if (v is int) return v;
    throw FormatException(
      'Todo "repeat": "$field" must be a whole number, not "$v"',
    );
  }

  /// Reads a stored `repeat:` map; an unknown key or value is a format error.
  static TomTodoRepeat fromMap(Map<dynamic, dynamic> map) {
    for (final key in map.keys) {
      if (!fields.contains(key)) {
        throw FormatException('Todo "repeat": unknown field "$key"');
      }
    }
    final rule = map['rule'];
    if (rule is! String) {
      throw const FormatException('Todo "repeat" needs a "rule"');
    }
    final day = map['day'];
    final nth = map['nth'];
    final until = map['until'];
    return TomTodoRepeat(
      rule: TomTodoRepeatRule.fromWire(rule),
      every: _int(map['every'], 'every') ?? 1,
      unit: map['unit'] as String?,
      weekdays: [
        for (final w in (map['weekdays'] as List? ?? const [])) w.toString(),
      ],
      day: day == 'last' ? null : _int(day, 'day'),
      lastDay: day == 'last',
      nth: nth == 'last' ? -1 : _int(nth, 'nth'),
      weekday: map['weekday'] as String?,
      workingDay: map['working_day'] as String?,
      month: _int(map['month'], 'month'),
      time: map['time'] as String?,
      until: until?.toString(),
      count: _int(map['count'], 'count'),
    );
  }

  TomTodoRepeat copy() => fromMap(toMap());

  // ── iCalendar ─────────────────────────────────────────────────────────

  static const List<String> _rruleWeekdays = [
    'MO',
    'TU',
    'WE',
    'TH',
    'FR',
    'SA',
    'SU',
  ];
  static const List<String> _weekdayOrder = [
    'mon',
    'tue',
    'wed',
    'thu',
    'fri',
    'sat',
    'sun',
  ];
  static const String _workingDays = 'MO,TU,WE,TH,FR';

  /// The order [toRRule] writes the rule parts in, and the parts
  /// [fromRRule] reads.
  static const List<String> rrulePartOrder = [
    'FREQ',
    'INTERVAL',
    'COUNT',
    'UNTIL',
    'BYMONTH',
    'BYDAY',
    'BYMONTHDAY',
    'BYSETPOS',
  ];

  static String _rruleDay(String weekday) =>
      _rruleWeekdays[_weekdayOrder.indexOf(weekday)];

  /// The rule as an RFC 5545 `RRULE` value (without `RRULE:`), or null for
  /// `after` and `manual`, which repeat from when the todo was done and have
  /// no RRULE form (webwork D9 §6.3, amended by 03a_woneb12).
  ///
  /// `WKST=MO` is assumed and not written; `INTERVAL` is omitted at 1. A day
  /// 29–31 is `BYMONTHDAY=28,…,d;BYSETPOS=-1`, so a shorter month takes its
  /// last day; the last day is `BYMONTHDAY=-1`; a working day is
  /// `BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1` (or `-1`). `UNTIL` is a date, or that
  /// day's 23:59:59 as a floating date-time when the rule names a [time].
  /// The time itself is not part of the RRULE: it is the time of the task's
  /// `DTSTART` and `DUE`.
  String? toRRule() {
    if (rule == TomTodoRepeatRule.after || rule == TomTodoRepeatRule.manual) {
      return null;
    }
    final parts = <String, String>{
      'FREQ': rule.wire.toUpperCase(),
      if (every != 1) 'INTERVAL': '$every',
      if (count != null) 'COUNT': '$count',
      if (until != null)
        'UNTIL':
            '${until!.replaceAll('-', '')}${time == null ? '' : 'T235959'}',
    };
    switch (rule) {
      case TomTodoRepeatRule.weekly:
        final days = [
          for (final w in _weekdayOrder)
            if (weekdays.contains(w)) _rruleDay(w),
        ];
        parts['BYDAY'] = days.join(',');
      case TomTodoRepeatRule.monthly:
      case TomTodoRepeatRule.yearly:
        if (rule == TomTodoRepeatRule.yearly) parts['BYMONTH'] = '$month';
        if (lastDay) {
          parts['BYMONTHDAY'] = '-1';
        } else if (day != null && day! <= 28) {
          parts['BYMONTHDAY'] = '$day';
        } else if (day != null) {
          parts['BYMONTHDAY'] = [for (var d = 28; d <= day!; d++) d].join(',');
          parts['BYSETPOS'] = '-1';
        } else if (nth != null) {
          parts['BYDAY'] = '$nth${_rruleDay(weekday!)}';
        } else {
          parts['BYDAY'] = _workingDays;
          parts['BYSETPOS'] = workingDay == 'first' ? '1' : '-1';
        }
      default:
        break;
    }
    return [
      for (final name in rrulePartOrder)
        if (parts.containsKey(name)) '$name=${parts[name]}',
    ].join(';');
  }

  /// The rule an RRULE value states, or null when it is not one of the
  /// shapes [toRRule] writes. [time] (`HH:MM`) is the time of the task's
  /// `DTSTART`, which the RRULE does not carry.
  ///
  /// Read exactly: the parts in any order, `WKST=MO` allowed, `UNTIL` as a
  /// date or a date-time on that day; any other part or value is no rule
  /// of the schema's and gives null — the caller keeps the RRULE verbatim.
  static TomTodoRepeat? fromRRule(String rrule, {String? time}) {
    final parts = <String, String>{};
    for (final part in rrule.trim().split(';')) {
      if (part.isEmpty) continue;
      final eq = part.indexOf('=');
      if (eq < 1) return null;
      final name = part.substring(0, eq).toUpperCase();
      final value = part.substring(eq + 1).toUpperCase();
      if (parts.containsKey(name)) return null;
      parts[name] = value;
    }
    final wkst = parts.remove('WKST');
    if (wkst != null && wkst != 'MO') return null;
    if (parts.keys.any((k) => !rrulePartOrder.contains(k))) return null;
    final freq = parts['FREQ'];
    final rule = switch (freq) {
      'DAILY' => TomTodoRepeatRule.daily,
      'WEEKLY' => TomTodoRepeatRule.weekly,
      'MONTHLY' => TomTodoRepeatRule.monthly,
      'YEARLY' => TomTodoRepeatRule.yearly,
      _ => null,
    };
    if (rule == null) return null;
    int? number(String name) =>
        parts[name] == null ? null : int.tryParse(parts[name]!);
    final every = number('INTERVAL') ?? 1;
    final count = number('COUNT');
    if ((parts['INTERVAL'] != null && every < 1) ||
        (parts['COUNT'] != null && (count == null || count < 1))) {
      return null;
    }
    String? until;
    final rawUntil = parts['UNTIL'];
    if (rawUntil != null) {
      final m = RegExp(
        r'^(\d{4})(\d{2})(\d{2})(T\d{6}Z?)?$',
      ).firstMatch(rawUntil);
      if (m == null) return null;
      until = '${m.group(1)}-${m.group(2)}-${m.group(3)}';
    }
    final byDay = parts['BYDAY'];
    final byMonthDay = parts['BYMONTHDAY'];
    final bySetPos = parts['BYSETPOS'];
    final byMonth = number('BYMONTH');
    if (parts['BYMONTH'] != null && byMonth == null) return null;

    TomTodoRepeat? build({
      List<String> weekdays = const [],
      int? day,
      bool lastDay = false,
      int? nth,
      String? weekday,
      String? workingDay,
    }) {
      try {
        return TomTodoRepeat(
          rule: rule,
          every: every,
          weekdays: weekdays,
          day: day,
          lastDay: lastDay,
          nth: nth,
          weekday: weekday,
          workingDay: workingDay,
          month: byMonth,
          time: time,
          until: until,
          count: count,
        );
      } on FormatException {
        return null;
      }
    }

    String? weekdayOf(String code) {
      final i = _rruleWeekdays.indexOf(code);
      return i < 0 ? null : _weekdayOrder[i];
    }

    TomTodoRepeat? result;
    switch (rule) {
      case TomTodoRepeatRule.daily:
        if (byDay != null ||
            byMonthDay != null ||
            bySetPos != null ||
            byMonth != null) {
          return null;
        }
        result = build();
      case TomTodoRepeatRule.weekly:
        if (byDay == null ||
            byMonthDay != null ||
            bySetPos != null ||
            byMonth != null) {
          return null;
        }
        final days = [for (final code in byDay.split(',')) weekdayOf(code)];
        if (days.contains(null)) return null;
        result = build(
          weekdays: [
            for (final w in _weekdayOrder)
              if (days.contains(w)) w,
          ],
        );
      case TomTodoRepeatRule.monthly:
      case TomTodoRepeatRule.yearly:
        if ((rule == TomTodoRepeatRule.yearly) != (byMonth != null)) {
          return null;
        }
        if (byMonthDay != null && byDay == null) {
          final days = [for (final d in byMonthDay.split(',')) int.tryParse(d)];
          if (days.contains(null)) return null;
          if (bySetPos == null && days.length == 1 && days.single == -1) {
            result = build(lastDay: true);
          } else if (bySetPos == null &&
              days.length == 1 &&
              days.single! >= 1 &&
              days.single! <= 28) {
            result = build(day: days.single);
          } else if (bySetPos == '-1' && days.length >= 2) {
            final last = days.last!;
            final run = [for (var d = 28; d <= last; d++) d];
            if (last > 31 || days.length != run.length) return null;
            for (var i = 0; i < run.length; i++) {
              if (days[i] != run[i]) return null;
            }
            result = build(day: last);
          } else {
            return null;
          }
        } else if (byDay != null && byMonthDay == null) {
          if (byDay == _workingDays && (bySetPos == '1' || bySetPos == '-1')) {
            result = build(workingDay: bySetPos == '1' ? 'first' : 'last');
          } else if (bySetPos == null) {
            final m = RegExp(
              r'^(-1|[1-5])(MO|TU|WE|TH|FR|SA|SU)$',
            ).firstMatch(byDay);
            if (m == null) return null;
            result = build(
              nth: int.parse(m.group(1)!),
              weekday: weekdayOf(m.group(2)!),
            );
          } else {
            return null;
          }
        } else {
          return null;
        }
      case TomTodoRepeatRule.after:
      case TomTodoRepeatRule.manual:
        return null;
    }
    return result;
  }

  /// The rule as `key=value` pairs joined by `;`, the keys in the schema's
  /// order (`rule=after;every=2;unit=weeks`): the form an iCalendar extension
  /// property carries a rule in that has no RRULE (`X-WEBWORK-REPEAT`), or a
  /// reminder schedule (`X-WEBWORK-REMIND`). A list is comma-joined.
  String toPairs() => [
    for (final entry in toMap().entries)
      '${entry.key}=${entry.value is List ? (entry.value as List).join(',') : entry.value}',
  ].join(';');

  /// The rule [toPairs] wrote. Throws a [FormatException] for pairs that are
  /// not a rule the schema allows.
  static TomTodoRepeat fromPairs(String pairs) {
    final map = <String, Object?>{};
    for (final pair in pairs.trim().split(';')) {
      if (pair.isEmpty) continue;
      final eq = pair.indexOf('=');
      if (eq < 1) {
        throw FormatException('Todo "repeat": "$pair" is no key=value pair');
      }
      final key = pair.substring(0, eq);
      final value = pair.substring(eq + 1);
      map[key] = switch (key) {
        'weekdays' => value.isEmpty ? <String>[] : value.split(','),
        'every' || 'month' || 'count' => int.tryParse(value) ?? value,
        'day' ||
        'nth' => value == 'last' ? value : (int.tryParse(value) ?? value),
        _ => value,
      };
    }
    return fromMap(map);
  }

  /// A `next_repeat` moment: `yyyy-MM-ddTHH:MM` with `Z` or an offset.
  static final RegExp nextRepeatRe = RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?(?:Z|[+-]\d{2}:\d{2})$',
  );
}
