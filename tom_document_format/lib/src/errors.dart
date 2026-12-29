/// A document that breaks the format (D2 §8.3): what is wrong, and the
/// section it is in when one is known.
class TomDocumentFormatException implements Exception {
  const TomDocumentFormatException(this.message, {this.sectionId});

  final String message;
  final String? sectionId;

  @override
  String toString() =>
      'TomDocumentFormatException: $message'
      '${sectionId == null ? '' : ' (section $sectionId)'}';
}

/// A fragment the YAML parser refuses because a tab sits in a block
/// scalar's indentation (D33 §2.5), at [line] (1-based).
class TomDocumentBlockScalarTabException extends TomDocumentFormatException {
  TomDocumentBlockScalarTabException(this.line, {this.parserMessage})
    : super('a tab in a block scalar\'s indentation at line $line');

  final int line;

  /// What the parser said.
  final String? parserMessage;
}
