/// The date, time and repeat fields and the appointment editor in their
/// words and grades (the workspace guidelines `i18n.md` and
/// `ui_authorization.md`).
///
/// Each is constructed under `tom_calendar_ui`'s scope, as the calendar view
/// and the applications construct them, and reads its words from
/// `lib/resources/tom_calendar_ui_en.json` there; the weekday names come from
/// the date formatter for the reader's language, and the controls are graded
/// by the elements `lib/resources/tom_calendar_ui_auth.json` declares.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_calendar_ui/tom_calendar_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _scope = 'tom_calendar_ui';

final _start = DateTime.utc(2026, 7, 13, 9); // a Monday

CalendarAppointment _appointment({String? recurrence}) => CalendarAppointment(
  id: 'a1',
  title: 'Standup',
  start: _start,
  end: _start.add(const Duration(minutes: 30)),
  recurrence: recurrence,
);

final submitted = <CalendarAppointment>[];

Future<void> _editor(
  WidgetTester tester, {
  String scope = _scope,
  CalendarAppointment? initial,
  bool allDay = false,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final appointment =
      initial ??
      (allDay
          ? CalendarAppointment(
              id: 'a2',
              title: 'Holiday',
              allDay: true,
              start: DateTime.utc(2026, 7, 13),
              end: DateTime.utc(2026, 7, 14),
            )
          : _appointment());
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: runInScopePath(
            scope,
            () => TomAppointmentEditor(
              initial: appointment,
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

Future<void> _recurrence(WidgetTester tester, String rule) async {
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: runInScopePath(
            _scope,
            () => TomRecurrenceField(
              value: rule,
              allDay: false,
              seriesStart: _start,
              frame: CalendarTimeFrame.utc,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(submitted.clear);

  group('words', () {
    testWidgets('the editor names its fields and buttons from the resource '
        'file', (tester) async {
      await _editor(tester);
      for (final label in [
        'Appointment',
        'Title',
        'All day',
        'Starts',
        'Ends',
        'Location',
        'Description',
        'Repeat',
        'Cancel',
        'Save',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Time'), findsNWidgets(2));
      expect(find.byTooltip('Pick a date'), findsNWidgets(2));
      expect(find.byTooltip('Pick a time'), findsNWidgets(2));
    });

    testWidgets('an all-day appointment ends on its last day', (tester) async {
      await _editor(tester, allDay: true);
      expect(find.text('Last day'), findsOneWidget);
      expect(find.text('Ends'), findsNothing);
      expect(find.text('Time'), findsNothing);
    });

    testWidgets('the messages are entries: a missing title, a bad date and '
        'an end before the start', (tester) async {
      await _editor(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('appointment-title')),
          matching: find.byType(TextFormField),
        ),
        '',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('appointment-start-date')),
          matching: find.byType(TextFormField),
        ),
        '13.07.2026',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('appointment-end-time')),
          matching: find.byType(TextFormField),
        ),
        '08:00:00',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('A title is required'), findsOneWidget);
      expect(find.text('Use yyyy-MM-dd'), findsOneWidget);
      expect(find.text('End must be at or after the start'), findsWidgets);
      expect(submitted, isEmpty);
    });

    testWidgets('the repeat interval counts its unit, and the weekday chips '
        'are the date formatter\'s names', (tester) async {
      await _recurrence(tester, 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH');
      expect(find.text('Every'), findsOneWidget);
      expect(find.text('weeks'), findsOneWidget);
      expect(
        [
          for (final code in ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'])
            tester
                .widget<FilterChip>(
                  find.descendant(
                    of: find.byKey(ValueKey('recurrence-weekday-$code')),
                    matching: find.byType(FilterChip),
                  ),
                )
                .label,
        ].map((label) => (label as Text).data),
        ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      );

      await _recurrence(tester, 'FREQ=DAILY');
      expect(find.text('day'), findsOneWidget);
    });

    testWidgets('a monthly rule on a weekday names the weekday in full', (
      tester,
    ) async {
      await _recurrence(tester, 'FREQ=MONTHLY;BYDAY=2MO');
      expect(find.text('On a weekday'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      expect(find.text('Monday'), findsOneWidget);
    });

    testWidgets('the weekday names follow the reader\'s language', (
      tester,
    ) async {
      await initializeDateFormatting('de');
      addTearDown(() => TomResourceContext.setLocale('en'));
      TomResourceContext.setLocale('de');
      await _recurrence(tester, 'FREQ=WEEKLY;BYDAY=MO');
      final monday = tester.widget<FilterChip>(
        find.descendant(
          of: find.byKey(const ValueKey('recurrence-weekday-MO')),
          matching: find.byType(FilterChip),
        ),
      );
      expect((monday.label as Text).data, 'Mo.');
    });
  });

  group('grades', () {
    testWidgets('a field graded none is not shown', (tester) async {
      await withAuthGrades(
        {'$_scope.appointment.locationField': TomAuthState.none},
        () async {
          await _editor(tester);
          expect(find.text('Location'), findsNothing);
          expect(find.text('Description'), findsOneWidget);
        },
      );
    });

    testWidgets('Save graded disabled does not submit', (tester) async {
      await withAuthGrades(
        {'$_scope.appointment.saveButton': TomAuthState.disabled},
        () async {
          await _editor(tester);
          await tester.tap(find.text('Save'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(submitted, isEmpty);
        },
      );
      await _editor(tester);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(submitted, hasLength(1));
    });

    testWidgets('the repeat control graded none is not offered', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_scope.recurrence.repeatField': TomAuthState.none},
        () async {
          await _editor(tester);
          expect(find.text('Repeat'), findsNothing);
          expect(find.text('Title'), findsOneWidget);
        },
      );
    });

    testWidgets('a weekday chip graded none is not shown', (tester) async {
      await withAuthGrades(
        {'$_scope.recurrence.weekdayChip': TomAuthState.none},
        () async {
          await _recurrence(tester, 'FREQ=WEEKLY;BYDAY=MO');
          expect(find.byType(FilterChip), findsNothing);
          expect(find.text('Every'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the editor names no package in '
      'its ids', (tester) async {
    PackageTexts.load(_scope).install('app.calendar');
    await _editor(tester, scope: 'app.calendar');
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Repeat'), findsOneWidget);
  });
}
