/// The contact record: vCard 4.0 (RFC 6350) property by property.
library;

import 'deep_equality.dart';

/// The parameter key a known property's vCard group is kept under.
///
/// A vCard property may carry a group prefix (`item1.EMAIL`), which Apple's
/// exports use to tie a property to its `item1.X-ABLabel`. A group is no
/// parameter, so it is kept in [ContactEntry.params] / [ContactValue.params]
/// under this key, which no vCard parameter can have: a parameter name is
/// letters, digits and `-`.
const String contactGroupKey = '.group';

/// A single-valued property's value with the parameters it was written with.
///
/// The map form is the bare value when [params] is empty, else
/// `{value, params}`.
final class ContactValue<T extends Object> {
  /// A value with no parameters, or with [params] kept verbatim.
  const ContactValue(this.value, {this.params = const {}});

  /// The value.
  final T value;

  /// Parameters, by upper-case name, each value as written (quotes kept);
  /// the vCard group under [contactGroupKey].
  final Map<String, String> params;

  @override
  bool operator ==(Object other) =>
      other is ContactValue<T> &&
      deepEquals(value, other.value) &&
      deepEquals(params, other.params);

  @override
  int get hashCode => deepHash([value, params]);

  @override
  String toString() => 'ContactValue($value, $params)';
}

/// One occurrence of a repeated property: its value, `TYPE`, `PREF`, `LABEL`
/// and the other parameters.
///
/// The map form is `{value, type, pref, label, params}`, each omitted when
/// absent.
final class ContactEntry<T extends Object> {
  /// An entry.
  const ContactEntry(
    this.value, {
    this.type = const [],
    this.pref,
    this.label,
    this.params = const {},
  });

  /// The value.
  final T value;

  /// vCard's `TYPE` values, lower-case (`work`, `home`, `cell`, …).
  final List<String> type;

  /// vCard's `PREF`, 1 to 100, 1 the most preferred.
  final int? pref;

  /// vCard's `LABEL` (an address's printed form).
  final String? label;

  /// The other parameters, by upper-case name, each value as written; the
  /// vCard group under [contactGroupKey].
  final Map<String, String> params;

  @override
  bool operator ==(Object other) =>
      other is ContactEntry<T> &&
      deepEquals(value, other.value) &&
      deepEquals(type, other.type) &&
      pref == other.pref &&
      label == other.label &&
      deepEquals(params, other.params);

  @override
  int get hashCode => deepHash([value, type, pref, label, params]);

  @override
  String toString() => 'ContactEntry($value, type: $type, pref: $pref)';
}

/// The structured name, vCard's `N`: each component a list of values.
final class ContactName {
  /// A name.
  const ContactName({
    this.family = const [],
    this.given = const [],
    this.additional = const [],
    this.prefixes = const [],
    this.suffixes = const [],
  });

  /// Family names.
  final List<String> family;

  /// Given names.
  final List<String> given;

  /// Additional names.
  final List<String> additional;

  /// Honorific prefixes.
  final List<String> prefixes;

  /// Honorific suffixes.
  final List<String> suffixes;

  /// The components in vCard's order.
  List<List<String>> get components => [
    family,
    given,
    additional,
    prefixes,
    suffixes,
  ];

  /// The name as a reader writes it: prefixes, given, additional, family,
  /// suffixes; empty when every component is.
  String get display => [
    ...prefixes,
    ...given,
    ...additional,
    ...family,
    ...suffixes,
  ].where((s) => s.isNotEmpty).join(' ');

  @override
  bool operator ==(Object other) =>
      other is ContactName && deepEquals(components, other.components);

  @override
  int get hashCode => deepHash(components);
}

/// A postal address, vCard's `ADR`: each component a list of values.
final class ContactAddress {
  /// An address.
  const ContactAddress({
    this.pobox = const [],
    this.ext = const [],
    this.street = const [],
    this.locality = const [],
    this.region = const [],
    this.code = const [],
    this.country = const [],
  });

  /// Post office box.
  final List<String> pobox;

  /// Extended address (apartment, suite).
  final List<String> ext;

  /// Street address.
  final List<String> street;

  /// Locality (city).
  final List<String> locality;

  /// Region (state, province).
  final List<String> region;

  /// Postal code.
  final List<String> code;

  /// Country.
  final List<String> country;

  /// The components in vCard's order.
  List<List<String>> get components => [
    pobox,
    ext,
    street,
    locality,
    region,
    code,
    country,
  ];

  @override
  bool operator ==(Object other) =>
      other is ContactAddress && deepEquals(components, other.components);

  @override
  int get hashCode => deepHash(components);
}

/// The organisation, vCard's `ORG`: its name and its units.
final class ContactOrg {
  /// An organisation.
  const ContactOrg(this.name, {this.units = const []});

  /// The organisation's name.
  final String name;

  /// Its units, outermost first.
  final List<String> units;

  @override
  bool operator ==(Object other) =>
      other is ContactOrg &&
      name == other.name &&
      deepEquals(units, other.units);

  @override
  int get hashCode => deepHash([name, units]);
}

/// A vCard property the record does not name, kept as read: another
/// vendor's `X-` property or one of vCard's own (`GENDER`, `IMPP`, …).
final class ContactProperty {
  /// A property.
  const ContactProperty(this.name, this.value, {this.params = const {}});

  /// The property name as written, its group prefix included (`item1.X-ABLabel`).
  final String name;

  /// The parameters, by upper-case name, each value as written.
  final Map<String, String> params;

  /// The value as written, escapes included.
  final String value;

  @override
  bool operator ==(Object other) =>
      other is ContactProperty &&
      name == other.name &&
      value == other.value &&
      deepEquals(params, other.params);

  @override
  int get hashCode => deepHash([name, value, params]);

  @override
  String toString() => 'ContactProperty($name, $value)';
}

/// The values of vCard's `KIND`.
abstract final class ContactKind {
  /// A person; the default when `KIND` is absent.
  static const individual = 'individual';

  /// An organisation.
  static const org = 'org';

  /// A group of contacts.
  static const group = 'group';

  /// A place.
  static const location = 'location';
}

/// A contact: a person or an organisation, the vCard 4.0 properties the
/// record names, each with its parameters, and every other property kept in
/// [extra]. Identified by its [uid], compared as written.
final class Contact {
  /// A contact.
  const Contact({
    required this.uid,
    this.uidParams = const {},
    this.kind,
    this.fn,
    this.n,
    this.nickname = const [],
    this.photo,
    this.bday,
    this.adr = const [],
    this.tel = const [],
    this.email = const [],
    this.org,
    this.title,
    this.role,
    this.url = const [],
    this.note,
    this.categories = const [],
    this.rev,
    this.extra = const [],
    this.other = const {},
  });

  /// vCard's `UID`: any URI (`urn:uuid:…` when minted).
  final String uid;

  /// The parameters `UID` was written with.
  final Map<String, String> uidParams;

  /// `KIND`: one of [ContactKind]'s values, or another as written.
  final ContactValue<String>? kind;

  /// `FN`: the formatted name.
  final ContactValue<String>? fn;

  /// `N`: the structured name.
  final ContactValue<ContactName>? n;

  /// `NICKNAME`: each line's nicknames.
  final List<ContactEntry<List<String>>> nickname;

  /// `PHOTO`: a URI, or a `data:` URI with the image.
  final ContactValue<String>? photo;

  /// `BDAY`: a date, a date without a year (`--MMDD`), or text.
  final ContactValue<String>? bday;

  /// `ADR`: postal addresses.
  final List<ContactEntry<ContactAddress>> adr;

  /// `TEL`: phone numbers, as written.
  final List<ContactEntry<String>> tel;

  /// `EMAIL`: email addresses.
  final List<ContactEntry<String>> email;

  /// `ORG`: the organisation and its units.
  final ContactValue<ContactOrg>? org;

  /// `TITLE`: the job title.
  final ContactValue<String>? title;

  /// `ROLE`: the role.
  final ContactValue<String>? role;

  /// `URL`: web addresses.
  final List<ContactEntry<String>> url;

  /// `NOTE`: free text.
  final ContactValue<String>? note;

  /// `CATEGORIES`: each line's groups.
  final List<ContactEntry<List<String>>> categories;

  /// `REV`: the last revision, a UTC timestamp as written.
  final ContactValue<String>? rev;

  /// The properties the record does not name, in the order read.
  final List<ContactProperty> extra;

  /// Record keys a later version of the record knows and this one does not,
  /// kept verbatim (never produced from a `.vcf` file).
  final Map<String, Object?> other;

  /// The kind, [ContactKind.individual] when `KIND` is absent.
  String get kindValue => kind?.value ?? ContactKind.individual;

  /// The groups the contact is in: every `CATEGORIES` value, in order.
  List<String> get groups => [for (final e in categories) ...e.value];

  /// The name to show: `FN`, else the structured name, else the
  /// organisation, else the first email address, else the [uid].
  String get displayName {
    final formatted = fn?.value.trim() ?? '';
    if (formatted.isNotEmpty) return formatted;
    final structured = n?.value.display ?? '';
    if (structured.isNotEmpty) return structured;
    final organisation = org?.value.name ?? '';
    if (organisation.isNotEmpty) return organisation;
    if (email.isNotEmpty) return email.first.value;
    return uid;
  }

  /// A copy with the given fields replaced.
  Contact copyWith({
    String? uid,
    Map<String, String>? uidParams,
    ContactValue<String>? kind,
    ContactValue<String>? fn,
    ContactValue<ContactName>? n,
    List<ContactEntry<List<String>>>? nickname,
    ContactValue<String>? photo,
    ContactValue<String>? bday,
    List<ContactEntry<ContactAddress>>? adr,
    List<ContactEntry<String>>? tel,
    List<ContactEntry<String>>? email,
    ContactValue<ContactOrg>? org,
    ContactValue<String>? title,
    ContactValue<String>? role,
    List<ContactEntry<String>>? url,
    ContactValue<String>? note,
    List<ContactEntry<List<String>>>? categories,
    ContactValue<String>? rev,
    List<ContactProperty>? extra,
    Map<String, Object?>? other,
  }) => Contact(
    uid: uid ?? this.uid,
    uidParams: uidParams ?? this.uidParams,
    kind: kind ?? this.kind,
    fn: fn ?? this.fn,
    n: n ?? this.n,
    nickname: nickname ?? this.nickname,
    photo: photo ?? this.photo,
    bday: bday ?? this.bday,
    adr: adr ?? this.adr,
    tel: tel ?? this.tel,
    email: email ?? this.email,
    org: org ?? this.org,
    title: title ?? this.title,
    role: role ?? this.role,
    url: url ?? this.url,
    note: note ?? this.note,
    categories: categories ?? this.categories,
    rev: rev ?? this.rev,
    extra: extra ?? this.extra,
    other: other ?? this.other,
  );

  /// A copy whose `REV` is [at] (UTC, to the second): what an edit writes.
  Contact touched(DateTime at) =>
      copyWith(rev: ContactValue(formatContactTimestamp(at)));

  List<Object?> get _fields => [
    uid,
    uidParams,
    kind,
    fn,
    n,
    nickname,
    photo,
    bday,
    adr,
    tel,
    email,
    org,
    title,
    role,
    url,
    note,
    categories,
    rev,
    extra,
    other,
  ];

  @override
  bool operator ==(Object other) =>
      other is Contact && deepEquals(_fields, other._fields);

  @override
  int get hashCode => deepHash(_fields);

  @override
  String toString() => 'Contact($uid, $displayName)';
}

/// [at] as vCard's UTC timestamp, `YYYYMMDDTHHMMSSZ`.
String formatContactTimestamp(DateTime at) {
  final u = at.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}'
      'T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

/// A `REV` value as a UTC instant, or null when it is not one: the basic
/// form `YYYYMMDDTHHMMSSZ` and the extended ISO form are read.
DateTime? parseContactTimestamp(String text) {
  final basic = RegExp(
    r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$',
  ).firstMatch(text.trim());
  if (basic != null) {
    final p = [for (var i = 1; i <= 6; i++) int.parse(basic.group(i)!)];
    return DateTime.utc(p[0], p[1], p[2], p[3], p[4], p[5]);
  }
  final iso = DateTime.tryParse(text.trim());
  return iso?.toUtc();
}
