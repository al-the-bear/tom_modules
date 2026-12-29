// A single-section document written as a ZIP archive, read and edited.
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
