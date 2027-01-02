import 'package:tom_todo_model/tom_todo_model.dart';

/// The keys a section states itself rather than through its item fields:
/// its body and how it is shown, and its children (D1 §3.1 fields 25–29).
const Set<String> tomDocumentStatedKeys = {
  'body_type',
  'body',
  'presentation',
  'template',
  'children',
};

/// The todo-file keys a fragment never holds: `blocking` is derived from the
/// other items' `blocked_by` (D1 §3.1), and `ref` makes an entry a reference to
/// a record elsewhere, which a section or a light item never is.
const Set<String> tomDocumentNeverWrittenKeys = {'blocking', 'ref'};

/// The keys of an item in a fragment, in the order they are written: the
/// todo model's flat form ([TomItem.fields]) without
/// [tomDocumentNeverWrittenKeys].
final List<String> tomDocumentItemFieldOrder = List.unmodifiable([
  for (final key in TomItem.fields)
    if (!tomDocumentNeverWrittenKeys.contains(key)) key,
]);

/// [map] in [tomDocumentItemFieldOrder], with the keys a fragment never holds
/// dropped.
Map<String, Object?> tomDocumentOrderedItemMap(Map<String, Object?> map) => {
  for (final key in tomDocumentItemFieldOrder)
    if (map.containsKey(key)) key: map[key],
};
