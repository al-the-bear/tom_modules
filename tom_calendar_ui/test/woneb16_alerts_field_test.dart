/// The appointment editor's alerts (webwork 06_woneb16): off, the
/// application's default rings (null); on, up to five rows of a number and a
/// unit, none at all ringing nothing. An all-day appointment shows no alerts
/// and keeps the ones it has.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

final _start = DateTime.utc(2026, 12, 28, 9);
final submitted = <CalendarAppointment>[];

CalendarAppointment _appointment({
  List<CalendarAlertLead>? alerts,
  bool allDay = false,
}) => CalendarAppointment(
  id: 'a1',
  title: 'Planning',
  allDay: allDay,
  start: allDay ? DateTime.utc(2026, 12, 28) : _start,
  end: allDay
      ? DateTime.utc(2026, 12, 28)
      : _start.add(const Duration(hours: 1)),
  alerts: alerts,
);

Future<void> _editor(WidgetTester tester, CalendarAppointment initial) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: runInScopePath(
            'tom_calendar_ui',
            () => TomAppointmentEditor(
              initial: initial,
              frame: CalendarTimeFrame.utc,
              onSubmit: submitted.add,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextFormField),
);

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(submitted.clear);

  testWidgets('A1: an appointment without its own alerts keeps the default '
      '[1226]', (tester) async {
    await _editor(tester, _appointment());
    expect(find.text('Alerts of its own'), findsOneWidget);
    expect(
      find.text('Rings with the alerts set in the settings.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('alerts-row-0')), findsNothing);
    await _save(tester);
    expect(submitted.single.alerts, isNull);
  });

  testWidgets('A2: switched on it starts at 10 minutes; rows are added up to '
      'five, changed and removed [1226]', (tester) async {
    await _editor(tester, _appointment());
    await tester.tap(find.byKey(const ValueKey('alerts-own')));
    await tester.pumpAndSettle();
    expect(find.text('Before'), findsOneWidget);
    expect(find.text('minutes'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Add alert'));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('alerts-row-4')), findsOneWidget);
    final add = tester.widget<TextButton>(
      find.descendant(
        of: find.byKey(const ValueKey('alerts-add')),
        matching: find.byType(TextButton),
      ),
    );
    expect(add.onPressed, isNull, reason: 'five is the most');

    // Rows 1..4 are each 1 hour; make them 2 h, 1 d, 3 d, and remove one.
    await tester.enterText(_field('alerts-amount-1'), '2');
    await tester.tap(find.byKey(const ValueKey('alerts-unit-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('days').last);
    await tester.pumpAndSettle();
    await tester.enterText(_field('alerts-amount-3'), '3');
    await tester.tap(find.byKey(const ValueKey('alerts-unit-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('days').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alerts-remove-4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alerts-row-4')), findsNothing);

    await _save(tester);
    expect(submitted.single.alerts, [
      CalendarAlertLead(10, CalendarAlertUnit.minutes),
      CalendarAlertLead(2, CalendarAlertUnit.hours),
      CalendarAlertLead(1, CalendarAlertUnit.days),
      CalendarAlertLead(3, CalendarAlertUnit.days),
    ]);
  });

  testWidgets('A3: own alerts all removed ring none; a wrong amount is '
      'refused [1226]', (tester) async {
    await _editor(
      tester,
      _appointment(alerts: [CalendarAlertLead(15, CalendarAlertUnit.minutes)]),
    );
    expect(
      tester.widget<TextFormField>(_field('alerts-amount-0')).controller!.text,
      '15',
    );
    await tester.enterText(_field('alerts-amount-0'), '1000');
    await _save(tester);
    expect(find.text('A number from 0 to 999'), findsOneWidget);
    expect(submitted, isEmpty);

    await tester.tap(find.byKey(const ValueKey('alerts-remove-0')));
    await tester.pumpAndSettle();
    expect(find.text('No alerts.'), findsOneWidget);
    await _save(tester);
    expect(submitted.single.alerts, isEmpty);
  });

  testWidgets('A4: an all-day appointment shows no alerts and keeps its own '
      '[1226]', (tester) async {
    final alerts = [CalendarAlertLead(1, CalendarAlertUnit.days)];
    await _editor(tester, _appointment(allDay: true, alerts: alerts));
    expect(find.byKey(const ValueKey('alerts-field')), findsNothing);
    await _save(tester);
    expect(submitted.single.alerts, alerts);
  });

  testWidgets('A5: the alerts are graded as their elements [1226]', (
    tester,
  ) async {
    await withAuthGrades(
      {
        'tom_calendar_ui.alerts.ownTile': TomAuthState.none,
        'tom_calendar_ui.alerts.addButton': TomAuthState.none,
        'tom_calendar_ui.alerts.removeIconButton': TomAuthState.disabled,
      },
      () async {
        await _editor(
          tester,
          _appointment(
            alerts: [CalendarAlertLead(5, CalendarAlertUnit.minutes)],
          ),
        );
        expect(find.text('Alerts of its own'), findsNothing);
        expect(find.text('Add alert'), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('alerts-remove-0')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('alerts-row-0')), findsOneWidget);
        expect(find.text('Before'), findsOneWidget);
      },
    );
  });
}
