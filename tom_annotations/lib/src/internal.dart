/// Small helpers the module's files share. Not exported.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';

/// Whether [value] has the shape of a UUID — what a comment id is.
bool isUuid(String value) => _uuidShape.hasMatch(value);

final _uuidShape = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// [name] inside [folder]: a `git:` folder ending in `::` takes the name
/// directly, every other folder after one `/`.
String joinLocator(String folder, String name) {
  if (folder.isEmpty) return name;
  if (folder.endsWith('::')) return '$folder$name';
  final trimmed = folder.endsWith('/')
      ? folder.substring(0, folder.length - 1)
      : folder;
  return '$trimmed/$name';
}

/// A `git:` locator cut where it divides: the repository and branch before
/// `::`, the path inside it after. Null for any other locator.
///
/// The cut is at `::` because the repository is a URL, with `/` everywhere in
/// it; `::` never occurs in a URL.
({String repository, String path})? gitLocatorParts(String locator) {
  if (!locator.startsWith('git:')) return null;
  final split = locator.lastIndexOf('::');
  if (split < 0) return null;
  return (
    repository: locator.substring(0, split),
    path: locator.substring(split + 2),
  );
}

/// [appointments] in the order a bucket stores them: by start, then id, so
/// every write of the same set is byte-identical.
List<CalendarAppointment> sortedAppointments(
  Iterable<CalendarAppointment> appointments,
) {
  final sorted = List.of(appointments);
  sorted.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  });
  return sorted;
}
