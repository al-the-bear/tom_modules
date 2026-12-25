/// The calendar view over a plain list of appointments: the grid and the day
/// list, creating on an empty day, the occurrence actions, opening what it
/// does not edit, the custom-recurrence badge, the grades and the controller.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

final today = DateTime.utc(2026, 7, 15, 10);
final clock = CalendarClock.fixed(today);

/// A host: the appointments in memory, each edit applied and its label kept;
/// [shared] are shown but not edited here.
class Host extends StatefulWidget {
  const Host({
    super.key,
    required this.appointments,
    this.shared = const [],
    this.readOnly = false,
    this.controller,
    this.scope = 'tom_calendar_ui',
  });

  final List<CalendarAppointment> appointments;
  final List<CalendarAppointment> shared;
  final bool readOnly;
  final TomCalendarController? controller;
  final String scope;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  final labels = <String>[];
  final opened = <String>[];
  final selected = <String>[];
  late List<CalendarAppointment> appointments = widget.appointments;

  List<TomCalendarOccurrence> occurrencesOn(DateTime day) => [
    for (final a in appointments)
      for (final o in a.occurrencesOn(day))
        TomCalendarOccurrence(appointment: o, series: a, editable: true),
    for (final a in widget.shared)
      for (final o in a.occurrencesOn(day))
        TomCalendarOccurrence(appointment: o, series: a, shared: true),
  ];

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: runInScopePath(
        widget.scope,
        () => TomCalendarView(
          occurrencesOn: occurrencesOn,
          clock: clock,
          readOnly: widget.readOnly,
          controller: widget.controller,
          newAppointmentId: () => 'new-${labels.length}',
          onOpen: (o) => opened.add(o.appointment.id),
          onSelect: (o) => selected.add(o.appointment.id),
          onEdit: (label, transform) => setState(() {
            labels.add(label);
            appointments = transform(appointments);
          }),
        ),
      ),
    ),
  );
}

CalendarAppointment standup() => CalendarAppointment(
  id: 'standup',
  title: 'Standup',
  start: DateTime.utc(2026, 7, 1, 9),
  end: DateTime.utc(2026, 7, 1, 9, 30),
  recurrence: 'FREQ=DAILY',
);

CalendarAppointment review() => CalendarAppointment(
  id: 'review',
  title: 'Review',
  start: DateTime.utc(2026, 7, 15, 14),
  end: DateTime.utc(2026, 7, 15, 15),
);

Future<HostState> pump(
  WidgetTester tester, {
  List<CalendarAppointment>? appointments,
  List<CalendarAppointment> shared = const [],
  bool readOnly = false,
  TomCalendarController? controller,
  String scope = 'tom_calendar_ui',
}) async {
  tester.view.physicalSize = const Size(900, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Host(
      appointments: appointments ?? [standup(), review()],
      shared: shared,
      readOnly: readOnly,
      controller: controller,
      scope: scope,
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<HostState>(find.byType(Host));
}

Finder dayRow(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

void main() {
  testWidgets('opens on the clock\'s today with that day\'s occurrences', (
    tester,
  ) async {
    await pump(tester);
    final state = tester.state<TomCalendarViewState>(
      find.byType(TomCalendarView),
    );
    expect(state.selectedDay, DateTime(2026, 7, 15));
    expect(find.text('Standup'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    expect(find.byTooltip('Add appointment…'), findsOneWidget);
  });

  testWidgets('the format buttons switch the grid', (tester) async {
    await pump(tester);
    final state = tester.state<TomCalendarViewState>(
      find.byType(TomCalendarView),
    );
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(state.calendarFormat, CalendarFormat.week);
    await tester.tap(find.text('2 Weeks'));
    await tester.pumpAndSettle();
    expect(state.calendarFormat, CalendarFormat.twoWeeks);
  });

  testWidgets('Add opens the editor on the selected day and stores one edit', (
    tester,
  ) async {
    final host = await pump(tester, appointments: [review()]);
    await tester.tap(find.byTooltip('Add appointment…'));
    await tester.pumpAndSettle();
    expect(find.text('New appointment'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(host.labels, ['Add appointment']);
    final created = host.appointments.last;
    expect(created.title, 'New event');
    expect(created.start, DateTime.utc(2026, 7, 15, 9));
  });

  testWidgets('a series row offers the four occurrence actions; deleting one '
      'occurrence is one edit', (tester) async {
    final host = await pump(tester);
    await tester.tap(
      find.descendant(
        of: dayRow('Standup'),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit this occurrence'), findsOneWidget);
    expect(find.text('Delete all occurrences'), findsOneWidget);
    await tester.tap(find.text('Delete this occurrence'));
    await tester.pumpAndSettle();
    expect(host.labels, ['Delete occurrence']);
    expect(host.appointments.first.occurrencesOn(today), isEmpty);
    expect(find.text('Standup'), findsNothing);
  });

  testWidgets('tapping a standalone appointment edits it', (tester) async {
    final host = await pump(tester);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Appointment'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(host.selected, ['review']);
    expect(host.labels, ['Edit appointment']);
  });

  testWidgets('a shared occurrence opens through the host and has no menu', (
    tester,
  ) async {
    final host = await pump(tester, appointments: const [], shared: [review()]);
    expect(
      find.descendant(
        of: dayRow('Review'),
        matching: find.byIcon(Icons.people_outline),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.more_vert), findsNothing);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(host.opened, ['review']);
    expect(host.labels, isEmpty);
  });

  testWidgets('a rule outside the subset shows the custom-recurrence badge', (
    tester,
  ) async {
    final custom = CalendarAppointment(
      id: 'custom',
      title: 'Odd',
      start: DateTime.utc(2026, 7, 15, 8),
      end: DateTime.utc(2026, 7, 15, 8, 30),
      recurrence: 'FREQ=HOURLY;INTERVAL=5',
    );
    await pump(tester, appointments: [custom]);
    expect(find.text('Custom recurrence'), findsOneWidget);
  });

  testWidgets('read-only: occurrences shown, nothing created or edited', (
    tester,
  ) async {
    final host = await pump(tester, readOnly: true);
    expect(find.text('Review'), findsOneWidget);
    expect(find.byTooltip('Add appointment…'), findsNothing);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(host.opened, ['review']);
    expect(host.labels, isEmpty);
  });

  testWidgets('the controller adds on the selected day', (tester) async {
    final controller = TomCalendarController();
    final host = await pump(tester, controller: controller);
    expect(controller.canAdd, isTrue);
    final adding = controller.addAppointment();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await adding;
    expect(host.labels, ['Add appointment']);
  });

  group('grades', () {
    testWidgets('read: the calendar is shown and nothing is edited', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_calendar_ui.calendar.calendarView': TomAuthState.read},
        () async {
          final host = await pump(tester);
          expect(find.text('Review'), findsOneWidget);
          expect(find.byTooltip('Add appointment…'), findsNothing);
          await tester.tap(find.text('Review'));
          await tester.pumpAndSettle();
          expect(host.labels, isEmpty);
          expect(host.opened, ['review']);
        },
      );
    });

    testWidgets('none: the calendar is not built', (tester) async {
      await withAuthGrades(
        {'tom_calendar_ui.calendar.calendarView': TomAuthState.none},
        () async {
          await pump(tester);
          expect(find.text('Review'), findsNothing);
        },
      );
    });

    testWidgets('disabled: Add is shown inactive', (tester) async {
      await withAuthGrades(
        {'tom_calendar_ui.calendar.addIconButton': TomAuthState.disabled},
        () async {
          final host = await pump(tester);
          await tester.tap(find.byTooltip('Add appointment…'));
          await tester.pumpAndSettle();
          expect(find.text('New appointment'), findsNothing);
          expect(host.labels, isEmpty);
        },
      );
    });
  });

  testWidgets('month and weekday names follow the reader\'s language', (
    tester,
  ) async {
    addTearDown(() => TomResourceContext.setLocale('en'));
    expect(tomCalendarLocale(), 'en');
    TomResourceContext.setLocale('de', 'CH');
    expect(tomCalendarLocale(), 'de_CH');
    TomResourceContext.setLocale('de', 'XX');
    expect(tomCalendarLocale(), 'de');
    TomResourceContext.setLocale('de');
    await pump(tester);
    expect(find.textContaining('Juli 2026'), findsOneWidget);
  });

  testWidgets('mounted under a nested scope, it names no package in its ids', (
    tester,
  ) async {
    PackageTexts.load('tom_calendar_ui').install('app.calendar');
    await pump(tester, scope: 'app.calendar');
    expect(find.text('Month'), findsOneWidget);
    expect(find.byTooltip('Add appointment…'), findsOneWidget);
  });
}
