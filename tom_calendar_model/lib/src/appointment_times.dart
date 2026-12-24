/// How an appointment's time is said.
///
/// One sentence-maker for every surface. A time is always given in **UTC**,
/// which is what is stored and is the same for every reader; beside it the
/// wall clock of the place the appointment was **created in**, when that was
/// recorded; and, on a screen, the wall clock of the **device** reading it.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

import 'appointment.dart';
import 'calendar_model_texts.dart';
import 'calendar_editing.dart';
import 'recurrence.dart';

/// The times of [appointment], in every frame that says something new.
///
/// [local] is the device's frame and is given only by a surface that has a
/// device — an editor, a panel. An export gives none, so what it writes is
/// the same on every machine.
///
/// A frame is left out when it would repeat one already shown: a device at
/// UTC adds nothing to UTC, and a device in the zone the appointment was
/// created in is one frame, not two.
///
/// An all-day appointment is a date and has no frame.
///
/// The words are the package's texts ([CalendarModelWords]): [texts] when
/// given, else where the application mounts the package.
String calendarDescribeTimes(
  CalendarAppointment appointment, {
  CalendarTimeFrame? local,
  TomTexts? texts,
}) {
  final words = CalendarModelWords(texts);
  final a = appointment;
  if (a.allDay) {
    final oneDay =
        CalendarAppointment.encodeDate(a.start) ==
        CalendarAppointment.encodeDate(a.end);
    return words.text(
      'times.allDayText.label',
      params: {'from': a.start, 'to': oneDay ? null : a.end},
    );
  }

  final localOffset = local?.offsetAt(a.start);
  final createdOffset = a.createdIn == null
      ? null
      : CalendarAppointment.parseOffset(a.createdIn!);

  final frames = [
    _frame(
      a,
      Duration.zero,
      kind: 'utc',
      localIsUtc: localOffset == Duration.zero,
    ),
  ];
  if (localOffset != null && localOffset != Duration.zero) {
    frames.add(
      _frame(
        a,
        localOffset,
        kind: 'local',
        offset: CalendarAppointment.encodeOffset(localOffset),
      ),
    );
  }
  if (createdOffset != null &&
      createdOffset != Duration.zero &&
      createdOffset != localOffset) {
    frames.add(_frame(a, createdOffset, kind: 'created', offset: a.createdIn));
  }
  return words.text('times.timesText.label', params: {'frames': frames});
}

/// One frame of the time line: the start and end as that frame's wall clock
/// (shown in UTC by the text), whether it is a moment or a range on one day,
/// the clock's pattern, and the frame's offset.
Map<String, Object?> _frame(
  CalendarAppointment a,
  Duration shift, {
  required String kind,
  String? offset,
  bool localIsUtc = false,
}) {
  final start = a.start.add(shift);
  final end = a.end.add(shift);
  return {
    'kind': kind,
    'start': start,
    'end': end,
    'instant': a.start == a.end,
    'sameDay':
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day,
    'clock': start.second == 0 && end.second == 0 ? 'HH:mm' : 'HH:mm:ss',
    'offset': offset,
    'localIsUtc': localIsUtc,
  };
}

/// [appointment]'s recurrence as a sentence, for print — or the
/// empty string when it does not repeat.
///
/// `Repeats every 2 weeks on Monday and Wednesday, 6 times; except
/// 2026-07-24 08:30 UTC.` A rule outside the recurrence subset is not
/// paraphrased: it is quoted verbatim as a custom rule.
///
/// The days a rule names are **UTC** days and are said as such, so the
/// sentence is the same on every machine, like the rest of a printout. The
/// sentence is one text of the package ([CalendarModelWords]), weekday and
/// month names from the date formatter.
String calendarDescribeRecurrence(
  CalendarAppointment appointment, {
  TomTexts? texts,
}) {
  final words = CalendarModelWords(texts);
  final a = appointment;
  final raw = a.recurrence;
  if (raw == null) return '';
  final rule = a.recurrenceRule;
  if (rule == null) {
    return words.text('recurrence.customText.label', params: {'rule': raw});
  }
  final weekly = rule.freq == CalendarRecurrenceFreq.weekly;
  final yearly = rule.freq == CalendarRecurrenceFreq.yearly;
  final monthly = rule.freq == CalendarRecurrenceFreq.monthly;
  final day = monthly || (yearly && rule.byMonth != null)
      ? _dayInMonth(rule)
      : const _DayInMonth();
  return words.text(
    'recurrence.ruleText.label',
    params: {
      'freq': rule.freq.name,
      'interval': rule.interval,
      'days': [
        if (weekly)
          for (final d in rule.byDay) _weekday(d.weekday),
      ],
      'month': yearly && rule.byMonth != null
          ? DateTime.utc(2024, rule.byMonth!)
          : null,
      'fallbackDay': day.fallbackDay,
      'workingDay': day.workingDay,
      'lastDay': day.lastDay,
      'monthDay': day.monthDay,
      'weekday': day.weekday,
      'ordinal': day.ordinal,
      'count': rule.count,
      'until': rule.count == null ? rule.until : null,
      'allDay': a.allDay,
      'exceptions': a.exceptions,
    },
  );
}

/// A date on [weekday] (1 Monday … 7 Sunday), for the formatter's name.
DateTime _weekday(int weekday) => DateTime.utc(2024, 1, weekday);

/// The day of the month a monthly rule, or a yearly rule with its month,
/// names, as the sentence's values: a day 29–31 falling back to a shorter
/// month's last, the first or last working day, the last day, a day, or an
/// ordinal weekday; none for the start's day.
_DayInMonth _dayInMonth(CalendarRecurrenceRule rule) {
  if (rule.bySetPos != null && rule.byMonthDay.isNotEmpty) {
    return _DayInMonth(fallbackDay: rule.byMonthDay.last);
  }
  if (rule.bySetPos != null) {
    return _DayInMonth(workingDay: rule.bySetPos! > 0 ? 'first' : 'last');
  }
  if (rule.byMonthDay.isNotEmpty) {
    final day = rule.byMonthDay.single;
    return day < 0
        ? const _DayInMonth(lastDay: true)
        : _DayInMonth(monthDay: day);
  }
  if (rule.byDay.isNotEmpty) {
    final d = rule.byDay.single;
    return _DayInMonth(weekday: _weekday(d.weekday), ordinal: d.ordinal);
  }
  return const _DayInMonth();
}

/// The values [_dayInMonth] gives the sentence; at most one is set.
class _DayInMonth {
  const _DayInMonth({
    this.fallbackDay,
    this.workingDay,
    this.lastDay = false,
    this.monthDay,
    this.weekday,
    this.ordinal,
  });

  final int? fallbackDay;
  final String? workingDay;
  final bool lastDay;
  final int? monthDay;
  final DateTime? weekday;
  final int? ordinal;
}
