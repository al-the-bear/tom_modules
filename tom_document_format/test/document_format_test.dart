/// webwork 07_woneb24 — the document format as a shared package.
///
/// - DF-1: a single-section document is created, written and read back as a
///   folder bundle, a ZIP archive and a KDBX file; its body comes back.
/// - DF-2: an edited body is written into the same container: only the
///   changed part is rewritten, its old version kept in the history, the
///   version bumped, and what the manifest says besides is kept.
/// - DF-3: a document with two sections, or whose root is no container, is
///   not a single-section document.
/// - DF-4: the canonical form: a sheet body's keys and cells are ordered,
///   a script source normalized, a block scalar written for a multi-line
///   description; the manifest's sections sorted.
/// - DF-5: a KDBX write leaves password and reserved entries alone and
///   recycles an item entry whose section is gone.
/// - DF-6: a tab in a block scalar's indentation names its line.
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

final _now = DateTime.utc(2026, 12, 29, 10);

TomSingleSectionDocument _sheet() => TomSingleSectionDocument.create(
  rootId: 'root-1',
  sectionId: 'sheet-1',
  title: 'Stock',
  bodyType: TomDocumentBodyTypes.spreadsheet,
  body: {
    'cells': {
      'B2': {'value': 5},
      'A1': {'value': 'Item'},
    },
  },
  now: _now,
);

KdbxFile _newKdbx() => KdbxFormat().create(
  Credentials(ProtectedValue.fromString('secret')),
  'webwork',
);

void main() {
  test('DF-1: a single-section document in the three forms [1229]', () async {
    final doc = _sheet();
    const format = TomBundleDocumentFormat();

    final folder = TomMemoryBundleMedium();
    expect(await format.write(folder, doc.parts, now: _now), 1);
    final fromFolder = TomSingleSectionDocument.of(await format.read(folder))!;
    expect(fromFolder.sectionId, 'sheet-1');
    expect(fromFolder.bodyType, TomDocumentBodyTypes.spreadsheet);
    expect(fromFolder.title, 'Stock');
    expect((fromFolder.body! as Map)['cells'], {
      'A1': {'value': 'Item'},
      'B2': {'value': 5},
    });

    final zip = await format.writeZip(null, doc.parts, now: _now);
    final fromZip = TomSingleSectionDocument.of(await format.readZip(zip))!;
    expect(fromZip.parts.fragments, fromFolder.parts.fragments);

    const kdbx = TomKdbxDocumentFormat();
    final file = _newKdbx();
    expect(kdbx.write(file, doc.parts), 1);
    final bytes = await file.save();
    final reopened = await KdbxFormat().read(
      bytes,
      Credentials(ProtectedValue.fromString('secret')),
    );
    final fromKdbx = TomSingleSectionDocument.of(kdbx.read(reopened))!;
    expect(fromKdbx.parts.fragments, fromFolder.parts.fragments);
    expect(fromKdbx.parts.version, 1);
  });

  test('DF-2: an edit is written into the same container, the old version '
      'kept in the history [1229]', () async {
    const format = TomBundleDocumentFormat();
    final folder = TomMemoryBundleMedium();
    await format.write(folder, _sheet().parts, now: _now);
    // What the manifest says besides the sections survives a write.
    final manifest = (await format.readManifest(folder))!;
    await folder.writeString(
      TomBundleManifest.fileName,
      TomBundleManifest(
        version: manifest.version,
        root: manifest.root,
        sections: manifest.sections,
        preferences: const {'locale': 'de'},
        warnings: const ['a password section was stripped'],
      ).emit(),
    );
    final rootFile = manifest.sections['root-1']!;
    final rootBefore = await folder.readString(rootFile);

    final read = TomSingleSectionDocument.of(await format.read(folder))!;
    final edited = read.withBody({
      'cells': {
        'A1': {'value': 'Item'},
      },
    }, now: _now.add(const Duration(hours: 1)));
    expect(
      await format.write(
        folder,
        edited.parts,
        now: _now.add(const Duration(hours: 1)),
      ),
      2,
    );

    final again = TomSingleSectionDocument.of(await format.read(folder))!;
    expect((again.body! as Map)['cells'], {
      'A1': {'value': 'Item'},
    });
    expect(again.section['updated'], '2026-12-29T11:00:00Z');
    expect(await folder.readString(rootFile), rootBefore);
    final history = (await folder.listFiles())
        .where((p) => p.startsWith('.history/'))
        .toList();
    expect(history, hasLength(1));
    expect(history.single, startsWith('.history/sheet-1/'));
    final kept = (await format.readManifest(folder))!;
    expect(kept.preferences, {'locale': 'de'});
    expect(kept.warnings, ['a password section was stripped']);

    // KDBX: the edited entry's previous state is in its entry history.
    const kdbx = TomKdbxDocumentFormat();
    final first = _newKdbx();
    kdbx.write(first, _sheet().parts);
    // History is pushed once per entry per editing session: a file read
    // again starts the next one.
    final file = await KdbxFormat().read(
      await first.save(),
      Credentials(ProtectedValue.fromString('secret')),
    );
    kdbx.write(file, edited.parts);
    final entry = file.body.rootGroup.entries.firstWhere(
      (e) => TomKdbxDocumentLayout.sectionIdOf(e) == 'sheet-1',
    );
    expect(entry.history, hasLength(1));
    expect(
      entry.history.single
          .getString(TomKdbxDocumentLayout.keyContent)!
          .getText(),
      _sheet().parts.fragments['sheet-1'],
    );
    expect(file.body.meta.customData[TomKdbxDocumentLayout.keyVersion], '2');
  });

  test('DF-3: two sections, or a root with a body, is not a single-section '
      'document [1229]', () {
    final parts = _sheet().parts.withRecords([
      {
        'id': 'root-1',
        'item_types': <Object?>[],
        'title': 'Stock',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'children': [
          {r'$ref': '#sheet-1'},
          {r'$ref': '#sheet-2'},
        ],
      },
      {
        'id': 'sheet-2',
        'item_types': <Object?>[],
        'title': 'More',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'body_type': TomDocumentBodyTypes.spreadsheet,
      },
    ]);
    expect(TomSingleSectionDocument.of(parts), isNull);
    final other = TomDocumentParts(
      rootId: 'x',
      fragments: {
        'x':
            'id: x\nitem_types: []\ntitle: X\n'
            'body_type: "text/markdown"\nbody: hello\n',
      },
    );
    expect(TomSingleSectionDocument.of(other), isNull);
  });

  test('DF-4: the canonical form [1229]', () async {
    final fragment = _sheet().parts.fragments['sheet-1']!;
    expect(
      fragment,
      'id: sheet-1\n'
      'item_types: []\n'
      'title: Stock\n'
      'created: "2026-12-29T10:00:00Z"\n'
      'updated: "2026-12-29T10:00:00Z"\n'
      'body_type: "application/vnd.tom.webwork.spreadsheet+yaml"\n'
      'body:\n'
      '  cells:\n'
      '    A1:\n'
      '      value: Item\n'
      '    B2:\n'
      '      value: 5\n',
    );
    const codec = TomFragmentCodec();
    expect(
      codec.canonicalBody(TomDocumentBodyTypes.script, {
        'source': 'main() {\r\n\tprint(1);   \r\n}\n\n\n',
        'language': 'dart',
      }),
      {'language': 'dart', 'source': 'main() {\n  print(1);\n}\n'},
    );
    expect(
      codec.emit({'id': 'a', 'description': 'one\ntwo'}),
      'id: a\ndescription: |-\n  one\n  two\n',
    );
    final folder = TomMemoryBundleMedium();
    await const TomBundleDocumentFormat().write(
      folder,
      _sheet().parts,
      now: _now,
    );
    final manifest = await folder.readString(TomBundleManifest.fileName);
    expect(manifest.indexOf('root-1:'), lessThan(manifest.indexOf('sheet-1:')));
  });

  test('DF-5: KDBX keeps password and reserved entries, recycles a gone '
      'item [1229]', () {
    const kdbx = TomKdbxDocumentFormat();
    final file = _newKdbx();
    final records = TomKdbxRecordStore(file);
    final password = records.createWithId(
      '11111111-1111-4111-8111-111111111111',
    );
    password.setString(
      TomKdbxDocumentLayout.keyType,
      PlainValue(TomKdbxDocumentLayout.partKindPassword),
    );
    password.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('x'));
    final prefs = records.createWithId(
      TomKdbxDocumentLayout.preferencesEntryUuid,
    );
    prefs.setString(
      TomKdbxDocumentLayout.keyType,
      PlainValue(TomKdbxDocumentLayout.preferencesEntryType),
    );

    final two = _sheet().parts.withRecords([
      {
        'id': 'note-1',
        'item_types': <Object?>[],
        'title': 'Note',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
      },
    ]);
    kdbx.write(file, two);
    expect(kdbx.read(file).fragments.keys, containsAll(['note-1', 'sheet-1']));
    kdbx.write(file, _sheet().parts);
    expect(
      kdbx.read(file).fragments.keys,
      unorderedEquals(['root-1', 'sheet-1']),
    );
    final ids = file.body.rootGroup.entries
        .map((e) => tomCanonicalFromKdbxUuid(e.uuid))
        .toSet();
    expect(ids, contains('11111111-1111-4111-8111-111111111111'));
    expect(ids, contains(TomKdbxDocumentLayout.preferencesEntryUuid));
    expect(ids, isNot(contains(TomKdbxDocumentLayout.entryUuidOf('note-1'))));
  });

  test(
    'DF-6: a tab in a block scalar\'s indentation names its line [1229]',
    () {
      expect(
        () =>
            const TomFragmentCodec().decodeMap('id: a\ndescription: |\n\tx\n'),
        throwsA(
          isA<TomDocumentBlockScalarTabException>().having(
            (e) => e.line,
            'line',
            3,
          ),
        ),
      );
      expect(tomDocumentBlockScalarTabLine('a: |\n  x\n'), isNull);
    },
  );
}
