/// Contacts as vCard 4.0 records: the record, `.vcf` reading and writing,
/// import matched by `UID`, merge per record, and the map form a document
/// stores a contacts list in.
library;

export 'src/contact.dart';
export 'src/contacts_import.dart';
export 'src/contacts_merge.dart';
export 'src/contacts_section_codec.dart';
export 'src/vcard_codec.dart';
