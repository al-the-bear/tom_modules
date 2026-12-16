/// The keys of an item extension (`people`, `mail`, `issue`) that this model
/// does not know: kept as written and written back after the known keys,
/// sorted by code point, so a field a later minor adds survives a writer
/// that predates it (webwork D1 §3.5).
library;

/// The entries of [map] whose keys are not among [known], each value deeply
/// copied.
Map<String, Object?> tomExtensionUnknownFields(
  Map<dynamic, dynamic> map,
  List<String> known,
) => {
  for (final MapEntry(:key, :value) in map.entries)
    if (!known.contains('$key')) '$key': tomExtensionCopyValue(value),
};

/// [unknown] as it is written: its keys sorted by code point, its values
/// deeply copied.
Map<String, Object?> tomExtensionWrittenUnknown(Map<String, Object?> unknown) {
  final keys = unknown.keys.toList()..sort(tomCompareCodePoints);
  return {for (final key in keys) key: tomExtensionCopyValue(unknown[key])};
}

/// Orders two strings by their Unicode code points (not UTF-16 code units,
/// which order a character above U+FFFF before U+E000).
int tomCompareCodePoints(String a, String b) {
  final ra = a.runes.iterator;
  final rb = b.runes.iterator;
  while (true) {
    final hasA = ra.moveNext();
    final hasB = rb.moveNext();
    if (!hasA || !hasB) return (hasA ? 1 : 0) - (hasB ? 1 : 0);
    final c = ra.current.compareTo(rb.current);
    if (c != 0) return c;
  }
}

/// A deep copy of a YAML-shaped value: mappings and lists copied, scalars
/// kept.
Object? tomExtensionCopyValue(Object? value) => switch (value) {
  Map() => {
    for (final MapEntry(:key, :value) in value.entries)
      '$key': tomExtensionCopyValue(value),
  },
  List() => [for (final v in value) tomExtensionCopyValue(v)],
  _ => value,
};
