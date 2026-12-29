import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

import '../document_files.dart';
import '../document_parts.dart';
import '../errors.dart';
import 'kdbx_parts.dart';

/// A KDBX document read from a file system, with the key it was opened with
/// (a write reads the file again under it).
class TomKdbxDocumentFile extends TomDocumentFile {
  const TomKdbxDocumentFile({
    required super.uri,
    required super.parts,
    required super.revision,
    required this.credentials,
  }) : super(form: TomDocumentForm.kdbx);

  /// The key the file opened with.
  final Credentials credentials;
}

/// Documents in the encrypted form (`.webwork.kdbx`) read from and written
/// to a [TomFileSystem]. Every KDBX file may have its own key (P8): the
/// caller supplies it; a wrong one is a [KdbxInvalidKeyException].
///
/// A write reads the file again under the same key, writes the parts into
/// it — password, reserved and foreign entries kept, entry history and the
/// recycle bin as [TomKdbxDocumentFormat] keeps them — and stores it only
/// when it is still the revision it was read at (a [TomFileConflict]
/// otherwise).
class TomKdbxDocumentFiles {
  TomKdbxDocumentFiles({
    this.format = const TomKdbxDocumentFormat(),
    KdbxFormat? kdbx,
  }) : kdbx = kdbx ?? KdbxFormat();

  final TomKdbxDocumentFormat format;
  final KdbxFormat kdbx;

  /// The document at [uri], opened with [credentials].
  Future<TomKdbxDocumentFile> read(
    TomFileSystem fileSystem,
    Uri uri,
    Credentials credentials, {
    void Function(String formatVersion)? checkFormatVersion,
  }) async {
    _check(uri);
    final content = await fileSystem.read(uri);
    final file = await kdbx.read(content.bytes, credentials);
    return TomKdbxDocumentFile(
      uri: uri,
      parts: format.read(file, checkFormatVersion: checkFormatVersion),
      revision: content.revision,
      credentials: credentials,
    );
  }

  /// [parts] written into [file]'s container; answers the document as
  /// stored now.
  Future<TomKdbxDocumentFile> write(
    TomFileSystem fileSystem,
    TomKdbxDocumentFile file,
    TomDocumentParts parts,
  ) async {
    _check(file.uri);
    final current = await fileSystem.read(file.uri);
    if (file.revision != null && current.revision != file.revision) {
      throw TomFileConflict(file.uri, current.revision);
    }
    final container = await kdbx.read(current.bytes, file.credentials);
    format.write(container, parts);
    final bytes = await container.save();
    final revision = await fileSystem.write(
      file.uri,
      bytes,
      expected: current.revision,
    );
    return TomKdbxDocumentFile(
      uri: file.uri,
      parts: format.read(container),
      revision: revision,
      credentials: file.credentials,
    );
  }

  static void _check(Uri uri) {
    if (TomDocumentForm.of(uri) != TomDocumentForm.kdbx) {
      throw TomDocumentFormatException('$uri is not a .webwork.kdbx document');
    }
  }
}
