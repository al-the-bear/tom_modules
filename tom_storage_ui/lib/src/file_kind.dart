/// The kinds of file an application opens and saves.
///
/// The dialogs and flows of this package know no format: an application
/// names its kinds — what a file of each is called, what it ends in — and
/// every check that a locator names a file is made against them.
library;

/// One kind of file an application offers: a document format, a plain-text
/// file.
class TomStorageFileKind {
  const TomStorageFileKind({
    required this.id,
    required this.extension,
    required this.label,
    this.description,
    this.contentType,
    this.isDirectory = false,
  });

  /// A stable id — what the save-as dialog's choice is keyed by.
  final String id;

  /// What a file of this kind ends in, the dot included (`.txt`,
  /// `.webwork.zip`).
  final String extension;

  /// The kind as a person names it, the application's own text.
  final String label;

  /// One line on what choosing this kind means, the application's own text;
  /// the save-as dialog shows it under the label.
  final String? description;

  /// The content type, where the kind has one (`text/plain`).
  final String? contentType;

  /// Whether a file of this kind is a folder (a bundle) rather than a file.
  final bool isDirectory;

  /// The kind of [locator] among [kinds] — the one whose extension it ends
  /// in, the longest when several do (`.webwork.zip` before `.webwork`), in
  /// any case — or null when it names none. A trailing `/` (a folder) is
  /// ignored.
  static TomStorageFileKind? of(
    Iterable<TomStorageFileKind> kinds,
    String locator,
  ) {
    final name = _withoutTrailingSlash(locator.trim()).toLowerCase();
    TomStorageFileKind? found;
    for (final kind in kinds) {
      if (name.endsWith(kind.extension.toLowerCase()) &&
          (found == null || kind.extension.length > found.extension.length)) {
        found = kind;
      }
    }
    return found;
  }

  @override
  String toString() => 'TomStorageFileKind($id, $extension)';
}

String _withoutTrailingSlash(String text) {
  var result = text;
  while (result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}

/// A title as a file name — what a new file is called where it is stored,
/// before its kind's extension. Every run of characters outside letters,
/// digits, `.`, `_` and `-` becomes one `-`; an empty title is `untitled`.
String tomStorageSlug(String title) {
  final trimmed = title.trim();
  if (trimmed.isEmpty) return 'untitled';
  return trimmed.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
}

/// The name the file at [locator] goes by: its last path segment, without
/// its kind's extension when it is one of [kinds] — what the save-as dialog
/// offers as the copy's name.
String tomStorageNameOf(String locator, Iterable<TomStorageFileKind> kinds) {
  final path = _withoutTrailingSlash(locator);
  final cut = path.lastIndexOf(RegExp(r'[/\\:]'));
  final last = cut < 0 ? path : path.substring(cut + 1);
  final kind = TomStorageFileKind.of(kinds, last);
  return kind == null
      ? last
      : last.substring(0, last.length - kind.extension.length);
}
