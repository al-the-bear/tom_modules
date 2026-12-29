/// The encrypted form of the Tom document format (`.webwork.kdbx`, D1 §6):
/// the KDBX layout and the part-level reader and writer. Behind its own entry
/// point so the default one carries no KDBX dependency.
library;

export 'src/kdbx/kdbx_parts.dart';
export 'src/kdbx/kdbx_document_files.dart';
