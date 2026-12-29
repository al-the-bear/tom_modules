/// The body types of the format (D1 §3.1 field 19): a section's `body_type`
/// names its kind. Webwork's vendor types are YAML mappings; a `text/*`
/// type's body is a string.
abstract final class TomDocumentBodyTypes {
  static const String vendorPrefix = 'application/vnd.tom.webwork.';

  static const String richtext = '${vendorPrefix}richtext+yaml';
  static const String markdown = 'text/markdown';
  static const String spreadsheet = '${vendorPrefix}spreadsheet+yaml';
  static const String list = '${vendorPrefix}list+yaml';
  static const String kanban = '${vendorPrefix}kanban+yaml';
  static const String calendar = '${vendorPrefix}calendar+yaml';
  static const String password = '${vendorPrefix}password+yaml';
  static const String dataset = '${vendorPrefix}dataset+yaml';
  static const String script = '${vendorPrefix}script+yaml';
  static const String journal = '${vendorPrefix}journal+yaml';
  static const String mindmap = '${vendorPrefix}mindmap+yaml';
  static const String smartlist = '${vendorPrefix}smartlist+yaml';
  static const String contacts = '${vendorPrefix}contacts+yaml';

  /// Whether [bodyType] is a text type (`text/*`): its body is a string.
  static bool isText(String bodyType) => bodyType.startsWith('text/');
}
