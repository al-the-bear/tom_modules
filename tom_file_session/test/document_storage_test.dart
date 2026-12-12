import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_file_session/io.dart'
    show TomBinaryFileAccess, tomDocumentStorageOf;
import 'package:tom_file_system/io.dart' show TomLocalFileSystem;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;

void main() {
  group('DOCSTORE the storage hook of binary documents', () {
    test('DOCSTORE-1: a URI outside the file system has no storage', () {
      final memory = TomMemoryFileSystem(root: Uri.parse('memory:/docs/'));
      expect(
        TomDocumentStorage.inFileSystem(
          memory,
          Uri.parse('memory:/other/a.pdf'),
        ),
        isNull,
      );
    });

    test('DOCSTORE-2: a file without a local path reads and saves through '
        'the file system', () {
      final memory = TomMemoryFileSystem(root: Uri.parse('memory:/'));
      final uri = memory.uriOf('docs/a.pdf');
      final storage = tomDocumentStorageOf(memory, uri)!;
      expect(storage.localPath, isNull);
      expect(storage.needsWorkingCopy, isTrue);
      expect(storage.path, 'docs/a.pdf');
      expect(storage.filePath, 'docs/a.pdf');
      expect(storage.name, 'a.pdf');
      expect(storage.documentId, uri.toString());
      const local = TomBinaryFileAccess();
      final files = storage.binaryFiles(local);
      expect(files, isA<TomFileSystemBinaryFiles>());
      expect((files as TomFileSystemBinaryFiles).fileSystem, same(memory));
    });

    test('DOCSTORE-3: a local file system\'s file has its path on this '
        "machine and the host's own files", () {
      final dir = Directory.systemTemp.createTempSync('docstore-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final local = TomLocalFileSystem(dir.path);
      final uri = local.uriOf('a.pdf');
      final storage = tomDocumentStorageOf(local, uri)!;
      expect(storage.localPath, local.localPathOf(uri));
      expect(storage.needsWorkingCopy, isFalse);
      expect(storage.filePath, storage.localPath);
      const files = TomBinaryFileAccess();
      expect(storage.binaryFiles(files), same(files));
    });

    test('DOCSTORE-5: an in-memory file system\'s file has no local path, '
        'even under a file: URI', () {
      final memory = TomMemoryFileSystem();
      final uri = Uri.file('/work/a.pdf');
      expect(uri.isScheme('file'), isTrue);
      final storage = tomDocumentStorageOf(memory, uri)!;
      expect(storage.localPath, isNull);
      expect(storage.filePath, 'work/a.pdf');
    });

    test('DOCSTORE-4: equal for the same file system, URI and local path', () {
      final memory = TomMemoryFileSystem(root: Uri.parse('memory:/'));
      final uri = memory.uriOf('a.pdf');
      expect(
        TomDocumentStorage(fileSystem: memory, uri: uri),
        TomDocumentStorage(fileSystem: memory, uri: uri),
      );
      expect(
        TomDocumentStorage(fileSystem: memory, uri: uri),
        isNot(
          TomDocumentStorage(
            fileSystem: TomMemoryFileSystem(root: Uri.parse('memory:/')),
            uri: uri,
          ),
        ),
      );
    });
  });
}
