import 'package:appflowy_editor/appflowy_editor.dart';

/// A block a host adds to the editor: a node type the editor draws with
/// [builder], and the entries of the "/" menu that make one.
///
/// The editor knows the standard blocks, the code block and the page break;
/// everything a host's own model adds — a reference to another document's
/// part, a form field, a picture from the host's own store — comes in as a
/// plugin. A node of a type no plugin draws is kept as it was read and shown
/// by the editor package's placeholder, so a body written by a host with more
/// plugins survives being opened by one with fewer.
class TomRichTextBlockPlugin {
  const TomRichTextBlockPlugin({
    required this.type,
    required this.builder,
    this.menuItems = const [],
  });

  /// The node type the plugin draws.
  final String type;

  /// Draws a node of [type].
  final BlockComponentBuilder builder;

  /// Entries of the "/" menu, offered while the editor can be edited.
  final List<SelectionMenuItem> menuItems;
}
