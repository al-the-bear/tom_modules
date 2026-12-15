/// The widget key one occurrence carries in a calendar's day list.
library;

import 'package:flutter/widgets.dart';

/// The widget key an occurrence of [appointmentId] starting at
/// [occurrenceStart] carries — the one definition, shared by the view and by
/// anything looking a row up.
///
/// Two occurrences of one recurring series can land on the same day, so the
/// appointment id alone does not identify a row in a day list.
ValueKey<String> tomCalendarEventKey(
  String appointmentId,
  DateTime occurrenceStart,
) => ValueKey(
  'event-$appointmentId@${occurrenceStart.toUtc().toIso8601String()}',
);
