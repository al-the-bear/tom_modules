/// How long before an appointment one of its alerts comes.
library;

/// The unit an alert lead is counted in.
enum CalendarAlertUnit {
  /// Minutes before the start.
  minutes('m'),

  /// Hours before the start.
  hours('h'),

  /// Days before the start.
  days('d');

  const CalendarAlertUnit(this.suffix);

  /// The letter the written form ends in: `10m`, `2h`, `1d`.
  final String suffix;

  /// One of this unit.
  Duration get one => switch (this) {
    minutes => const Duration(minutes: 1),
    hours => const Duration(hours: 1),
    days => const Duration(days: 1),
  };
}

/// One alert of an appointment: [amount] [unit]s before its start — `0m` at
/// the start itself.
///
/// The unit is kept as authored: *1 day* and *24 hours* come at the same
/// moment but are not the same choice, and an editor shows what its author
/// picked. A value: two leads are equal when amount and unit are.
final class CalendarAlertLead implements Comparable<CalendarAlertLead> {
  /// A lead of [amount] [unit]s, `0` … [maxAmount].
  CalendarAlertLead(this.amount, this.unit) {
    if (amount < 0 || amount > maxAmount) {
      throw ArgumentError.value(
        amount,
        'amount',
        'an alert comes 0 to $maxAmount ${unit.name} before the start',
      );
    }
  }

  /// The largest amount a lead counts.
  static const maxAmount = 999;

  /// How many alerts one appointment, or the default, carries at most.
  static const maxAlerts = 5;

  /// The lead most calendars ring with: 10 minutes.
  static final tenMinutes = CalendarAlertLead(10, CalendarAlertUnit.minutes);

  final int amount;
  final CalendarAlertUnit unit;

  /// How long before the start the alert comes.
  Duration get duration => unit.one * amount;

  /// The written form: `10m`, `2h`, `1d`.
  String encode() => '$amount${unit.suffix}';

  static final RegExp _written = RegExp(r'^(\d{1,3})([mhd])$');

  /// The lead [value] writes, or null for what is no lead.
  static CalendarAlertLead? tryParse(String value) {
    final match = _written.firstMatch(value.trim());
    if (match == null) return null;
    final unit = CalendarAlertUnit.values.firstWhere(
      (u) => u.suffix == match.group(2),
    );
    return CalendarAlertLead(int.parse(match.group(1)!), unit);
  }

  /// The lead [value] writes; a [FormatException] for what is none.
  static CalendarAlertLead parse(String value) =>
      tryParse(value) ??
      (throw FormatException(
        'An alert lead is written <n>m, <n>h or <n>d (n up to $maxAmount): '
        '"$value"',
      ));

  /// The lead [before] is, in the largest unit it is a whole number of —
  /// null when it is not whole minutes, negative, or beyond [maxAmount] of
  /// every unit it fits.
  static CalendarAlertLead? fromDuration(Duration before) {
    if (before.isNegative || before.inSeconds % 60 != 0) return null;
    for (final unit in CalendarAlertUnit.values.reversed) {
      final one = unit.one.inMinutes;
      if (before.inMinutes % one != 0) continue;
      final amount = before.inMinutes ~/ one;
      if (amount <= maxAmount) return CalendarAlertLead(amount, unit);
    }
    return null;
  }

  /// [leads] as an appointment keeps them: each moment once (the first
  /// written wins), soonest before the start first. Throws an
  /// [ArgumentError] for more than [maxAlerts].
  static List<CalendarAlertLead> canonical(Iterable<CalendarAlertLead> leads) {
    final byMoment = <Duration, CalendarAlertLead>{};
    for (final lead in leads) {
      byMoment.putIfAbsent(lead.duration, () => lead);
    }
    if (byMoment.length > maxAlerts) {
      throw ArgumentError.value(
        leads.map((l) => l.encode()).join(', '),
        'alerts',
        'at most $maxAlerts alerts',
      );
    }
    return List.unmodifiable(byMoment.values.toList()..sort());
  }

  /// Soonest before the start first.
  @override
  int compareTo(CalendarAlertLead other) => duration.compareTo(other.duration);

  @override
  bool operator ==(Object other) =>
      other is CalendarAlertLead &&
      other.amount == amount &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(amount, unit);

  @override
  String toString() => encode();
}
