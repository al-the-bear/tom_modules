# Changelog

## 0.2.0

- The fallback a diagram shows when it cannot be drawn reads its words from `tom_mermaid_view_en.json` at the package's root-level scope, `tomMermaidViewScope`, where every application mounts the package (a widget library: the same words wherever it is shown). The renderer's error message is shown as it came. Takes `tom_core_kernel_base`.

## 0.1.0

- `MermaidWebView` and `MermaidTheme`, with the bundled mermaid.js 11.13.0
  (MIT) and its licence. Moved from Tom Forge to the Tom UI modules
  (`tom_ai/modules`); the webview is the Tom fork of
  `flutter_inappwebview`, taken by path. Its fire-and-forget calls are
  `unawaited`. Tests for the bundled script, the themes and the first frame.
