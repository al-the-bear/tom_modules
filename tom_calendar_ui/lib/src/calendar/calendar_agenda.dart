/// The day view and the agenda over a host's occurrences: one day's
/// occurrences in time order, and the occurrences of the days from a date
/// on, each day with its heading. Neither edits; opening an occurrence is
/// the host's ([TomCalendarDayView.onOpen], [TomCalendarAgenda.onOpen]).
library;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'calendar_view.dart';

/// A day's heading: its weekday and date in the current locale.
String tomCalendarDayHeading(DateTime day) =>
    DateFormat.yMMMMEEEEd().format(DateTime(day.year, day.month, day.day));

Widget _tile(
  TomCalendarOccurrence occurrence,
  CalendarClock clock,
  ValueChanged<TomCalendarOccurrence>? onOpen,
) => ListTile(
  key: occurrence.key,
  dense: true,
  leading: Icon(occurrence.shared ? Icons.people_outline : Icons.event),
  title: Text(occurrence.appointment.title),
  subtitle: Text(
    calendarDescribeTimes(occurrence.appointment, local: clock.frame),
  ),
  onTap: onOpen == null ? null : () => onOpen(occurrence),
);

/// One day's occurrences, all-day first, then by start.
class TomCalendarDayView extends TomStatelessWidget {
  TomCalendarDayView({
    super.key,
    required this.day,
    required this.occurrencesOn,
    this.onOpen,
    this.clock = CalendarClock.system,
  });

  /// The day shown, a date in [clock]'s frame.
  final DateTime day;
  final List<TomCalendarOccurrence> Function(DateTime day) occurrencesOn;
  final ValueChanged<TomCalendarOccurrence>? onOpen;
  final CalendarClock clock;

  @override
  Widget buildContent(BuildContext context) {
    final occurrences = tomSortedOccurrences(
      occurrencesOn(DateTime(day.year, day.month, day.day)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Text(
            tomCalendarDayHeading(day),
            key: const Key('tom-calendar-day-heading'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Expanded(
          child: occurrences.isEmpty
              ? Center(
                  child: TomText(
                    key: const Key('tom-calendar-day-empty'),
                    tomId: 'calendar.noAppointmentsText',
                  ),
                )
              : ListView(
                  children: [
                    for (final occurrence in occurrences)
                      _tile(occurrence, clock, onOpen),
                  ],
                ),
        ),
      ],
    );
  }
}

/// [occurrences] all-day first, then by start, then by title.
List<TomCalendarOccurrence> tomSortedOccurrences(
  List<TomCalendarOccurrence> occurrences,
) => [...occurrences]
  ..sort((a, b) {
    final x = a.appointment;
    final y = b.appointment;
    if (x.allDay != y.allDay) return x.allDay ? -1 : 1;
    final c = x.start.compareTo(y.start);
    return c != 0 ? c : x.title.compareTo(y.title);
  });

/// The agenda: the occurrences of [days] days from [from] on, each day that
/// has some under its heading.
class TomCalendarAgenda extends TomStatelessWidget {
  TomCalendarAgenda({
    super.key,
    required this.from,
    required this.occurrencesOn,
    this.days = 30,
    this.onOpen,
    this.clock = CalendarClock.system,
  });

  /// The first day, a date in [clock]'s frame.
  final DateTime from;
  final int days;
  final List<TomCalendarOccurrence> Function(DateTime day) occurrencesOn;
  final ValueChanged<TomCalendarOccurrence>? onOpen;
  final CalendarClock clock;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <(DateTime, List<TomCalendarOccurrence>)>[
      for (var i = 0; i < days; i++)
        if (DateTime(from.year, from.month, from.day + i) case final day
            when occurrencesOn(day).isNotEmpty)
          (day, tomSortedOccurrences(occurrencesOn(day))),
    ];
    if (groups.isEmpty) {
      return Center(
        child: TomText(
          key: const Key('tom-calendar-agenda-empty'),
          tomId: 'calendar.agendaEmptyText',
          params: {'days': days},
        ),
      );
    }
    return ListView(
      key: const Key('tom-calendar-agenda'),
      children: [
        for (final (day, occurrences) in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
            child: Text(
              tomCalendarDayHeading(day),
              style: theme.textTheme.titleSmall,
            ),
          ),
          for (final occurrence in occurrences)
            _tile(occurrence, clock, onOpen),
        ],
      ],
    );
  }
}

/// What a [TomCalendarBrowser] shows.
enum TomCalendarBrowserMode {
  /// The month, two-week or week grid with the selected day's list.
  calendar,

  /// One day's occurrences.
  day,

  /// The days from the chosen one on.
  agenda,
}

/// A read-only calendar over a host's occurrences in three modes — the
/// month and week grid, the day, the agenda — chosen by the buttons above
/// it; [day] (a host's date picker) moves all three. Opening an occurrence
/// is the host's ([onOpen]).
class TomCalendarBrowser extends TomStatefulWidget {
  TomCalendarBrowser({
    super.key,
    required this.occurrencesOn,
    required this.day,
    this.onOpen,
    this.clock = CalendarClock.system,
    this.initialMode = TomCalendarBrowserMode.calendar,
  });

  final List<TomCalendarOccurrence> Function(DateTime day) occurrencesOn;

  /// The day shown, a date in [clock]'s frame.
  final DateTime day;
  final ValueChanged<TomCalendarOccurrence>? onOpen;
  final CalendarClock clock;
  final TomCalendarBrowserMode initialMode;

  @override
  State<TomCalendarBrowser> createState() => _TomCalendarBrowserState();
}

class _TomCalendarBrowserState extends TomState<TomCalendarBrowser> {
  late TomCalendarBrowserMode _mode = widget.initialMode;

  Widget _modeButton(TomCalendarBrowserMode mode) {
    final chosen = _mode == mode;
    final style = TextButton.styleFrom(
      textStyle: TextStyle(
        fontWeight: chosen ? FontWeight.bold : FontWeight.normal,
      ),
    );
    void choose() => setState(() => _mode = mode);
    return switch (mode) {
      TomCalendarBrowserMode.calendar => TomTextButton(
        key: const Key('tom-calendar-mode-calendar'),
        tomId: 'calendar.calendarModeButton',
        style: style,
        onPressed: choose,
      ),
      TomCalendarBrowserMode.day => TomTextButton(
        key: const Key('tom-calendar-mode-day'),
        tomId: 'calendar.dayModeButton',
        style: style,
        onPressed: choose,
      ),
      TomCalendarBrowserMode.agenda => TomTextButton(
        key: const Key('tom-calendar-mode-agenda'),
        tomId: 'calendar.agendaModeButton',
        style: style,
        onPressed: choose,
      ),
    };
  }

  @override
  Widget buildContent(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 4,
        children: [
          for (final mode in TomCalendarBrowserMode.values) _modeButton(mode),
        ],
      ),
      Expanded(
        child: switch (_mode) {
          TomCalendarBrowserMode.calendar => TomCalendarView(
            occurrencesOn: widget.occurrencesOn,
            readOnly: true,
            onOpen: widget.onOpen,
            clock: widget.clock,
            focusedDay: widget.day,
          ),
          TomCalendarBrowserMode.day => TomCalendarDayView(
            day: widget.day,
            occurrencesOn: widget.occurrencesOn,
            onOpen: widget.onOpen,
            clock: widget.clock,
          ),
          TomCalendarBrowserMode.agenda => TomCalendarAgenda(
            from: widget.day,
            occurrencesOn: widget.occurrencesOn,
            onOpen: widget.onOpen,
            clock: widget.clock,
          ),
        },
      ),
    ],
  );
}
