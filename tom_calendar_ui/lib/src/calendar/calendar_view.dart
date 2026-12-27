/// The calendar view: a month, two-week or week grid over a host's
/// appointments, the selected day's list, and editing in place.
///
/// The view keeps no appointments of its own. Its host answers the
/// occurrences of a day ([TomCalendarView.occurrencesOn]) and stores what
/// each edit asks for: one transform of its appointment list, under a label,
/// so each edit is one write and one undo entry. Opening an occurrence the
/// host cannot edit here — one kept elsewhere, or every one of a read-only
/// view — is the host's ([TomCalendarView.onOpen]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:tom_ui_support/tom_ui_support.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthorization, TomResourceContext, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:uuid/uuid.dart';

import 'appointment_editor.dart';
import 'calendar_event_key.dart';
import 'calendar_theme.dart';

/// One occurrence a calendar shows on a day.
class TomCalendarOccurrence {
  const TomCalendarOccurrence({
    required this.appointment,
    this.series,
    this.editable = false,
    this.shared = false,
    this.data,
  });

  /// The occurrence: for a series, its start is this occurrence's.
  final CalendarAppointment appointment;

  /// The appointment it is an occurrence of, as stored; null when unknown.
  final CalendarAppointment? series;

  /// Whether the host can write it through [TomCalendarView.onEdit]: false
  /// for an appointment kept elsewhere, which opens instead.
  final bool editable;

  /// Whether it comes from somewhere shared rather than the host's own list
  /// (drawn with a people icon).
  final bool shared;

  /// The host's own data for it.
  final Object? data;

  /// The widget key of its day-list row.
  ValueKey<String> get key =>
      tomCalendarEventKey(appointment.id, appointment.start);

  /// Whether its series carries a rule outside the interpreted subset: it is
  /// shown once and kept as written.
  bool get hasCustomRule =>
      series != null &&
      series!.recurrence != null &&
      series!.recurrenceRule == null;
}

/// One edit of a host's appointment list: [transform] applied to the list as
/// stored, recorded under [label].
typedef TomCalendarEdit = void Function(
  String label,
  List<CalendarAppointment> Function(List<CalendarAppointment> current)
  transform,
);

/// What a host does through a calendar that is not a callback of its own:
/// adding an appointment on the selected day, for a host that offers it in a
/// menu of its own.
class TomCalendarController {
  _TomCalendarViewState? _state;

  /// Whether the calendar can add an appointment now.
  bool get canAdd => _state?._canEdit ?? false;

  /// Opens the editor for a new appointment on the selected day.
  Future<void> addAppointment() =>
      _state?._addOnSelected() ?? Future<void>.value();
}

/// What an occurrence menu can do to an occurrence.
enum _OccurrenceAction {
  editOccurrence,
  deleteOccurrence,
  editSeries,
  deleteSeries,
}

/// The calendar: the format buttons, the grid and the selected day's list.
///
/// With [onEdit], tapping an empty day creates an appointment on it, tapping
/// a standalone appointment opens the appointment editor, tapping an
/// occurrence of a series opens the four-action menu (edit or delete this
/// occurrence or all of them), and each day-list row carries the same menu.
/// A series whose rule is outside the interpreted subset shows the
/// custom-recurrence badge in the day list and on the grid, so the reader sees
/// why it appears only once.
///
/// Days are read in [clock]'s frame: the grid opens on its today, a grid
/// square is the date it shows, and a new appointment starts at the default
/// hour of that frame.
class TomCalendarView extends TomStatefulWidget {
  TomCalendarView({
    super.key,
    required this.occurrencesOn,
    this.onEdit,
    this.onOpen,
    this.onSelect,
    this.readOnly = false,
    this.clock = CalendarClock.system,
    this.newAppointmentId,
    this.controller,
    this.focusedDay,
  });

  /// The day the grid shows and selects, a date in [clock]'s frame; null:
  /// today. A host with a date picker of its own moves the grid with it:
  /// another date given later moves the grid there.
  final DateTime? focusedDay;

  /// The least height the view fills. A bounded height below it is treated as
  /// no bound: the view takes its natural height inside a scroll view, since
  /// the format row and a six-week month grid need about this much before the
  /// day list gets a line.
  static const double minimumFillHeight = 480;

  /// The occurrences on a day, a date in [clock]'s frame (its fields are the
  /// date, not a moment).
  final List<TomCalendarOccurrence> Function(DateTime day) occurrencesOn;

  /// Stores one edit; null: nothing is edited here.
  final TomCalendarEdit? onEdit;

  /// Opens an occurrence this view does not edit.
  final ValueChanged<TomCalendarOccurrence>? onOpen;

  /// The occurrence the user is on, whenever one is tapped.
  final ValueChanged<TomCalendarOccurrence>? onSelect;

  /// No editing affordance at all. A grade below `full` of
  /// `calendar.calendarView` makes the view read-only too.
  final bool readOnly;

  /// What today is and whose days the grid, the list and the editor read.
  final CalendarClock clock;

  /// Mints the id of a created or detached appointment; default a UUID v4.
  final String Function()? newAppointmentId;

  final TomCalendarController? controller;

  @override
  State<TomCalendarView> createState() => _TomCalendarViewState();
}

/// The view's state, with its navigation readable by a test.
abstract class TomCalendarViewState extends TomState<TomCalendarView> {
  /// The format shown.
  @visibleForTesting
  CalendarFormat get calendarFormat;

  /// The day the grid shows.
  @visibleForTesting
  DateTime get focusedDay;

  /// The selected day, if any.
  @visibleForTesting
  DateTime? get selectedDay;
}

class _TomCalendarViewState extends TomCalendarViewState {
  static final DateTime _firstDay = DateTime.utc(2000, 1, 1);
  static final DateTime _lastDay = DateTime.utc(2100, 12, 31);

  /// The texts outside widgets: history labels and editor headings.
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// The element whose grade governs editing.
  late final String _viewPath = TomCtr.resolvePath(
    'calendar.calendarView',
    widget.constructionScope,
  )!;

  late DateTime _focusedDay;
  DateTime? _selectedDay;
  CalendarFormat _calendarFormat = CalendarFormat.month;

  @override
  CalendarFormat get calendarFormat => _calendarFormat;
  @override
  DateTime get focusedDay => _focusedDay;
  @override
  DateTime? get selectedDay => _selectedDay;

  bool get _canEdit =>
      !widget.readOnly &&
      widget.onEdit != null &&
      TomAuthorization.resolveAuth(_viewPath).isInteractive;

  @override
  void initState() {
    super.initState();
    // The grid's days are calendar days the user reads, so they are held as
    // dates in the clock's frame. Stored instants stay UTC.
    final today = widget.focusedDay ?? widget.clock.today();
    _focusedDay = DateTime(today.year, today.month, today.day);
    _selectedDay = _focusedDay;
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(TomCalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final day = widget.focusedDay;
    if (day != null && !DateUtils.isSameDay(day, oldWidget.focusedDay)) {
      _focusedDay = DateTime(day.year, day.month, day.day);
      _selectedDay = _focusedDay;
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      if (identical(oldWidget.controller?._state, this)) {
        oldWidget.controller!._state = null;
      }
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (identical(widget.controller?._state, this)) {
      widget.controller!._state = null;
    }
    super.dispose();
  }

  /// The occurrences of one square of the grid. The grid names a square by a
  /// date and hands it over as a UTC midnight, which read as a moment is the
  /// evening before west of UTC; so the fields are taken as the date they are.
  List<TomCalendarOccurrence> _onSquare(DateTime day) =>
      widget.occurrencesOn(DateTime(day.year, day.month, day.day));

  String _mintId() => widget.newAppointmentId?.call() ?? const Uuid().v4();

  void _edit(
    String label,
    List<CalendarAppointment> Function(List<CalendarAppointment> current)
    transform,
  ) {
    if (!_canEdit) return;
    widget.onEdit!(label, transform);
  }

  Future<void> _addOnSelected() =>
      _createAppointment(_selectedDay ?? _focusedDay);

  /// Creates an appointment on [day]: 09:00 where the user is, not 09:00Z.
  Future<void> _createAppointment(DateTime day) async {
    if (!_canEdit) return;
    final frame = widget.clock.frame;
    final start = frame.instant(
      day.year,
      day.month,
      day.day,
      CalendarAppointmentEditing.defaultStartHour,
    );
    final draft = await widget.constructionScope.runInScope(
      () => showTomAppointmentEditor(
        context,
        initial: CalendarAppointment(
          id: _mintId(),
          // A blank title cannot be saved, so a new event opens with a
          // placeholder rather than a form that refuses its own initial state.
          title: texts.text('editor.newTitleMessage.text'),
          start: start,
          end: start.add(const Duration(hours: 1)),
          // Where it is created is here, and now is when that is known.
          createdIn: CalendarAppointment.encodeOffset(frame.offsetAt(start)),
        ),
        frame: frame,
        heading: texts.text('editor.newHeadingMessage.text'),
        submitLabel: texts.text('editor.createMessage.text'),
      ),
    );
    if (draft == null || !mounted) return;
    _edit(
      texts.text('history.addAppointmentMessage.text'),
      (current) => [...current, draft],
    );
  }

  Future<void> _runAction(
    _OccurrenceAction action,
    TomCalendarOccurrence occurrence,
  ) async {
    final series = occurrence.series;
    if (!occurrence.editable || series == null) return;
    final id = occurrence.appointment.id;
    final occurrenceStart = occurrence.appointment.start;
    final frame = widget.clock.frame;

    switch (action) {
      case _OccurrenceAction.deleteOccurrence:
        _edit(
          texts.text('history.deleteOccurrenceMessage.text'),
          (current) => CalendarOccurrenceEdit.deleteOccurrence(
            current,
            appointmentId: id,
            occurrenceStart: occurrenceStart,
          ),
        );
      case _OccurrenceAction.deleteSeries:
        _edit(
          texts.text('history.deleteAppointmentMessage.text'),
          (current) =>
              CalendarOccurrenceEdit.deleteSeries(current, appointmentId: id),
        );
      case _OccurrenceAction.editOccurrence:
        final edited = await widget.constructionScope.runInScope(
          () => showTomAppointmentEditor(
            context,
            initial: occurrence.appointment,
            frame: frame,
            heading: texts.text('editor.occurrenceHeadingMessage.text'),
            // A detached occurrence does not recur, so a repeat control would
            // offer to split a second series out of an exception.
            showRecurrence: false,
          ),
        );
        if (edited == null || !mounted) return;
        final newId = _mintId();
        _edit(
          texts.text('history.editOccurrenceMessage.text'),
          (current) => CalendarOccurrenceEdit.detachOccurrence(
            current,
            appointmentId: id,
            occurrenceStart: occurrenceStart,
            edited: edited,
            newId: newId,
          ),
        );
      case _OccurrenceAction.editSeries:
        final edited = await widget.constructionScope.runInScope(
          () => showTomAppointmentEditor(
            context,
            initial: series,
            frame: frame,
            heading: series.recurrence == null
                ? texts.text('editor.appointmentHeadingMessage.text')
                : texts.text('editor.seriesHeadingMessage.text'),
          ),
        );
        if (edited == null || !mounted) return;
        _edit(
          texts.text('history.editAppointmentMessage.text'),
          (current) => CalendarOccurrenceEdit.replaceSeries(
            current,
            appointmentId: id,
            edited: edited,
            frame: frame,
          ),
        );
    }
  }

  // ── view ────────────────────────────────────────────────────────────────

  @override
  Widget buildContent(BuildContext context) {
    if (!TomAuthorization.resolveAuth(_viewPath).isVisible) {
      return const SizedBox.shrink();
    }
    final canEdit = _canEdit;
    final dayOccurrences = _selectedDay == null
        ? const <TomCalendarOccurrence>[]
        : _onSquare(_selectedDay!);
    final theme = Theme.of(context);
    final scope = TomScope.current;
    // A body that fills has to say what it does when nothing bounds it. A host
    // that lays the view out inside a `Column` hands it an unbounded height,
    // where an `Expanded` is an assertion during layout; so the decision is
    // made here: fill when there is something to fill, and fall back to a
    // fixed slice of the day list when there is not. A bottom closer than the
    // calendar itself needs is not one it can fill: below
    // [TomCalendarView.minimumFillHeight] the view takes its natural height
    // and scrolls.
    return LayoutBuilder(
      builder: (context, constraints) => scope.runInScope(() {
        final height = constraints.maxHeight;
        final bounded =
            height.isFinite && height >= TomCalendarView.minimumFillHeight;
        final column = Semantics(
          label: TomCtr.text(_viewPath, 'title'),
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A wrap and not a row: in a narrow place the controls go to a
              // second line rather than off the edge.
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  if (canEdit)
                    TomIconButton(
                      key: const ValueKey('calendar-add'),
                      tomId: 'calendar.addIconButton',
                      icon: const Icon(Icons.event_outlined),
                      onPressed: () => unawaited(_addOnSelected()),
                    ),
                  _formatButton(CalendarFormat.month),
                  _formatButton(CalendarFormat.twoWeeks),
                  _formatButton(CalendarFormat.week),
                ],
              ),
              // table_calendar is built on the in-SDK Material library.
              TomLegacyMaterialHost(
                child: TableCalendar<TomCalendarOccurrence>(
                  firstDay: _firstDay,
                  lastDay: _lastDay,
                  focusedDay: _focusedDay,
                  calendarFormat: _calendarFormat,
                  // Every colour from the scheme; month and weekday names in
                  // the reader's language, the one the texts are rendered in.
                  locale: tomCalendarLocale(),
                  headerStyle: tomCalendarHeaderStyle(theme),
                  calendarStyle: tomCalendarStyle(theme),
                  daysOfWeekStyle: tomCalendarDaysOfWeekStyle(theme),
                  selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                  eventLoader: _onSquare,
                  onDaySelected: _onDaySelected,
                  calendarBuilders: CalendarBuilders(
                    singleMarkerBuilder: (context, day, occurrence) =>
                        scope.runInScope(() => _marker(context, occurrence)),
                  ),
                  onFormatChanged: (format) =>
                      setState(() => _calendarFormat = format),
                  onPageChanged: (focusedDay) => _focusedDay = focusedDay,
                ),
              ),
              // The selected day's list: tapping a row edits or opens it, and
              // the trailing menu carries the occurrence actions.
              _dayList(
                bounded: bounded,
                child: ListView(
                  // Shrink-wrapped when unbounded so the list takes only what
                  // it needs; still scrollable, because `_dayList` caps it.
                  shrinkWrap: !bounded,
                  children: [
                    for (final occurrence in dayOccurrences)
                      _row(occurrence, canEdit),
                  ],
                ),
              ),
            ],
          ),
        );
        return bounded || !height.isFinite
            ? column
            : SingleChildScrollView(child: column);
      }),
    );
  }

  Widget _formatButton(CalendarFormat format) {
    // The button's own label style with the weight changed: a bare
    // `TextStyle` would replace it and lose the theme's font.
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontWeight: _calendarFormat == format
          ? FontWeight.bold
          : FontWeight.normal,
    );
    void select() => setState(() => _calendarFormat = format);
    return switch (format) {
      CalendarFormat.month => TomTextButton(
        key: const ValueKey('format-month'),
        tomId: 'calendar.monthButton',
        style: TextButton.styleFrom(textStyle: style),
        onPressed: select,
      ),
      CalendarFormat.twoWeeks => TomTextButton(
        key: const ValueKey('format-twoWeeks'),
        tomId: 'calendar.twoWeeksButton',
        style: TextButton.styleFrom(textStyle: style),
        onPressed: select,
      ),
      CalendarFormat.week => TomTextButton(
        key: const ValueKey('format-week'),
        tomId: 'calendar.weekButton',
        style: TextButton.styleFrom(textStyle: style),
        onPressed: select,
      ),
    };
  }

  Widget _row(TomCalendarOccurrence occurrence, bool canEdit) => Builder(
    key: occurrence.key,
    // The builder runs outside the zone: the scope is entered again so the
    // badge reads its texts under the view's path.
    builder: (tileContext) => widget.constructionScope.runInScope(
      () => _tile(occurrence, canEdit, tileContext),
    ),
  );

  Widget _tile(
    TomCalendarOccurrence occurrence,
    bool canEdit,
    BuildContext tileContext,
  ) => ListTile(
    dense: true,
    leading: Icon(occurrence.shared ? Icons.people_outline : Icons.event),
    title: occurrence.hasCustomRule
        ? Row(
            children: [
              Flexible(child: Text(occurrence.appointment.title)),
              const SizedBox(width: 6),
              _customBadge(occurrence),
            ],
          )
        : Text(occurrence.appointment.title),
    subtitle: Text(
      calendarDescribeTimes(occurrence.appointment, local: widget.clock.frame),
    ),
    trailing: canEdit && occurrence.editable && occurrence.series != null
        ? _occurrenceMenu(occurrence)
        : null,
    onTap: () => unawaited(_activate(occurrence, tileContext, canEdit)),
  );

  /// Wraps the day list so it fills the remaining height when there is one,
  /// and takes at most a slice when there is not: an embedded calendar is one
  /// element of a host's flow, and a day with forty appointments must not
  /// push the rest off the page.
  Widget _dayList({required bool bounded, required Widget child}) => bounded
      ? Expanded(child: child)
      : ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: child,
        );

  Widget _occurrenceMenu(TomCalendarOccurrence occurrence) {
    final repeats = occurrence.series!.recurrence != null;
    return TomPopupMenuButton<_OccurrenceAction>(
      key: ValueKey('occurrence-menu-${occurrence.key.value}'),
      tomId: 'occurrence.actionsSelect',
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => unawaited(_runAction(action, occurrence)),
      itemBuilder: (context) => _occurrenceItems(repeats),
    );
  }

  /// Four actions for an occurrence of a series, two (edit, delete) for a
  /// standalone appointment.
  List<PopupMenuEntry<_OccurrenceAction>> _occurrenceItems(bool repeats) =>
      widget.constructionScope.runInScope(
        () => [
          if (repeats) ...[
            TomPopupMenuItem(
              key: const ValueKey('occurrence-edit-one'),
              tomId: 'occurrence.editOneMenuItem',
              value: _OccurrenceAction.editOccurrence,
              child: TomText(tomId: 'occurrence.editOneMenuItem'),
            ),
            TomPopupMenuItem(
              key: const ValueKey('occurrence-delete-one'),
              tomId: 'occurrence.deleteOneMenuItem',
              value: _OccurrenceAction.deleteOccurrence,
              child: TomText(tomId: 'occurrence.deleteOneMenuItem'),
            ),
            const PopupMenuDivider(),
            TomPopupMenuItem(
              key: const ValueKey('occurrence-edit-series'),
              tomId: 'occurrence.editAllMenuItem',
              value: _OccurrenceAction.editSeries,
              child: TomText(tomId: 'occurrence.editAllMenuItem'),
            ),
            TomPopupMenuItem(
              key: const ValueKey('occurrence-delete-series'),
              tomId: 'occurrence.deleteAllMenuItem',
              value: _OccurrenceAction.deleteSeries,
              child: TomText(tomId: 'occurrence.deleteAllMenuItem'),
            ),
          ] else ...[
            TomPopupMenuItem(
              key: const ValueKey('occurrence-edit-series'),
              tomId: 'occurrence.editMenuItem',
              value: _OccurrenceAction.editSeries,
              child: TomText(tomId: 'occurrence.editMenuItem'),
            ),
            TomPopupMenuItem(
              key: const ValueKey('occurrence-delete-series'),
              tomId: 'occurrence.deleteMenuItem',
              value: _OccurrenceAction.deleteSeries,
              child: TomText(tomId: 'occurrence.deleteMenuItem'),
            ),
          ],
        ],
      );

  /// What tapping a day-list row does. An occurrence this view can write: a
  /// standalone appointment opens the appointment editor, and an occurrence of
  /// a series opens the four-action menu at the row — "edit" alone would have
  /// to guess whether the user meant the occurrence or the series. Any other
  /// occurrence opens through the host.
  Future<void> _activate(
    TomCalendarOccurrence occurrence,
    BuildContext anchor,
    bool canEdit,
  ) async {
    widget.onSelect?.call(occurrence);
    final series = occurrence.series;
    if (!canEdit || !occurrence.editable || series == null) {
      widget.onOpen?.call(occurrence);
      return;
    }
    if (series.recurrence == null) {
      await _runAction(_OccurrenceAction.editSeries, occurrence);
      return;
    }
    final action = await showMenu<_OccurrenceAction>(
      context: context,
      position: _menuPosition(anchor),
      items: _occurrenceItems(true),
    );
    if (action == null || !mounted) return;
    await _runAction(action, occurrence);
  }

  /// The rectangle of [anchor] in the overlay, for a menu opened at it.
  RelativeRect _menuPosition(BuildContext anchor) {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final box = anchor.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return RelativeRect.fromSize(Rect.zero, overlay.size);
    }
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = box.localToGlobal(
      box.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    return RelativeRect.fromRect(
      Rect.fromPoints(topLeft, bottomRight),
      Offset.zero & overlay.size,
    );
  }

  /// A tap on a grid square selects it; on an empty square of a view that can
  /// write, it also creates an appointment there.
  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    setState(() {
      _selectedDay = selectedDay;
      _focusedDay = focusedDay;
    });
    if (_canEdit && _onSquare(selectedDay).isEmpty) {
      unawaited(_createAppointment(selectedDay));
    }
  }

  /// The day-list form of the custom-recurrence badge — the same sign the
  /// editor shows.
  Widget _customBadge(TomCalendarOccurrence occurrence) => TomTooltip(
    tomId: 'calendar.customRecurrenceTooltip',
    child: TomChip(
      key: ValueKey('custom-recurrence-${occurrence.key.value}'),
      tomId: 'calendar.customRecurrenceChip',
      avatar: const Icon(Icons.repeat, size: 14),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelStyle: Theme.of(context).textTheme.labelSmall,
    ),
  );

  /// A grid marker: the default dot, or — for a series with a custom rule —
  /// the repeat sign of the badge.
  Widget? _marker(BuildContext context, TomCalendarOccurrence occurrence) {
    if (!occurrence.hasCustomRule) return null;
    return TomIcon(
      icon: Icons.repeat,
      key: ValueKey('grid-custom-recurrence-${occurrence.key.value}'),
      tomId: 'calendar.customRecurrenceIcon',
      size: 10,
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

/// The locale the grid names months and weekdays in: the reader's language
/// and country from [TomResourceContext.current] (`de_CH`), else the language
/// alone, else English — the same choice Tom Core's date functions make, so
/// the grid speaks the language its texts are rendered in.
String tomCalendarLocale() {
  // Loads every locale's date symbols; the data is compiled in, so they are
  // there when this returns.
  unawaited(initializeDateFormatting());
  final context = TomResourceContext.current;
  final country = context.country;
  final wanted = country == null
      ? context.language
      : '${context.language}_$country';
  return Intl.verifiedLocale(
    wanted,
    DateFormat.localeExists,
    onFailure: (_) => Intl.verifiedLocale(
      context.language,
      DateFormat.localeExists,
      onFailure: (_) => 'en',
    )!,
  )!;
}
