import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:collection/collection.dart';
import 'package:tom_basics/utilities.dart';

/// Converts between the editor's in-memory [Document] and its **blocks**: the
/// root's children as block JSON, the form a host stores.
///
/// Two things make the stored form usable beyond one editing session:
///
/// * **Every block keeps its id.** `Node.toJson` emits no `id` and
///   `Node.fromJson` reads none, minting a fresh one on every load, so a
///   block had no identity a host could point at — a comment anchored on a
///   paragraph named nothing after the next load. [blocksFromDocument] stamps
///   each node's id into its JSON and [documentFromBlocks] gives it back. Both
///   halves are needed: an id that is written but not restored is a new id on
///   every reload.
/// * **Every delta is normalized** ([tomRichTextNormalizeBlocks]): adjacent
///   runs with identical attributes merge, and empty runs go. Without it a
///   body edited one character at a time stores a run per keystroke.
///
/// Everything else — a block type no plugin draws, an attribute the editor
/// does not know, a key it does not read — is kept as the editor holds it,
/// which is as it was read.
class TomRichTextCodec {
  const TomRichTextCodec();

  /// The blocks of [document]: the root node's children. The root itself is
  /// the implicit `page` node and is not stored.
  List<Object?> blocksFromDocument(Document document) {
    final root = document.root.toJson();
    final blocks = (root['children'] as List?) ?? const [];
    _stampIds(document.root.children, blocks);
    return tomRichTextNormalizeBlocks(tomYamlToPlain(blocks) as List);
  }

  /// The document [blocks] make, each block with the id it was stored with.
  ///
  /// A block with no stored `id` keeps the one `Node.fromJson` minted: a new
  /// id is not wrong, it is simply not yet stable, and the next write makes
  /// it so.
  Document documentFromBlocks(Object? blocks) {
    final list = (tomYamlToPlain(blocks) as List?) ?? const [];
    final document = Document.fromJson({
      'document': {'type': 'page', 'children': list},
    });
    _restoreIds(document.root.children, list);
    return document;
  }

  /// Walked in lockstep rather than re-encoded, so the stored shape stays the
  /// editor's own. The two trees are isomorphic by construction — the JSON
  /// was produced from these nodes one call earlier.
  static void _stampIds(List<Node> nodes, List<Object?> json) {
    for (var i = 0; i < nodes.length && i < json.length; i++) {
      final block = json[i];
      if (block is! Map) continue;
      block['id'] = nodes[i].id;
      final children = block['children'];
      if (children is List) _stampIds(nodes[i].children, children);
    }
  }

  static void _restoreIds(List<Node> nodes, List<Object?> json) {
    for (var i = 0; i < nodes.length && i < json.length; i++) {
      final block = json[i];
      if (block is! Map) continue;
      final id = block['id'];
      if (id is String && id.isNotEmpty) nodes[i].id = id;
      final children = block['children'];
      if (children is List) _restoreIds(nodes[i].children, children);
    }
  }
}

/// [blocks] with every delta normalized ([tomRichTextNormalizeDelta]), in a
/// fresh structure; [blocks] is not touched.
List<Object?> tomRichTextNormalizeBlocks(List<Object?> blocks) => [
  for (final block in blocks) _normalizeBlock(block),
];

Object? _normalizeBlock(Object? block) {
  if (block is! Map) return block;
  final out = <String, Object?>{
    for (final entry in block.entries) '${entry.key}': entry.value,
  };
  for (final key in const ['data', 'attributes']) {
    final data = out[key];
    if (data is Map && data['delta'] is List) {
      out[key] = <String, Object?>{
        for (final entry in data.entries) '${entry.key}': entry.value,
        'delta': tomRichTextNormalizeDelta(data['delta'] as List),
      };
    }
  }
  if (out['children'] is List) {
    out['children'] = tomRichTextNormalizeBlocks(out['children'] as List);
  }
  return out;
}

/// A stored delta with adjacent identically-attributed text runs merged and
/// empty text runs dropped.
///
/// "Identically attributed" is the stored attributes compared whole, unknown
/// ones included, so a merge never loses or invents an attribute. An absent
/// and an empty `attributes` are the same marks. An operation that is not a
/// plain text insert — an embedded object, a key the editor does not read —
/// is kept as it is and never merged across.
List<Object?> tomRichTextNormalizeDelta(List<Object?> delta) {
  final out = <Object?>[];
  for (final op in delta) {
    final text = _textOf(op);
    if (text != null && text.isEmpty) continue;
    final last = out.isEmpty ? null : out.last;
    final lastText = _textOf(last);
    if (text != null &&
        lastText != null &&
        _sameAttributes(
          (last as Map)['attributes'],
          (op as Map)['attributes'],
        )) {
      out[out.length - 1] = <String, Object?>{
        for (final entry in last.entries) '${entry.key}': entry.value,
        'insert': lastText + text,
      };
      continue;
    }
    out.add(op);
  }
  return out;
}

String? _textOf(Object? op) =>
    op is Map &&
        op['insert'] is String &&
        op.keys.every((k) => k == 'insert' || k == 'attributes')
    ? op['insert'] as String
    : null;

bool _sameAttributes(Object? a, Object? b) {
  bool none(Object? x) => x == null || (x is Map && x.isEmpty);
  if (none(a) || none(b)) return none(a) && none(b);
  return const DeepCollectionEquality().equals(a, b);
}
