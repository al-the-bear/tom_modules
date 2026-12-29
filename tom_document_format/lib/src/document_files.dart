import 'package:tom_file_system/tom_file_system.dart';

import 'bundle_parts.dart';
import 'document_parts.dart';
import 'errors.dart';
import 'file_system_medium.dart';

/// The three forms a document is stored in (D1 §2.4).
enum TomDocumentForm {
  /// A `.webwork` folder: the manifest, one file per section, `.history/`.
  folder,

  /// The same bundle as a ZIP archive, `.webwork.zip`.
  zip,

  /// An encrypted KDBX container, `.webwork.kdbx` (`kdbx.dart`).
  kdbx;

  /// The form [uri] names by its file name, or null when it names none.
  static TomDocumentForm? of(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty);
    if (segments.isEmpty) return null;
    final name = segments.last.toLowerCase();
    if (name.endsWith('.webwork.kdbx')) return kdbx;
    if (name.endsWith('.webwork.zip')) return zip;
    if (name.endsWith('.webwork')) return folder;
    return null;
  }

  /// Whether [uri] names a document in one of the forms.
  static bool names(Uri uri) => of(uri) != null;
}

/// A document read from an application's file system: where it is, its
/// form, its parts, and the revision of the file it was read at (a ZIP's or
/// a KDBX file's; a folder has none — its parts are written one by one).
class TomDocumentFile {
  const TomDocumentFile({
    required this.uri,
    required this.form,
    required this.parts,
    this.revision,
  });

  final Uri uri;
  final TomDocumentForm form;
  final TomDocumentParts parts;
  final TomFileRevision? revision;
}

/// Documents in the plaintext forms (folder bundle and ZIP) read from and
/// written to a [TomFileSystem]. A KDBX document is `kdbx.dart`'s
/// (`TomKdbxDocumentFiles`), since it needs a key.
///
/// A write goes into what is stored: the history and everything else the
/// container holds are kept ([TomBundleDocumentFormat]); a ZIP is written
/// only when it is still the revision it was read at (a [TomFileConflict]
/// otherwise).
class TomDocumentFiles {
  const TomDocumentFiles({this.bundle = const TomBundleDocumentFormat()});

  final TomBundleDocumentFormat bundle;

  /// The document at [uri].
  Future<TomDocumentFile> read(
    TomFileSystem fileSystem,
    Uri uri, {
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    switch (_plainForm(uri)) {
      case TomDocumentForm.folder:
        return TomDocumentFile(
          uri: uri,
          form: TomDocumentForm.folder,
          parts: await bundle.read(
            TomFileSystemBundleMedium(fileSystem, uri),
            checkFormatVersion: checkFormatVersion,
          ),
        );
      case _:
        final content = await fileSystem.read(uri);
        return TomDocumentFile(
          uri: uri,
          form: TomDocumentForm.zip,
          parts: await bundle.readZip(
            content.bytes,
            checkFormatVersion: checkFormatVersion,
          ),
          revision: content.revision,
        );
    }
  }

  /// [parts] written into [file]'s container; answers the document as
  /// stored now.
  Future<TomDocumentFile> write(
    TomFileSystem fileSystem,
    TomDocumentFile file,
    TomDocumentParts parts, {
    DateTime? now,
  }) async {
    switch (_plainForm(file.uri)) {
      case TomDocumentForm.folder:
        final medium = TomFileSystemBundleMedium(fileSystem, file.uri);
        await bundle.write(medium, parts, now: now);
        return TomDocumentFile(
          uri: file.uri,
          form: TomDocumentForm.folder,
          parts: await bundle.read(medium),
        );
      case _:
        final current = await fileSystem.read(file.uri);
        if (file.revision != null && current.revision != file.revision) {
          throw TomFileConflict(file.uri, current.revision);
        }
        final bytes = await bundle.writeZip(current.bytes, parts, now: now);
        final revision = await fileSystem.write(
          file.uri,
          bytes,
          expected: current.revision,
        );
        return TomDocumentFile(
          uri: file.uri,
          form: TomDocumentForm.zip,
          parts: await bundle.readZip(bytes),
          revision: revision,
        );
    }
  }

  static TomDocumentForm _plainForm(Uri uri) {
    final form = TomDocumentForm.of(uri);
    if (form == null) {
      throw TomDocumentFormatException('$uri names no document form');
    }
    if (form == TomDocumentForm.kdbx) {
      throw TomDocumentFormatException(
        '$uri is a KDBX document: read it with TomKdbxDocumentFiles '
        '(package:tom_document_format/kdbx.dart), which takes its key',
      );
    }
    return form;
  }
}
