# tom_rich_text_editor

A rich-text editor over `appflowy_editor`, for any Tom application that wants
rich text — notes, forms, descriptions — and the editor Webwork's text
sections are built on.

License: BSD-3-Clause for this package's own files (see [LICENSE](LICENSE)).
The `appflowy_editor` fork it declares is used under MPL-2.0; see
[THIRD_PARTY.md](THIRD_PARTY.md).

## Components

| Component | Folder | What it does |
| --- | --- | --- |
| Editor | `lib/src/editor/` | `TomRichTextEditor` edits text its host stores: it reads a document (`read`), hands every transaction back (`write`, never debounced), and reloads when the stored text (`source`) changes underneath it, keeping the caret where it can. It keeps **no history of its own** (`TomRichTextEditorState` records nothing); its undo and redo keys call the host's `onUndo` and `onRedo`. It ships **no tool bar**: it hands a host a `TomRichTextCommandSink` (`onCommandSink`) once it has a selection, and reports the block the selection starts in (`onBlockSelected`); it opens on a block a host names (`initialBlockId`), without taking the keyboard. Text it cannot read is shown with the reason, never opened as a blank that a keystroke would write back. It needs a bounded height. The style (`tomRichTextEditorStyle`, `tomRichTextThemedBlockBuilders`) takes every colour and the font from the theme; the page margin follows the width (`tomRichTextEditorMargin`). |
| Blocks | `lib/src/blocks/` | The two blocks the editor package does not draw: the `code` block (monospaced, never executed, its language chosen on the block from a fixed list, Enter staying inside it) and the page break (`tomPageBreakNodeType`, a labelled divider, `TomPageBreakRule`). `TomRichTextBlockPlugin` adds a block of the host's own — its node type, its builder and its entries in the "/" menu. A block no plugin draws is kept as it was read. |
| Codec | `lib/src/codec/` | `TomRichTextCodec`: the document as stored blocks (the root's children as block JSON) and back, every block keeping its id across a write and a read, every delta normalized (`tomRichTextNormalizeDelta`: same-attribute runs merged, empty runs dropped, unknown attributes kept). |
| Commands and tool bar | `lib/src/commands/` | The closed command set (`TomRichTextCommand`: marks, link, colours, block kinds, indent, divider, page break), the state a control shows (`TomRichTextState`) and the sink a body offers (`TomRichTextCommandSink`) — also on their own through `commands.dart`, which imports no editor. `TomRichTextController` is the editor as a tool bar commands it, remembering the selection while a control is pointed at. `TomRichTextToolbar` is a tool bar over any sink, with the colour palette (`tomRichTextPalette`) and the link dialog (`showTomRichTextLinkDialog`). |
| Markdown | `lib/src/markdown/` | `TomMarkdownWysiwyg` edits a Markdown file in place, for a file whose round trip through the block model is byte-identical (`tomMarkdownRoundTrip`); `tomDocumentFromMarkdown` / `tomMarkdownFromDocument` keep every block the user did not change exactly as written. Front matter, HTML comments and Markdown the editor cannot draw are verbatim blocks, shown and never edited. When a file would change, `TomMarkdownRoundTrip` names the first construct (`TomMarkdownConstruct`) and line, and `TomMarkdownRewriteText` says so. |

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_rich_text_editor/tom_rich_text_editor.dart` | everything above | all |
| `package:tom_rich_text_editor/commands.dart` | the command set alone, no editor | all |
| `package:tom_rich_text_editor/toolbar.dart` | the command set and the tool bar (palette, link dialog), no editor — what a shell showing one tool bar for several bodies imports | all |
| `package:tom_rich_text_editor/appflowy.dart` | `appflowy_editor` as this package pins it, for a host writing a block plugin against its types without pinning the fork again | all |

## Texts and authorization

Texts are in `lib/resources/tom_rich_text_editor_en.json`, elements in
`lib/resources/tom_rich_text_editor_auth.json` (workspace guidelines `i18n.md`
and `ui_authorization.md`). An application mounts the package (scope
`tom_rich_text_editor`) and constructs its components in that scope.

- `editor.richTextView`: the editor — `read` shows the text and edits
  nothing, `none` builds nothing.
- `markdown.wysiwygView`: the Markdown editor, the same way.
- `toolbar.formattingPanel`: the tool bar — `none` builds nothing, `read` and
  `disabled` show every control inactive; each control is an element of its
  own (`toolbar.boldIconButton`, …), so a policy can take single ones away.
- `codeBlock.languageSelect`: the code block's language menu.

Every section carries the tag `edit`.

## Dependencies

Flutter; the `appflowy_editor` fork (git, see
[`appflowy_editor_fork.yaml`](appflowy_editor_fork.yaml)). The fork is held to
its recorded commits by `test/woneqr44_fork_conformance_test.dart`. Further:
`provider` (how block components reach the fork's `EditorState`); `collection`;
`tom_basics`;
`tom_flutter_ui` and `tom_core_kernel_base` (texts and grades); `tom_ui_support`
(the editing-surface marker).

## Publishing

Taken by path inside the workspace. It is not published (`publish_to: none`):
pub.dev refuses a git dependency, and the editor is the git fork until its
changes are in an upstream release; it is published through the staged
publisher (`buildkit :publish`) once that is so and an application release
needs it.

## Tests

`flutter test` from this folder. The editor test runs over a plain in-memory
host, with no application package.
