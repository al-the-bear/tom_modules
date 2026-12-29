# Tom Document Format

The Webwork document format (D1, format 2.0) as a library of its own: what
reading and writing a document's files takes, without Webwork's document
model. Webwork's core builds its section codec, bundle store and KDBX store
on it, and Forge's adapters open the file of a content editor's kind — a
single-section document — with it, so both write the same bytes.

## What it holds

- **The fragment.** A section is one YAML fragment: the todo model's flat
  item form (`tom_todo_model`) with `body_type`, `body`, `presentation`,
  `template` and `children`. `TomFragmentCodec` decodes a fragment to a
  plain map, puts a record and its body into canonical form
  (`canonicalRecord`, `canonicalBody` per type) and emits it with the
  designated block scalars.
- **Names and ids.** `TomDocumentBodyTypes`, canonical section ids, part file
  names (`<headline-slug>--<short-id>.webwork.yaml`).
- **The three forms.**
  - a folder bundle (`.webwork`) and the same bundle as a ZIP archive
    (`.webwork.zip`): `TomBundleManifest`, `TomBundleDocumentFormat`;
  - an encrypted KDBX file (`.webwork.kdbx`), behind `kdbx.dart`:
    `TomKdbxDocumentLayout`, `TomKdbxDocumentFormat`.

  Each reads and writes a document as **parts** (`TomDocumentParts`: the root
  id and one fragment per section). A write goes into what the container
  holds: unchanged parts are not written, a changed or removed part's old
  version is kept in the history (`.history/` in a bundle, the entry history
  in KDBX), and what else the container holds — assets, preferences,
  password and reserved entries — is left as it is.
- **Documents in a file system.** `TomDocumentForm` (the form a URI names),
  `TomDocumentFiles` (folder bundle and ZIP read from and written to a
  `TomFileSystem`, a ZIP only over the revision it was read at),
  `TomFileSystemBundleMedium` (a folder of a file system as a bundle medium),
  and behind `kdbx.dart` `TomKdbxDocumentFiles` (a KDBX file with its key).
- **Single-section documents.** `TomSingleSectionDocument`: a root container
  whose one child is a section of the document; `of`, `create`, `withBody`.

What a document *means* — mutations and undo, merge and conflicts, password
sections, migrations between format versions — is Webwork's
(`tom_webwork_core`).

## Example

```dart
import 'package:tom_document_format/tom_document_format.dart';

Future<void> main() async {
  final doc = TomSingleSectionDocument.create(
    rootId: 'root-1',
    sectionId: 'sheet-1',
    title: 'Stock',
    bodyType: TomDocumentBodyTypes.spreadsheet,
    body: {
      'cells': {
        'A1': {'value': 'Item'},
      },
    },
  );
  const format = TomBundleDocumentFormat();
  final zip = await format.writeZip(null, doc.parts);

  final read = TomSingleSectionDocument.of(await format.readZip(zip))!;
  final edited = read.withBody({
    'cells': {
      'A1': {'value': 'Thing'},
    },
  });
  await format.writeZip(zip, edited.parts);
}
```

## Entry points

| Library | Holds | Platforms |
| --- | --- | --- |
| `tom_document_format.dart` | the fragment codec, the manifest, the bundle and ZIP forms, single-section documents | every platform (no `dart:io`, no browser library) |
| `kdbx.dart` | the KDBX layout and form | every platform |

## License

BSD 3-Clause (see `LICENSE`).
