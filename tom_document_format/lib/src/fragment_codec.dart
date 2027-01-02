import 'package:tom_basics/utilities.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:yaml/yaml.dart' as yaml;

import 'body_types.dart';
import 'errors.dart';
import 'ids.dart';
import 'item_fields.dart';

/// A section's fragment at the level of plain maps (D1 §3, format 2.0): the
/// YAML text ↔ its mapping, the canonical emission (§3.4: key order, the
/// designated block scalars), and the canonical form of a body per type
/// (D1 §7). It is the codec of record every writer of a fragment goes through —
/// Webwork's section codec builds its sections on it, and a Forge adapter
/// writes a body with it — so two writers of the same body write the same
/// bytes.
///
/// It knows no section model: what a section *is* (its kind's meaning, a
/// password section's withholding, a foreign section kept opaque) is the
/// application's.
class TomFragmentCodec {
  const TomFragmentCodec();

  /// The body types [canonicalBody] has a canonical form for (D1 §7); a body of
  /// any other type is kept as it is.
  static const Set<String> canonicalBodyTypes = {
    TomDocumentBodyTypes.dataset,
    TomDocumentBodyTypes.richtext,
    TomDocumentBodyTypes.spreadsheet,
    TomDocumentBodyTypes.list,
    TomDocumentBodyTypes.kanban,
    TomDocumentBodyTypes.calendar,
    TomDocumentBodyTypes.script,
    TomDocumentBodyTypes.journal,
    TomDocumentBodyTypes.mindmap,
    TomDocumentBodyTypes.smartlist,
    TomDocumentBodyTypes.contacts,
  };

  /// The designated block-scalar key of the `script` body (D33 §2.3).
  static const List<String> scriptSourcePath = ['body', 'source'];

  /// The YAML fragment [yamlText] as a plain mapping.
  ///
  /// Lenient, as D33 §2.3 rule 5 requires: any representation that decodes
  /// to the string is accepted. A fragment the parser rejects because a tab
  /// sits in a block scalar's indentation is a
  /// [TomDocumentBlockScalarTabException] naming the line (D33 §2.5); any other
  /// parse failure, or a fragment that is no mapping, a
  /// [TomDocumentFormatException].
  Map<String, Object?> decodeMap(String yamlText) {
    final Object? parsed;
    try {
      parsed = yaml.loadYaml(yamlText);
    } on yaml.YamlException catch (e) {
      final line = tomDocumentBlockScalarTabLine(yamlText);
      if (line != null) {
        throw TomDocumentBlockScalarTabException(
          line,
          parserMessage: e.message,
        );
      }
      throw TomDocumentFormatException(
        'fragment is not well-formed YAML: ${e.message}',
      );
    }
    final plain = tomYamlToPlain(parsed);
    if (plain is! Map<String, Object?>) {
      throw const TomDocumentFormatException('fragment is not a YAML mapping');
    }
    return plain;
  }

  /// [record] — a fragment's mapping, keys already in their canonical order —
  /// as YAML, with the designated block-scalar keys of D1 §3.4 rule 4 written
  /// as literal blocks: `description` and `notes` of the record and of every
  /// light item inline in it, when they hold a line break; a text body, when
  /// it holds one; and the `script` body's `source` whenever it is not empty.
  String emit(Map<String, Object?> record) {
    final script = record['body_type'] == TomDocumentBodyTypes.script;
    return tomEmitYamlDocument(
      record,
      blockScalar: (path, value) => _isBlockScalar(path, value, script: script),
    );
  }

  static bool _isBlockScalar(
    List<Object> path,
    String value, {
    required bool script,
  }) {
    if (script && _isScriptSource(path)) return true;
    final key = path.last;
    final recordPath = path.sublist(0, path.length - 1);
    if (!_isRecordPath(recordPath)) return false;
    if (key == 'description' || key == 'notes') return value.contains('\n');
    if (recordPath.isEmpty && key == 'body') return value.contains('\n');
    return false;
  }

  static bool _isScriptSource(List<Object> path) =>
      path.length == 2 && path[0] == 'body' && path[1] == 'source';

  /// Whether [path] leads to an item record: the top, or a light item inline
  /// in a record's `children`, at any depth.
  static bool _isRecordPath(List<Object> path) {
    if (path.length.isOdd) return false;
    for (var i = 0; i < path.length; i += 2) {
      if (path[i] != 'children' || path[i + 1] is! int) return false;
    }
    return true;
  }

  /// [record] — a section's or a light item's mapping — in its canonical
  /// form: its keys in [tomDocumentItemFieldOrder] (keys a fragment never
  /// holds and keys the order does not name dropped), a vendor type's body in
  /// its canonical form ([canonicalBody]), and a text body or a body that
  /// becomes empty left out when it is empty. Light items inline in
  /// `children` are ordered the same way; a reference slot is `$ref`,
  /// `embedded`, `alias`.
  Map<String, Object?> canonicalRecord(Map<String, Object?> record) {
    final bodyType = record['body_type'];
    final raw = record['body'];
    final Object? body = switch (raw) {
      final String text => text.isEmpty ? null : text,
      final Map<Object?, Object?> map when bodyType is String =>
        canonicalBody(bodyType, map.cast<String, Object?>()) ??
            (map.isEmpty || canonicalBodyTypes.contains(bodyType) ? null : map),
      _ => raw,
    };
    final children = record['children'];
    return tomDocumentOrderedItemMap(
      {
        ...record,
        'body': body,
        if (children is List)
          'children': [
            for (final child in children)
              if (child is Map<Object?, Object?>)
                child.containsKey(r'$ref')
                    ? tomOrderedMapping(child, const [
                        r'$ref',
                        'embedded',
                        'alias',
                      ])
                    : canonicalRecord(child.cast<String, Object?>())
              else
                child,
          ],
      }..removeWhere((key, value) => key == 'body' && value == null),
    );
  }

  /// A body of a vendor type [bodyType] in its canonical form (D1 §7), or null
  /// when there is none.
  ///
  /// Each body-bearing type has its D1 §7 list: known keys in the listed order,
  /// then anything the list does not name **sorted by code point** (D1 §3.4's
  /// rule — a reader that does not know a key must still preserve it). The
  /// same rule orders the item mappings D1 §7 lists beneath a body and sorts
  /// the open mappings (`cells`, a mindmap's `layout`, a column's `match`).
  /// `richtext.blocks` is the dialect's own list and is left opaque.
  ///
  /// Total by construction: a value that is not the shape its schema
  /// describes is passed through untouched. An empty mapping is no body
  /// (D1 §3.1 field 26); a type that holds none (a container, a password
  /// section, a text type, a type this build has no list for) answers null.
  Map<String, Object?>? canonicalBody(
    String bodyType,
    Map<String, Object?> content,
  ) {
    final Map<String, Object?>? body = switch (bodyType) {
      TomDocumentBodyTypes.dataset => tomDocumentCanonicalDatasetBody(content),
      TomDocumentBodyTypes.richtext => tomOrderedMapping(content, const [
        'format',
        'blocks',
      ]),
      TomDocumentBodyTypes.spreadsheet => _canonicalSpreadsheetBody(content),
      TomDocumentBodyTypes.list => tomOrderedMapping(content, const ['sort']),
      TomDocumentBodyTypes.kanban => tomOrderedMapping(
        content,
        const ['sort', 'columns'],
        nested: {'columns': _canonicalKanbanColumns},
      ),
      TomDocumentBodyTypes.calendar => tomOrderedMapping(
        content,
        const ['appointments'],
        nested: {'appointments': (v) => _orderedItems(v, _appointmentKeys)},
      ),
      // D33 §2.4 normalization is a writer's duty; running it here as well
      // makes "no `\r` survives into a fragment" hold for any writer.
      TomDocumentBodyTypes.script => tomOrderedMapping(
        tomDocumentNormalizeScriptContent(content),
        const ['language', 'source'],
      ),
      TomDocumentBodyTypes.journal => tomOrderedMapping(
        content,
        const ['sort', 'icon', 'members'],
        nested: {'members': (v) => _orderedItems(v, _membershipKeys)},
      ),
      TomDocumentBodyTypes.mindmap => tomOrderedMapping(
        content,
        const ['central', 'layout', 'members'],
        nested: {
          'layout': (v) => _sortedMapping(
            v,
            nested: (node) => node is Map<Object?, Object?>
                ? tomOrderedMapping(node, const ['x', 'y', 'collapsed'])
                : node,
          ),
          'members': (v) => _orderedItems(v, _membershipKeys),
        },
      ),
      TomDocumentBodyTypes.smartlist => tomOrderedMapping(
        content,
        const ['match', 'filters', 'sort'],
        nested: {
          'match': (v) => _sortedMapping(v),
          'filters': (v) => v is Map<Object?, Object?>
              ? tomOrderedMapping(v, _smartlistFilterKeys)
              : v,
        },
      ),
      // The record is tom_contacts_model's (D41 §8): its map form fixes the
      // key order of a record and of an entry.
      TomDocumentBodyTypes.contacts => tomDocumentNormalizeContactsBody(
        content,
      ),
      _ => null,
    };
    return body == null || body.isEmpty ? null : body;
  }
}

/// A contacts body in the contact model's map form; a body it cannot read is
/// left as it is.
Map<String, Object?> tomDocumentNormalizeContactsBody(
  Map<String, Object?> body,
) {
  try {
    return const ContactsSectionCodec().normalize(body);
  } on ContactsFormatException {
    return body;
  }
}

/// A `script` body with its `source` normalized
/// ([tomDocumentNormalizeScriptSource]); the same map when nothing changes.
Map<String, Object?> tomDocumentNormalizeScriptContent(
  Map<String, Object?> content,
) {
  final source = content['source'];
  if (source is! String) return content;
  final normalized = tomDocumentNormalizeScriptSource(source);
  if (identical(normalized, source) || normalized == source) return content;
  return {...content, 'source': normalized};
}

/// A script's source as D33 §2.4 stores it: line ends `\n`, no trailing
/// whitespace, tabs in the indentation as two spaces, no run of blank lines
/// at the end, and an all-blank source empty.
String tomDocumentNormalizeScriptSource(String source) {
  if (source.isEmpty) return source;
  final lines = source
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  for (var i = 0; i < lines.length; i++) {
    lines[i] = _normalizeLine(lines[i]);
  }
  var out = lines.join('\n');
  if (out.trim().isEmpty) return '';
  var end = out.length;
  while (end > 1 &&
      out.codeUnitAt(end - 1) == 0x0A &&
      out.codeUnitAt(end - 2) == 0x0A) {
    end--;
  }
  if (end != out.length) out = out.substring(0, end);
  return out;
}

String _normalizeLine(String line) {
  var end = line.length;
  while (end > 0) {
    final c = line.codeUnitAt(end - 1);
    if (c != 0x20 && c != 0x09) break;
    end--;
  }
  if (end == 0) return '';
  var lead = 0;
  while (lead < end) {
    final c = line.codeUnitAt(lead);
    if (c != 0x20 && c != 0x09) break;
    lead++;
  }
  final indent = line.substring(0, lead);
  final body = line.substring(lead, end);
  return indent.contains('\t')
      ? '${indent.replaceAll('\t', '  ')}$body'
      : '$indent$body';
}

/// The 1-based line of the first tab that sits in a block scalar's
/// **indentation** in [text], or null when there is none (D33 §2.5).
///
/// A tab *after* a block's indentation is content and legal (D33 §2.4); one
/// before the indentation is reached is what makes the fragment ill-formed.
/// The block's indentation is the explicit indicator when the header has one,
/// else the first non-empty line's — as YAML infers it.
int? tomDocumentBlockScalarTabLine(String text) {
  final header = RegExp(
    r'^( *)(?:- +)*[^#\s].*?:[ \t]+[|>]([1-9]?)[+-]?([1-9]?)[ \t]*(?:#.*)?$',
  );
  final lines = text.split('\n');
  int? parent; // the header line's indentation, while inside a block
  int? content; // the block's content indentation, once known
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].endsWith('\r')
        ? lines[i].substring(0, lines[i].length - 1)
        : lines[i];
    if (parent != null) {
      var spaces = 0;
      while (spaces < line.length && line.codeUnitAt(spaces) == 0x20) {
        spaces++;
      }
      final rest = line.substring(spaces);
      final blank = rest.trim().isEmpty;
      final tabAt = rest.startsWith('\t');
      if (tabAt && (content == null || spaces < content)) {
        if (content != null || spaces > parent || !blank) return i + 1;
      }
      if (blank) continue;
      if (content == null && spaces > parent) {
        content = spaces;
        continue;
      }
      if (content != null && spaces >= content) continue;
      parent = null;
      content = null;
    }
    final match = header.firstMatch(line);
    if (match != null) {
      parent = match.group(1)!.length;
      final digit = match.group(2)!.isNotEmpty
          ? match.group(2)!
          : match.group(3)!;
      content = digit.isEmpty ? null : parent + int.parse(digit);
    }
  }
  return null;
}

/// A membership's keys (D1 §3.8), as a journal's or a mindmap's `members`
/// list them.
const _membershipKeys = [r'$ref', 'order'];

/// D1 §7.11's filter keys, in order.
const _smartlistFilterKeys = [
  'types',
  'lists',
  'stores',
  'categories',
  'tags',
  'priorities',
  'flagged',
];

/// D1 §7.5's appointment keys, in the order the three examples list them.
const _appointmentKeys = [
  'id',
  'title',
  'allDay',
  'start',
  'end',
  'description',
  'location',
  'recurrence',
  'exceptions',
];

/// D1 §7.4's column keys: a condition column is `name, match, sort`, a manual
/// column `name, manual, order`; one list serves both.
const _kanbanColumnKeys = ['name', 'match', 'sort', 'manual', 'order'];

/// A list of item mappings, each ordered by [keys]; a non-list, or an item
/// that is not a mapping, passes through.
Object? _orderedItems(Object? items, List<String> keys) {
  if (items is! List) return items;
  return [
    for (final item in items)
      if (item is Map<Object?, Object?>)
        tomOrderedMapping(item, keys)
      else
        item,
  ];
}

/// An open mapping (D1 §3.4): every key sorted by code point, with
/// [nested] applied to each value.
Object? _sortedMapping(Object? value, {Object? Function(Object?)? nested}) {
  if (value is! Map<Object?, Object?>) return value;
  return tomOrderedMapping(
    value,
    const [],
    nested: nested == null
        ? const {}
        : {
            for (final key in value.keys)
              if (key is String) key: nested,
          },
  );
}

Object? _canonicalKanbanColumns(Object? columns) {
  if (columns is! List) return columns;
  return [
    for (final column in columns)
      if (column is Map<Object?, Object?>)
        tomOrderedMapping(
          column,
          _kanbanColumnKeys,
          nested: {'match': (v) => _sortedMapping(v)},
        )
      else
        column,
  ];
}

/// D1 §7.2: `columns, rows, cells`; a column is `key, width`, a row `key,
/// height`; `cells` is keyed by address and so sorts as an open mapping, and
/// a cell holds exactly one of `value`, `formula`, `$ref`.
Map<String, Object?> _canonicalSpreadsheetBody(Map<String, Object?> content) =>
    tomOrderedMapping(
      content,
      const ['columns', 'rows', 'cells'],
      nested: {
        'columns': (v) => _orderedItems(v, const ['key', 'width']),
        'rows': (v) => _orderedItems(v, const ['key', 'height']),
        'cells': (v) => _sortedMapping(
          v,
          nested: (cell) => cell is Map<Object?, Object?>
              ? tomOrderedMapping(cell, const ['value', 'formula', r'$ref'])
              : cell,
        ),
      },
    );

/// A dataset property definition's keys in their declared order (D25 §10.2,
/// D1 §3.4 rule 1): identity (`name`, `type`), then the per-type keys.
const tomDocumentDatasetPropertyKeys = [
  'name',
  'type',
  'options',
  'source',
  'target',
  'single',
  'via',
  'prop',
  'agg',
  'expr',
];

/// A dataset view descriptor's keys in their declared order (D25 §8.3).
const tomDocumentDatasetViewKeys = [
  'id',
  'name',
  'renderer',
  'filter',
  'sort',
  'groupBy',
];

const _datasetSortKeys = ['key', 'asc'];

/// One entry of a dataset's `schema` list in its canonical order.
Map<String, Object?> tomDocumentCanonicalDatasetProperty(
  Map<Object?, Object?> raw,
) => tomOrderedMapping(raw, tomDocumentDatasetPropertyKeys);

/// One entry of a dataset's `views` list in its canonical order: its keys,
/// then unknown keys by code point; the `filter` mapping sorted by code
/// point; each `sort` entry `key, asc`. A value of the wrong shape passes
/// through.
Map<String, Object?> tomDocumentCanonicalDatasetView(
  Map<Object?, Object?> raw,
) => tomOrderedMapping(
  raw,
  tomDocumentDatasetViewKeys,
  nested: {
    'filter': (value) => value is Map<Object?, Object?>
        ? tomOrderedMapping(value, const [])
        : value,
    'sort': (value) => value is! List
        ? value
        : [
            for (final entry in value)
              if (entry is Map<Object?, Object?>)
                tomOrderedMapping(entry, _datasetSortKeys)
              else
                entry,
          ],
  },
);

/// The D25 §10.2 key order for a `dataset` body, with §3.1's computed
/// properties withheld: `schema, records, source, views`; the `schema` list
/// in its listed order (the column order) with each definition's keys in
/// order; the `records` list **by `id`**, each record `id` then the schema's
/// order; the `views` list **by `id`**. Keys the schema does not name are
/// emitted sorted by code point. `formula` and `rollup` values are never
/// serialized (every load recomputes them). A body whose `schema` is not a
/// list is passed through untouched.
Map<String, Object?> tomDocumentCanonicalDatasetBody(
  Map<String, Object?> content,
) {
  const declaredOrder = ['schema', 'records', 'source', 'views'];
  final schema = content['schema'];
  if (schema != null && schema is! List) return content;

  final properties = <Map<Object?, Object?>>[
    for (final property in (schema as List? ?? const []))
      if (property is Map<Object?, Object?>) property,
  ];
  final names = <String>[
    for (final property in properties)
      if (property['name'] case final String name) name,
  ];
  final computed = <String>{
    for (final property in properties)
      if (property['type'] == 'formula' || property['type'] == 'rollup')
        if (property['name'] case final String name) name,
  };

  Object? canonicalSchema(Object? value) => value is! List
      ? value
      : [
          for (final property in value)
            if (property is Map<Object?, Object?>)
              tomDocumentCanonicalDatasetProperty(property)
            else
              property,
        ];

  Object? canonicalRecords(Object? records) {
    if (records is! List) return records;
    return tomSortedById([
      for (final record in records)
        if (record is Map<Object?, Object?>)
          _orderedRow(record, names: names, computed: computed)
        else
          record,
    ]);
  }

  Object? canonicalViews(Object? views) {
    if (views is! List) return views;
    return tomSortedById([
      for (final view in views)
        if (view is Map<Object?, Object?>)
          tomDocumentCanonicalDatasetView(view)
        else
          view,
    ]);
  }

  Object? valueOf(String key) => switch (key) {
    'schema' => canonicalSchema(content[key]),
    'records' => canonicalRecords(content[key]),
    'views' => canonicalViews(content[key]),
    _ => content[key],
  };

  return {
    for (final key in declaredOrder)
      if (content.containsKey(key)) key: valueOf(key),
    for (final key in tomSortedRemainder(content.keys, declaredOrder))
      key: content[key],
  };
}

/// One record row: `id`, then the schema's listed order, then whatever is
/// left — and never a computed property.
Map<String, Object?> _orderedRow(
  Map<Object?, Object?> record, {
  required List<String> names,
  required Set<String> computed,
}) {
  final row = <String, Object?>{
    for (final entry in record.entries)
      if (entry.key case final String key)
        if (!computed.contains(key)) key: entry.value,
  };
  return {
    if (row.containsKey('id'))
      'id': row['id'] is String
          ? tomDocumentCanonicalId(row['id']! as String)
          : row['id'],
    for (final name in names)
      if (name != 'id' && row.containsKey(name)) name: row[name],
    for (final key in tomSortedRemainder(row.keys, ['id', ...names]))
      key: row[key],
  };
}
