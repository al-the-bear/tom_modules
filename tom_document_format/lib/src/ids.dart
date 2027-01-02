import 'package:tom_basics/utilities.dart';

/// [id] in its canonical form (D1 §2.3): a UUID-shaped id in lower case,
/// any other id as it is.
String tomDocumentCanonicalId(String id) =>
    _uuidShape.hasMatch(id) ? id.toLowerCase() : id;

/// Whether [value] is UUID-shaped.
bool tomDocumentIsUuid(String value) => _uuidShape.hasMatch(value);

final _uuidShape = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// The short id of D1 §5.2: the first eight hexadecimal digits of a UUID-shaped
/// id, or of the SHA-256 of any other id's UTF-8 bytes — so a date-code id
/// still names a portable file.
String tomDocumentPartShortId(String id) => tomDocumentIsUuid(id)
    ? tomShortId(id)
    : tomSha256OfText(id).substring(0, 8);

/// A section's file name inside a bundle (D1 §5.2):
/// `<headline-slug>--<short-id>.webwork.yaml`. The name is for people; the
/// identity is the id in the manifest.
String tomDocumentPartFileName(String id, String headline) =>
    '${tomSlugify(headline)}--${tomDocumentPartShortId(id)}.webwork.yaml';
