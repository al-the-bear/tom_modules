/// A rich-text editor over `appflowy_editor`.
///
/// * [TomRichTextEditor] — the editor, over text its host stores: it reads a
///   document, hands every change back, keeps no history of its own and
///   reloads when the stored text changes underneath it;
/// * [TomRichTextBlockPlugin] — a block the host adds (its node type, how it
///   is drawn, the "/" menu entries that make one);
/// * the code block and the page break, the two blocks the editor package
///   does not draw;
/// * [TomRichTextCodec] — the editor's document as stored blocks, every block
///   keeping its id and every delta normalized;
/// * the formatting commands ([TomRichTextCommand]), the editor as a tool bar
///   commands it ([TomRichTextController]) and a tool bar
///   ([TomRichTextToolbar]);
/// * [TomMarkdownWysiwyg] — a Markdown file edited in place, for a file whose
///   round trip through the block model is byte-identical
///   ([tomMarkdownRoundTrip]).
///
/// Its texts and elements are under the scope `tom_rich_text_editor`.
library;

export 'src/blocks/block_plugin.dart';
export 'src/blocks/code_block.dart';
export 'src/blocks/page_break_block.dart';
export 'src/codec/blocks_codec.dart';
export 'src/commands/commands.dart';
export 'src/commands/controller.dart';
export 'src/commands/toolbar.dart';
export 'src/editor/editor_state.dart';
export 'src/editor/editor_style.dart';
export 'src/editor/rich_text_editor.dart';
export 'src/markdown/markdown_codec.dart';
export 'src/markdown/markdown_editor.dart';
export 'src/markdown/markdown_rewrite_text.dart';
