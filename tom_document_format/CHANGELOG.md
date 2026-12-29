# Changelog

## Unreleased

### Added

- **Documents in a file system** (webwork 07_woneb25): `TomDocumentForm`, `TomDocumentFile`, `TomDocumentFiles`, `TomFileSystemBundleMedium`; behind `kdbx.dart` `TomKdbxDocumentFile` and `TomKdbxDocumentFiles`. A write into a container changed since it was read is refused (`TomFileConflict`).
- `TomSingleSectionDocument.children`; `withBody` and `create` take the section's children (a board's items).

## 0.1.0

Taken out of Webwork (`tom_webwork_core`, webwork 07_woneb24), so Forge's
adapters and Webwork write one format.

### Added

- **The fragment codec.** `TomFragmentCodec`: `decodeMap`, `emit` (the
  designated block scalars), `canonicalRecord`, `canonicalBody` per type
  (spreadsheet, kanban, calendar, list, script, journal, mindmap, smartlist,
  contacts, dataset, rich text); `tomDocumentBlockScalarTabLine`, the script
  source normalization, the dataset key orders.
- **Names and ids.** `TomDocumentBodyTypes`, `tomDocumentCanonicalId`,
  `tomDocumentPartFileName`, the item field order and the stated keys.
- **The bundle.** `TomBundleManifest`; `TomBundleDocumentFormat` reads and
  writes documents as parts in a folder bundle or a ZIP archive, with the
  history and what the manifest says besides kept.
- **Single-section documents.** `TomDocumentParts`,
  `TomSingleSectionDocument` (`of`, `create`, `withBody`).
- **KDBX** (`kdbx.dart`): `TomKdbxDocumentLayout` (entry and meta keys, the
  reserved entries, the entry UUID of a section) and `TomKdbxDocumentFormat`.
