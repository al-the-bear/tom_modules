/// The words of `tom_calendar_model` (the workspace guideline `i18n.md`).
///
/// The package is pure Dart and words its sentences — an appointment's
/// times, a repeat rule, the iCalendar import warnings — from
/// `lib/resources/tom_calendar_model_en.json`, read with Tom Core's
/// [TomTexts] under the package's top-level scope, where every application
/// mounts it ([calendarModelScope]). A caller that has its own texts passes
/// them.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomScopeBase, TomTextResourceProvider, TomTexts;

/// The package's name: the scope its texts are mounted and read under.
const calendarModelPackage = 'tom_calendar_model';

/// The package's top-level scope, directly under the root.
final TomScope calendarModelScope = TomScopeBase(
  scopeId: calendarModelPackage,
  parentScope: TomScope.defaultScope,
);

/// Reads the package's texts.
///
/// From the texts given; else from the application's, under
/// [calendarModelScope]; else — no text resources installed, a script's
/// worker or a tool run by hand — the id under the package with its
/// parameters (`tom_calendar_model.times.allDayText.label (from: …)`), so
/// what is missing is still named.
class CalendarModelWords {
  /// Words read from [texts] when given.
  CalendarModelWords([this._texts]);

  final TomTexts? _texts;

  /// The text of [id] rendered with [params].
  String text(String id, {Map<String, Object?>? params}) {
    final texts = _texts;
    if (texts != null) return texts.text(id, params: params);
    // Checked first, so a caller without texts (an isolate, a tool) touches
    // no scope machinery at all.
    if (!TomTextResourceProvider.isAppResourceProviderInstalled) {
      final shown = [
        for (final MapEntry(:key, :value) in (params ?? const {}).entries)
          if (value != null) '$key: $value',
      ];
      final path = '$calendarModelPackage.$id';
      return shown.isEmpty ? path : '$path (${shown.join(', ')})';
    }
    return TomTexts(calendarModelScope).text(id, params: params);
  }
}
