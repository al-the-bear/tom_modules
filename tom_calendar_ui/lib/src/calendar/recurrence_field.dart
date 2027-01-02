/// The D9 §4.1 repeat control, and the §4.3 read-only degradation.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'date_time_fields.dart';

/// How a monthly rule picks its day.
enum _MonthlyMode { dayOfMonth, ordinalWeekday }

/// How a series stops.
enum _EndMode { never, count, until }

/// Edits an RRULE, restricted to exactly the D9 §4.1 subset.
///
/// The control emits **only** rules the expander can read back
/// ([CalendarRecurrenceRule.format] is the inverse of `tryParse`), which is what
/// makes "what you built is what reopens" true rather than hoped for.
///
/// A rule outside the subset is shown **read-only** with a custom-recurrence
/// badge (D9 §4.3, degrade never delete). It is not silently rewritten into the
/// nearest supported rule, and not offered for editing through controls that
/// could not express it — either would lose the user's `BYSETPOS` the first
/// time they changed the title.
///
/// Constructed under `tom_calendar_ui`'s scope: its words are the entries
/// `recurrence.*` of `tom_calendar_ui_en.json`, the weekday names the date
/// formatter's for the reader's language, and its controls are graded as
/// the elements `recurrence.*` of `tom_calendar_ui_auth.json` declare.
class TomRecurrenceField extends TomStatefulWidget {
  TomRecurrenceField({
    super.key,
    required this.value,
    required this.allDay,
    required this.onChanged,
    required this.seriesStart,
    required this.frame,
  });

  /// The current RRULE value, verbatim; `null` for "does not repeat".
  final String? value;

  /// Selects the `UNTIL` value type (RFC 5545 requires it to match `DTSTART`).
  final bool allDay;

  final ValueChanged<String?> onChanged;

  /// Seeds the defaults, so "monthly" starts on the day the series starts
  /// rather than on the 1st.
  final DateTime seriesStart;

  /// Whose day the controls show. A timed series is stored against its UTC
  /// start, so the days its rule names are UTC days; the user reads the
  /// device's. An all-day series is timezone-free and has no frame
  /// (D9 §3 rule 3).
  final CalendarTimeFrame frame;

  @override
  State<TomRecurrenceField> createState() => _TomRecurrenceFieldState();
}

class _TomRecurrenceFieldState extends TomState<TomRecurrenceField> {
  static const _weekdayCodes = <int, String>{
    DateTime.monday: 'MO',
    DateTime.tuesday: 'TU',
    DateTime.wednesday: 'WE',
    DateTime.thursday: 'TH',
    DateTime.friday: 'FR',
    DateTime.saturday: 'SA',
    DateTime.sunday: 'SU',
  };

  CalendarRecurrenceFreq? _freq;
  int _interval = 1;
  final Set<int> _weekdays = {};
  _MonthlyMode _monthlyMode = _MonthlyMode.dayOfMonth;
  late int _monthDay;
  int _ordinal = 1;
  late int _ordinalWeekday;
  _EndMode _endMode = _EndMode.never;
  int _count = 10;

  /// The last day of the series, timezone-free, as the user reads it.
  late DateTime _until;

  /// How far the shown day is ahead of the stored (UTC) one.
  late final int _shift = widget.allDay
      ? 0
      : widget.frame.dayShift(widget.seriesStart);

  DateTime _shownDate(DateTime instant) => widget.allDay
      ? DateTime.utc(instant.year, instant.month, instant.day)
      : widget.frame.dateOf(instant);

  late final TextEditingController _intervalController;
  late final TextEditingController _countController;

  @override
  void initState() {
    super.initState();
    final start = _shownDate(widget.seriesStart.toUtc());
    _monthDay = start.day;
    _ordinalWeekday = start.weekday;
    _until = DateTime.utc(start.year + 1, start.month, start.day);

    final stored = widget.value == null
        ? null
        : CalendarRecurrenceRule.tryParse(
            widget.value!,
            start: widget.seriesStart,
          );
    final rule = stored == null
        ? null
        : CalendarRecurrenceEditing.shiftDays(stored, _shift);
    if (rule != null) {
      _freq = rule.freq;
      _interval = rule.interval;
      for (final d in rule.byDay) {
        if (d.ordinal == null) {
          _weekdays.add(d.weekday);
        } else {
          _monthlyMode = _MonthlyMode.ordinalWeekday;
          _ordinal = d.ordinal!;
          _ordinalWeekday = d.weekday;
        }
      }
      if (rule.byMonthDay.isNotEmpty) {
        _monthlyMode = _MonthlyMode.dayOfMonth;
        _monthDay = rule.byMonthDay.first;
      }
      if (rule.count != null) {
        _endMode = _EndMode.count;
        _count = rule.count!;
      } else if (rule.until != null) {
        _endMode = _EndMode.until;
        _until = _shownDate(rule.until!);
      }
    }
    _intervalController = TextEditingController(text: '$_interval');
    _countController = TextEditingController(text: '$_count');
  }

  @override
  void dispose() {
    _intervalController.dispose();
    _countController.dispose();
    super.dispose();
  }

  /// Rebuilds the rule from the controls and hands it up.
  void _emit() {
    final freq = _freq;
    if (freq == null) {
      widget.onChanged(null);
      return;
    }
    final rule = CalendarRecurrenceRule(
      freq: freq,
      interval: _interval,
      count: _endMode == _EndMode.count ? _count : null,
      until: _endMode == _EndMode.until ? _boundedUntil() : null,
      byDay: [
        if (freq == CalendarRecurrenceFreq.weekly)
          for (final d in _sorted(_weekdays)) CalendarByDay(d),
        if (freq == CalendarRecurrenceFreq.monthly &&
            _monthlyMode == _MonthlyMode.ordinalWeekday)
          CalendarByDay(_ordinalWeekday, _ordinal),
      ],
      byMonthDay: [
        if (freq == CalendarRecurrenceFreq.monthly &&
            _monthlyMode == _MonthlyMode.dayOfMonth)
          _monthDay,
      ],
    );
    widget.onChanged(
      CalendarRecurrenceEditing.shiftDays(
        rule,
        -_shift,
      ).format(allDay: widget.allDay),
    );
  }

  /// A timed `UNTIL` bounds the *whole* chosen day, so a series that ends "on
  /// the 31st" includes the 31st's occurrence rather than stopping the night
  /// before it.
  ///
  /// The day is the one the user picked, so for a timed series it ends when
  /// that day ends **in the frame they read it in**.
  DateTime _boundedUntil() => widget.allDay
      ? DateTime.utc(_until.year, _until.month, _until.day)
      : widget.frame.instant(_until.year, _until.month, _until.day, 23, 59, 59);

  static List<int> _sorted(Set<int> days) => days.toList()..sort();

  /// The unit after the interval ("weeks"), counted by the interval.
  String _unit(TomTexts texts) => switch (_freq) {
    CalendarRecurrenceFreq.daily => texts.count(
      'recurrence.dayUnitMessage',
      _interval,
    ),
    CalendarRecurrenceFreq.weekly => texts.count(
      'recurrence.weekUnitMessage',
      _interval,
    ),
    CalendarRecurrenceFreq.monthly => texts.count(
      'recurrence.monthUnitMessage',
      _interval,
    ),
    CalendarRecurrenceFreq.yearly => texts.count(
      'recurrence.yearUnitMessage',
      _interval,
    ),
    null => '',
  };

  /// A day of [weekday] (1 Monday … 7 Sunday), at midnight UTC: its name is
  /// the date formatter's, read in UTC so no zone moves it to the next day.
  static DateTime _dayOf(int weekday) => DateTime.utc(2024, 1, weekday);

  @override
  Widget buildContent(BuildContext context) {
    if (!CalendarRecurrenceEditing.isInterpretable(
      widget.value,
      start: widget.seriesStart,
    )) {
      return _customBadge(context);
    }
    final texts = TomTexts(TomScope.current);
    return Column(
      key: const ValueKey('recurrence-editor'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TomDropdownButtonFormField<CalendarRecurrenceFreq?>(
          key: const ValueKey('recurrence-freq'),
          isExpanded: true,
          tomId: 'recurrence.repeatField',
          value: _freq,
          items: [
            DropdownMenuItem(
              value: null,
              child: TomText(tomId: 'recurrence.noRepeatText'),
            ),
            DropdownMenuItem(
              value: CalendarRecurrenceFreq.daily,
              child: TomText(tomId: 'recurrence.dailyText'),
            ),
            DropdownMenuItem(
              value: CalendarRecurrenceFreq.weekly,
              child: TomText(tomId: 'recurrence.weeklyText'),
            ),
            DropdownMenuItem(
              value: CalendarRecurrenceFreq.monthly,
              child: TomText(tomId: 'recurrence.monthlyText'),
            ),
            DropdownMenuItem(
              value: CalendarRecurrenceFreq.yearly,
              child: TomText(tomId: 'recurrence.yearlyText'),
            ),
          ],
          onChanged: (value) => setState(() {
            _freq = value;
            _emit();
          }),
        ),
        if (_freq != null) ...[
          const SizedBox(height: 8),
          _intervalRow(texts),
          if (_freq == CalendarRecurrenceFreq.weekly) _weekdayChips(),
          if (_freq == CalendarRecurrenceFreq.monthly) ..._monthlyControls(),
          const SizedBox(height: 8),
          ..._endControls(),
        ],
      ],
    );
  }

  Widget _customBadge(BuildContext context) => Column(
    key: const ValueKey('recurrence-custom'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Chip(
            avatar: const Icon(Icons.repeat, size: 16),
            label: TomText(tomId: 'recurrence.customRecurrenceText'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              widget.value!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
      TomText(
        tomId: 'recurrence.customExplanationText',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

  Widget _intervalRow(TomTexts texts) => SizedBox(
    width: 200,
    child: TomTextFormField(
      key: const ValueKey('recurrence-interval'),
      tomId: 'recurrence.intervalField',
      controller: _intervalController,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(suffixText: _unit(texts)),
      onChanged: (text) {
        final n = int.tryParse(text);
        if (n == null || n < 1) return;
        setState(() {
          _interval = n;
          _emit();
        });
      },
    ),
  );

  Widget _weekdayChips() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 4,
      children: [
        for (final weekday in _weekdayCodes.keys)
          TomFilterChip(
            key: ValueKey('recurrence-weekday-${_weekdayCodes[weekday]}'),
            tomId: 'recurrence.weekdayChip',
            params: {'day': _dayOf(weekday)},
            selected: _weekdays.contains(weekday),
            onSelected: (on) => setState(() {
              if (on) {
                _weekdays.add(weekday);
              } else {
                _weekdays.remove(weekday);
              }
              _emit();
            }),
          ),
      ],
    ),
  );

  List<Widget> _monthlyControls() => [
    const SizedBox(height: 8),
    Wrap(
      key: const ValueKey('recurrence-monthly-mode'),
      spacing: 4,
      children: [
        TomChoiceChip(
          key: const ValueKey('recurrence-monthly-day'),
          tomId: 'recurrence.onDayChip',
          selected: _monthlyMode == _MonthlyMode.dayOfMonth,
          onSelected: (_) => setState(() {
            _monthlyMode = _MonthlyMode.dayOfMonth;
            _emit();
          }),
        ),
        TomChoiceChip(
          key: const ValueKey('recurrence-monthly-weekday'),
          tomId: 'recurrence.onWeekdayChip',
          selected: _monthlyMode == _MonthlyMode.ordinalWeekday,
          onSelected: (_) => setState(() {
            _monthlyMode = _MonthlyMode.ordinalWeekday;
            _emit();
          }),
        ),
      ],
    ),
    const SizedBox(height: 8),
    if (_monthlyMode == _MonthlyMode.dayOfMonth)
      TomDropdownButtonFormField<int>(
        key: const ValueKey('recurrence-monthday'),
        isExpanded: true,
        tomId: 'recurrence.monthDayField',
        value: _monthDay,
        items: [
          for (var d = 1; d <= 31; d++)
            DropdownMenuItem(
              value: d,
              child: TomText(
                tomId: 'recurrence.monthDayText',
                params: {'day': d},
              ),
            ),
        ],
        onChanged: (value) => setState(() {
          if (value != null) _monthDay = value;
          _emit();
        }),
      )
    else
      Row(
        children: [
          Expanded(
            child: TomDropdownButtonFormField<int>(
              key: const ValueKey('recurrence-ordinal'),
              isExpanded: true,
              tomId: 'recurrence.ordinalField',
              value: _ordinal,
              items: [
                DropdownMenuItem(
                  value: 1,
                  child: TomText(tomId: 'recurrence.firstText'),
                ),
                DropdownMenuItem(
                  value: 2,
                  child: TomText(tomId: 'recurrence.secondText'),
                ),
                DropdownMenuItem(
                  value: 3,
                  child: TomText(tomId: 'recurrence.thirdText'),
                ),
                DropdownMenuItem(
                  value: 4,
                  child: TomText(tomId: 'recurrence.fourthText'),
                ),
                DropdownMenuItem(
                  value: -1,
                  child: TomText(tomId: 'recurrence.lastText'),
                ),
              ],
              onChanged: (value) => setState(() {
                if (value != null) _ordinal = value;
                _emit();
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TomDropdownButtonFormField<int>(
              key: const ValueKey('recurrence-ordinal-weekday'),
              isExpanded: true,
              tomId: 'recurrence.weekdayField',
              value: _ordinalWeekday,
              items: [
                for (final weekday in _weekdayCodes.keys)
                  DropdownMenuItem(
                    value: weekday,
                    child: TomText(
                      tomId: 'recurrence.weekdayText',
                      params: {'day': _dayOf(weekday)},
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                if (value != null) _ordinalWeekday = value;
                _emit();
              }),
            ),
          ),
        ],
      ),
  ];

  List<Widget> _endControls() => [
    TomDropdownButtonFormField<_EndMode>(
      key: const ValueKey('recurrence-end'),
      isExpanded: true,
      tomId: 'recurrence.endsField',
      value: _endMode,
      items: [
        DropdownMenuItem(
          value: _EndMode.never,
          child: TomText(tomId: 'recurrence.neverText'),
        ),
        DropdownMenuItem(
          value: _EndMode.count,
          child: TomText(tomId: 'recurrence.afterText'),
        ),
        DropdownMenuItem(
          value: _EndMode.until,
          child: TomText(tomId: 'recurrence.onDateText'),
        ),
      ],
      onChanged: (value) => setState(() {
        if (value != null) _endMode = value;
        _emit();
      }),
    ),
    if (_endMode == _EndMode.count)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          width: 200,
          child: TomTextFormField(
            key: const ValueKey('recurrence-count'),
            tomId: 'recurrence.countField',
            controller: _countController,
            keyboardType: TextInputType.number,
            onChanged: (text) {
              final n = int.tryParse(text);
              if (n == null || n < 1) return;
              setState(() {
                _count = n;
                _emit();
              });
            },
          ),
        ),
      ),
    if (_endMode == _EndMode.until)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TomDateField(
          key: const ValueKey('recurrence-until'),
          tomId: 'recurrence.untilField',
          // A day, not a moment: shown exactly as held.
          frame: CalendarTimeFrame.utc,
          value: _until,
          onChanged: (value) => setState(() {
            _until = value;
            _emit();
          }),
        ),
      ),
  ];
}
