/// An appointment editor over `tom_calendar_model`'s [CalendarAppointment].
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'alerts_field.dart';
import 'date_time_fields.dart';
import 'recurrence_field.dart';

/// Edits one appointment: title, all-day form, start/end, location,
/// description, a timed appointment's alerts, and — unless suppressed — its
/// recurrence rule.
///
/// The editor holds a **draft** and hands the finished appointment to
/// [onSubmit]; it writes nothing itself. Which list the result belongs in, and
/// whether it replaces a series or detaches one occurrence, is a question
/// the caller has already answered — the overlay would have to guess.
///
/// The all-day toggle routes through [CalendarAppointmentEditing.setAllDay], so
/// the one place that invents a wall clock stays the one place, and the shown
/// pickers switch between date-only and date+time as a consequence of the
/// stored form rather than as a parallel UI state.
///
/// Constructed under `tom_calendar_ui`'s scope: its words are the entries
/// `appointment.*` of `tom_calendar_ui_en.json`, and its fields and buttons
/// are graded as the elements `appointment.*` of `tom_calendar_ui_auth.json`
/// declare.
class TomAppointmentEditor extends TomStatefulWidget {
  TomAppointmentEditor({
    super.key,
    required this.initial,
    required this.onSubmit,
    this.onCancel,
    this.heading,
    required this.frame,
    this.showRecurrence = true,
    this.submitLabel,
  });

  /// The appointment to edit. Never mutated — the draft is a copy.
  final CalendarAppointment initial;

  /// The frame the reader's days and times are in — the app's
  /// clock's, which is the device's zone.
  final CalendarTimeFrame frame;

  final ValueChanged<CalendarAppointment> onSubmit;
  final VoidCallback? onCancel;

  /// The heading above the fields, in the caller's words; null shows the
  /// entry `appointment.headingText`.
  final String? heading;

  /// Whether the repeat control is offered.
  ///
  /// False when editing a **single occurrence** : the result is detached
  /// from its series and by definition does not recur, so a repeat control
  /// there would offer to create a second series out of an exception.
  final bool showRecurrence;

  /// The save button's label, in the caller's words; null shows the entry
  /// `appointment.saveButton`.
  final String? submitLabel;

  @override
  State<TomAppointmentEditor> createState() => _TomAppointmentEditorState();
}

class _TomAppointmentEditorState extends TomState<TomAppointmentEditor> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  final _formKey = GlobalKey<FormState>();
  late CalendarAppointment _draft;
  late final TextEditingController _title;
  late final TextEditingController _location;
  late final TextEditingController _description;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial.copy();
    _title = TextEditingController(text: _draft.title);
    _location = TextEditingController(text: _draft.location ?? '');
    _description = TextEditingController(text: _draft.description ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  void _setAllDay(bool allDay) => setState(() {
    // The day the user is reading is the device's.
    _draft = CalendarAppointmentEditing.setAllDay(
      _draft,
      allDay,
      frame: widget.frame,
    );
  });

  /// `end >= start`, in whichever form the draft is currently in.
  ///
  /// Checked against the *candidate* rather than the draft, because a field's
  /// validator runs on submit over text that may not have been committed yet.
  String? _endNotBefore(DateTime? candidate) {
    if (candidate == null) return null;
    if (candidate.isBefore(_draft.start)) {
      return _draft.allDay
          ? texts.text('appointment.lastDayBeforeFirstMessage.text')
          : texts.text('appointment.endBeforeStartMessage.text');
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    widget.onSubmit(
      CalendarAppointment(
        id: _draft.id,
        title: _title.text.trim(),
        allDay: _draft.allDay,
        start: _draft.start,
        end: _draft.end,
        description: _emptyToNull(_description.text),
        location: _emptyToNull(_location.text),
        createdIn: _draft.createdIn,
        recurrence: widget.showRecurrence ? _draft.recurrence : null,
        exceptions: widget.showRecurrence ? _draft.exceptions : const [],
        alerts: _draft.alerts,
      ),
    );
  }

  /// The model omits empty optional fields, so a field the user cleared must come
  /// back as absent rather than as `''` — otherwise clearing a description
  /// changes the bytes without changing the meaning.
  static String? _emptyToNull(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget buildContent(BuildContext context) {
    final heading = widget.heading;
    final headingStyle = Theme.of(context).textTheme.titleMedium;
    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('appointment-editor'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: heading == null
                ? TomText(tomId: 'appointment.headingText', style: headingStyle)
                : Text(heading, style: headingStyle),
          ),
          TomTextFormField(
            key: const ValueKey('appointment-title'),
            tomId: 'appointment.titleField',
            controller: _title,
            validator: (value) => (value ?? '').trim().isEmpty
                ? texts.text('appointment.titleRequiredMessage.text')
                : null,
          ),
          TomSwitchListTile(
            key: const ValueKey('appointment-allday'),
            tomId: 'appointment.allDayTile',
            contentPadding: EdgeInsets.zero,
            value: _draft.allDay,
            onChanged: _setAllDay,
          ),
          _instantRow(
            date: TomDateField(
              key: const ValueKey('appointment-start-date'),
              tomId: 'appointment.startDateField',
              value: _draft.start,
              onChanged: _setStart,
              frame: _dateFrame,
            ),
            time: _draft.allDay
                ? null
                : TomTimeField(
                    key: const ValueKey('appointment-start-time'),
                    tomId: 'appointment.startTimeField',
                    value: _draft.start,
                    onChanged: _setStart,
                    frame: widget.frame,
                  ),
          ),
          const SizedBox(height: 8),
          _instantRow(
            date: _draft.allDay
                ? TomDateField(
                    key: const ValueKey('appointment-end-date'),
                    tomId: 'appointment.lastDayField',
                    value: _draft.end,
                    onChanged: _setEnd,
                    validator: _endNotBefore,
                    frame: _dateFrame,
                  )
                : TomDateField(
                    key: const ValueKey('appointment-end-date'),
                    tomId: 'appointment.endDateField',
                    value: _draft.end,
                    onChanged: _setEnd,
                    validator: _endNotBefore,
                    frame: _dateFrame,
                  ),
            time: _draft.allDay
                ? null
                : TomTimeField(
                    key: const ValueKey('appointment-end-time'),
                    tomId: 'appointment.endTimeField',
                    value: _draft.end,
                    onChanged: _setEnd,
                    validator: _endNotBefore,
                    frame: widget.frame,
                  ),
          ),
          if (!_draft.allDay)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              // The fields above are the device's clock. This is the same
              // moment as everyone else reads it.
              child: Text(
                calendarDescribeTimes(_draft, local: widget.frame),
                key: const ValueKey('appointment-times'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 8),
          TomTextFormField(
            key: const ValueKey('appointment-location'),
            tomId: 'appointment.locationField',
            controller: _location,
          ),
          TomTextFormField(
            key: const ValueKey('appointment-description'),
            tomId: 'appointment.descriptionField',
            controller: _description,
            minLines: 2,
            maxLines: 4,
          ),
          // An alert rings before a start on the clock; an all-day appointment
          // has none, and keeps the alerts it had for when it is timed again.
          if (!_draft.allDay) ...[
            const SizedBox(height: 8),
            TomAlertsField(
              value: _draft.alerts,
              onChanged: (value) => _draft.alerts = value,
            ),
          ],
          if (widget.showRecurrence) ...[
            const SizedBox(height: 16),
            TomRecurrenceField(
              // Rebuilt from scratch when the form flips, because `UNTIL` has
              // to change value type with it (RFC 5545 ties it to `DTSTART`).
              //
              // And when the start crosses midnight in one frame and not the
              // other, because the days the rule names are shown in the
              // reader's frame and stored in UTC.
              key: ValueKey(
                'recurrence-${_draft.allDay}-'
                '${_draft.allDay ? 0 : widget.frame.dayShift(_draft.start)}',
              ),
              value: _draft.recurrence,
              allDay: _draft.allDay,
              seriesStart: _draft.start,
              frame: widget.frame,
              onChanged: (value) => setState(() => _draft.recurrence = value),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TomTextButton(
                key: const ValueKey('appointment-cancel'),
                tomId: 'appointment.cancelButton',
                onPressed: widget.onCancel,
              ),
              const SizedBox(width: 8),
              TomFilledButton(
                key: const ValueKey('appointment-save'),
                tomId: 'appointment.saveButton',
                label: widget.submitLabel,
                onPressed: _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// An all-day value is timezone-free, so it is shown exactly as stored.
  /// Everything else is a point in time and is shown in the reader's frame.
  CalendarTimeFrame get _dateFrame =>
      _draft.allDay ? CalendarTimeFrame.utc : widget.frame;

  void _setStart(DateTime value) => setState(() => _draft.start = value);

  void _setEnd(DateTime value) => setState(() => _draft.end = value);

  /// A date field, plus a time field when the draft is timed.
  ///
  /// The two edit disjoint halves of the same instant, so there is no third
  /// combined value to keep in step: whichever field changed composes its half
  /// onto the other's.
  Widget _instantRow({required Widget date, Widget? time}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 3, child: date),
      if (time != null) ...[
        const SizedBox(width: 8),
        Expanded(flex: 2, child: time),
      ],
    ],
  );
}

/// Shows [TomAppointmentEditor] in a dialog, returning the edited
/// appointment or `null` when the user cancelled.
///
/// [heading] and [submitLabel] are the caller's words; null shows the
/// editor's own (`appointment.headingText`, `appointment.saveButton`).
Future<CalendarAppointment?> showTomAppointmentEditor(
  BuildContext context, {
  required CalendarAppointment initial,
  required CalendarTimeFrame frame,
  String? heading,
  bool showRecurrence = true,
  String? submitLabel,
}) {
  // The editor reads its words under the scope it is shown from: the scope
  // the application mounts `tom_calendar_ui` under.
  final scope = TomScope.current;
  return showDialog<CalendarAppointment>(
    context: context,
    builder: (context) => scope.runInScope(
      () => Dialog(
        key: const ValueKey('appointment-dialog'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TomAppointmentEditor(
              initial: initial,
              frame: frame,
              heading: heading,
              showRecurrence: showRecurrence,
              submitLabel: submitLabel,
              onSubmit: (appointment) => Navigator.of(context).pop(appointment),
              onCancel: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    ),
  );
}
