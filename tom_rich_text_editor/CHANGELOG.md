# Changelog

## 0.1.0

- `initialBlockId`: the editor opens with the selection at the start of that block, without the keyboard focus (webwork 06_woneb4).
- A read-only editor still copies and selects all through its editing surface (cut and paste refused), and an editor that becomes editable or read-only while shown loads again, so its write-back follows (webwork 05d_woneb6).
- First version: the rich-text editor, the code and page-break blocks, the
  block-plugin interface, the block codec with stable block ids, the
  formatting commands with their controller and tool bar, and the Markdown
  file editor with its byte-exact round trip. Moved from Webwork's
  `tom_webwork_documents` (and the command set from `tom_webwork_ui`), with
  texts and authorization in `lib/resources`.
