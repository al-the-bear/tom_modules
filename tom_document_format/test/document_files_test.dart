/// webwork 07_woneb25 — documents read and written through an application's
/// file system, the way Forge's adapters open single-section documents.
///
/// - FS-1: the form a URI names; a folder bundle, a ZIP and a KDBX file of a
///   single-section document are read, edited and written back through a
///   file system, and read again with the edit;
/// - FS-2: a write into a container changed since it was read is refused;
/// - FS-3: a KDBX document with the wrong key does not open; the plaintext
///   reader refuses a KDBX URI.
library;

import 'package:test/test.dart';
import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

final _now = DateTime.utc(2026, 12, 29, 12);

TomSingleSectionDocument _sheet() => TomSingleSectionDocument.create(
  rootId: 'root-1',
  sectionId: 'sheet-1',
  title: 'Stock',
  bodyType: TomDocumentBodyTypes.spreadsheet,
  body: {
    'cells': {
      'A1': {'value': 'Item'},
    },
  },
  now: _now,
);

final _edited = {
  'cells': {
    'A1': {'value': 'Thing'},
  },
};

Credentials _key(String text) => Credentials(ProtectedValue.fromString(text));

void main() {
  test('FS-1: the three forms through a file system [1229]', () async {
    expect(
      TomDocumentForm.of(Uri.file('/w/a.webwork')),
      TomDocumentForm.folder,
    );
    expect(
      TomDocumentForm.of(Uri.directory('/w/a.webwork')),
      TomDocumentForm.folder,
    );
    expect(
      TomDocumentForm.of(Uri.file('/w/a.webwork.zip')),
      TomDocumentForm.zip,
    );
    expect(
      TomDocumentForm.of(Uri.file('/w/a.webwork.kdbx')),
      TomDocumentForm.kdbx,
    );
    expect(TomDocumentForm.of(Uri.file('/w/a.csv')), isNull);

    final fs = TomMemoryFileSystem();
    const files = TomDocumentFiles();
    const bundle = TomBundleDocumentFormat();

    // Folder.
    final folder = Uri.directory('/w/stock.webwork');
    await fs.create(folder, directory: true);
    await bundle.write(
      TomFileSystemBundleMedium(fs, folder),
      _sheet().parts,
      now: _now,
    );
    var read = await files.read(fs, folder);
    expect(read.form, TomDocumentForm.folder);
    var single = TomSingleSectionDocument.of(read.parts)!;
    await files.write(fs, read, single.withBody(_edited, now: _now).parts);
    read = await files.read(fs, folder);
    expect(TomSingleSectionDocument.of(read.parts)!.body, _edited);
    expect((await fs.list(folder.resolve('.history/'))).single.name, 'sheet-1');

    // ZIP.
    final zip = Uri.file('/w/stock.webwork.zip');
    await fs.write(zip, await bundle.writeZip(null, _sheet().parts, now: _now));
    read = await files.read(fs, zip);
    expect(read.form, TomDocumentForm.zip);
    single = TomSingleSectionDocument.of(read.parts)!;
    final written = await files.write(
      fs,
      read,
      single.withBody(_edited, now: _now).parts,
    );
    expect(TomSingleSectionDocument.of(written.parts)!.body, _edited);
    expect(
      TomSingleSectionDocument.of((await files.read(fs, zip)).parts)!.body,
      _edited,
    );

    // KDBX.
    final kdbxUri = Uri.file('/w/stock.webwork.kdbx');
    final container = const TomKdbxDocumentFormat().create(
      _sheet().parts,
      _key('secret'),
    );
    await fs.write(kdbxUri, await container.save());
    final kdbxFiles = TomKdbxDocumentFiles();
    final kdbxRead = await kdbxFiles.read(fs, kdbxUri, _key('secret'));
    single = TomSingleSectionDocument.of(kdbxRead.parts)!;
    await kdbxFiles.write(
      fs,
      kdbxRead,
      single.withBody(_edited, now: _now).parts,
    );
    final again = await kdbxFiles.read(fs, kdbxUri, _key('secret'));
    expect(TomSingleSectionDocument.of(again.parts)!.body, _edited);
    expect(again.parts.version, 2);
  });

  test(
    'FS-2: a container changed since it was read is not written [1229]',
    () async {
      final fs = TomMemoryFileSystem();
      const files = TomDocumentFiles();
      final zip = Uri.file('/w/stock.webwork.zip');
      await fs.write(
        zip,
        await const TomBundleDocumentFormat().writeZip(null, _sheet().parts),
      );
      final read = await files.read(fs, zip);
      // Someone else saves first.
      await files.write(fs, read, _sheet().withBody(_edited).parts);
      expect(
        () => files.write(fs, read, _sheet().parts),
        throwsA(isA<TomFileConflict>()),
      );
    },
  );

  test(
    'FS-3: a wrong key, and a KDBX URI for the plaintext reader [1229]',
    () async {
      final fs = TomMemoryFileSystem();
      final uri = Uri.file('/w/stock.webwork.kdbx');
      await fs.write(
        uri,
        await const TomKdbxDocumentFormat()
            .create(_sheet().parts, _key('secret'))
            .save(),
      );
      await expectLater(
        TomKdbxDocumentFiles().read(fs, uri, _key('wrong')),
        throwsA(isA<KdbxInvalidKeyException>()),
      );
      await expectLater(
        const TomDocumentFiles().read(fs, uri),
        throwsA(isA<TomDocumentFormatException>()),
      );
    },
  );
}
