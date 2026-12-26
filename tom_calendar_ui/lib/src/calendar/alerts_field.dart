/// The alerts of an appointment (D9 §2): its own, or the reader's default.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// Edits an appointment's alerts: up to [CalendarAlertLead.maxAlerts], each
/// some minutes, hours or days before the start.
///
/// The switch says whether the appointment has alerts of its own. Off, the
/// value is null and the application's default rings (a setting of its
/// own); on, the rows are the appointment's, and none at all rings nothing.
///
/// Constructed under `tom_calendar_ui`'s scope: its words are the entries
/// `alerts.*` of `tom_calendar_ui_en.json`, and its controls are graded as
/// the elements `alerts.*` of `tom_calendar_ui_auth.json` declare.
class TomAlertsField extends TomStatefulWidget {
  TomAlertsField({super.key, required this.value, required this.onChanged});

  /// The alerts; null for the default.
  final List<CalendarAlertLead>? value;

  final ValueChanged<List<CalendarAlertLead>?> onChanged;

  @override
  State<TomAlertsField> createState() => _TomAlertsFieldState();
}

class _TomAlertsFieldState extends TomState<TomAlertsField> {
  late final TomTexts texts = TomTexts(widget.constructionScope);

  /// The rows as edited: an amount the user is typing may be no lead yet,
  /// so the rows keep their text and unit and emit what reads.
  final List<(TextEditingController, CalendarAlertUnit)> _rows = [];
  late bool _own = widget.value != null;

  @override
  void initState() {
    super.initState();
    for (final lead in widget.value ?? const <CalendarAlertLead>[]) {
      _rows.add((TextEditingController(text: '${lead.amount}'), lead.unit));
    }
  }

  @override
  void dispose() {
    for (final (controller, _) in _rows) {
      controller.dispose();
    }
    super.dispose();
  }

  /// The leads the rows read as; a row whose amount is no number is left out
  /// (its validator says so).
  List<CalendarAlertLead> get _leads => [
    for (final (controller, unit) in _rows)
      if (_amount(controller.text) case final amount?)
        CalendarAlertLead(amount, unit),
  ];

  static int? _amount(String text) {
    final n = int.tryParse(text.trim());
    return n == null || n < 0 || n > CalendarAlertLead.maxAmount ? null : n;
  }

  void _emit() => widget.onChanged(_own ? _leads : null);

  void _setOwn(bool own) => setState(() {
    _own = own;
    if (own && _rows.isEmpty) {
      final first = CalendarAlertLead.tenMinutes;
      _rows.add((TextEditingController(text: '${first.amount}'), first.unit));
    }
    _emit();
  });

  void _add() => setState(() {
    _rows.add((TextEditingController(text: '1'), CalendarAlertUnit.hours));
    _emit();
  });

  void _remove(int index) => setState(() {
    _rows.removeAt(index).$1.dispose();
    _emit();
  });

  void _setUnit(int index, CalendarAlertUnit unit) => setState(() {
    _rows[index] = (_rows[index].$1, unit);
    _emit();
  });

  @override
  Widget buildContent(BuildContext context) => Column(
    key: const ValueKey('alerts-field'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      TomSwitchListTile(
        key: const ValueKey('alerts-own'),
        tomId: 'alerts.ownTile',
        contentPadding: EdgeInsets.zero,
        value: _own,
        onChanged: _setOwn,
      ),
      if (!_own)
        TomText(
          key: const ValueKey('alerts-default'),
          tomId: 'alerts.defaultText',
          style: Theme.of(context).textTheme.bodySmall,
        )
      else ...[
        if (_rows.isEmpty)
          TomText(
            key: const ValueKey('alerts-none'),
            tomId: 'alerts.noneText',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        for (final (index, row) in _rows.indexed) _row(index, row),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TomTextButton(
            key: const ValueKey('alerts-add'),
            tomId: 'alerts.addButton',
            onPressed: _rows.length < CalendarAlertLead.maxAlerts ? _add : null,
          ),
        ),
      ],
    ],
  );

  Widget _row(int index, (TextEditingController, CalendarAlertUnit) row) {
    final (controller, unit) = row;
    return Padding(
      key: ValueKey('alerts-row-$index'),
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: TomTextFormField(
              key: ValueKey('alerts-amount-$index'),
              tomId: 'alerts.amountField',
              controller: controller,
              keyboardType: TextInputType.number,
              validator: (text) => _amount(text ?? '') == null
                  ? texts.text(
                      'alerts.amountMessage.text',
                      params: {'max': CalendarAlertLead.maxAmount},
                    )
                  : null,
              onChanged: (_) => _emit(),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TomDropdownButtonFormField<CalendarAlertUnit>(
              key: ValueKey('alerts-unit-$index'),
              isExpanded: true,
              tomId: 'alerts.unitField',
              value: unit,
              items: [
                DropdownMenuItem(
                  value: CalendarAlertUnit.minutes,
                  child: TomText(tomId: 'alerts.minutesText'),
                ),
                DropdownMenuItem(
                  value: CalendarAlertUnit.hours,
                  child: TomText(tomId: 'alerts.hoursText'),
                ),
                DropdownMenuItem(
                  value: CalendarAlertUnit.days,
                  child: TomText(tomId: 'alerts.daysText'),
                ),
              ],
              onChanged: (value) {
                if (value != null) _setUnit(index, value);
              },
            ),
          ),
          TomIconButton(
            key: ValueKey('alerts-remove-$index'),
            tomId: 'alerts.removeIconButton',
            icon: const Icon(Icons.close),
            onPressed: () => _remove(index),
          ),
        ],
      ),
    );
  }
}
