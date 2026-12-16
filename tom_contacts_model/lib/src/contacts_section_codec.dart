/// The map form of a contacts list: what a document stores as the body of a
/// contacts section.
library;

import 'contact.dart';

/// The record keys in the order they are written; [other] keys
/// follow, sorted.
const List<String> contactRecordKeys = [
  'uid',
  'kind',
  'fn',
  'n',
  'nickname',
  'photo',
  'bday',
  'adr',
  'tel',
  'email',
  'org',
  'title',
  'role',
  'url',
  'note',
  'categories',
  'rev',
  'extra',
];

/// An entry's keys in the order they are written.
const List<String> contactEntryKeys = [
  'value',
  'type',
  'pref',
  'label',
  'params',
];

const _nameKeys = ['family', 'given', 'additional', 'prefixes', 'suffixes'];
const _addressKeys = [
  'pobox',
  'ext',
  'street',
  'locality',
  'region',
  'code',
  'country',
];

/// A contacts body that is not a contacts list: [path] names where.
final class ContactsFormatException extends FormatException {
  /// An exception at [path].
  ContactsFormatException(this.path, String message) : super(message);

  /// Where in the body, e.g. `contacts[3].uid`.
  final String path;

  @override
  String toString() => 'ContactsFormatException: $path: $message';
}

/// Reads and writes a contacts list in its map form: `{contacts: [record…]}`,
/// each record's keys in [contactRecordKeys]' order, each omitted when
/// absent.
///
/// A single-valued property is its value, or `{value, params}` when it has
/// parameters; a repeated one is a list of `{value, type, pref, label,
/// params}`; a component of `N` or `ADR`, and a value of `NICKNAME` or
/// `CATEGORIES`, is a string, or a list when it holds several.
final class ContactsSectionCodec {
  /// The codec.
  const ContactsSectionCodec();

  /// The body key holding the list.
  static const String bodyKey = 'contacts';

  /// The contacts of [body]; an absent or empty body is no contacts.
  ///
  /// Throws [ContactsFormatException] for a body that is not a contacts list
  /// or a record without a `uid`.
  List<Contact> decode(Map<Object?, Object?>? body) {
    final list = body?[bodyKey];
    if (list == null) return const [];
    if (list is! List) {
      throw ContactsFormatException(bodyKey, 'is not a list');
    }
    return [
      for (var i = 0; i < list.length; i++)
        recordFromMap(list[i], path: '$bodyKey[$i]'),
    ];
  }

  /// The body of [contacts]: `{contacts: [...]}`.
  Map<String, Object?> encode(Iterable<Contact> contacts) => {
    bodyKey: [for (final c in contacts) recordToMap(c)],
  };

  /// [body] read and written again: the canonical form a writer stores.
  Map<String, Object?> normalize(Map<Object?, Object?> body) =>
      encode(decode(body));

  /// One record in its map form.
  Map<String, Object?> recordToMap(Contact c) {
    final map = <String, Object?>{
      'uid': _single(c.uid, c.uidParams),
      if (c.kind != null) 'kind': _value(c.kind!, (v) => v),
      if (c.fn != null) 'fn': _value(c.fn!, (v) => v),
      if (c.n != null) 'n': _value(c.n!, _nameToMap),
      if (c.nickname.isNotEmpty)
        'nickname': [for (final e in c.nickname) _entry(e, _strings)],
      if (c.photo != null) 'photo': _value(c.photo!, (v) => v),
      if (c.bday != null) 'bday': _value(c.bday!, (v) => v),
      if (c.adr.isNotEmpty)
        'adr': [for (final e in c.adr) _entry(e, _addressToMap)],
      if (c.tel.isNotEmpty) 'tel': [for (final e in c.tel) _entry(e, _id)],
      if (c.email.isNotEmpty)
        'email': [for (final e in c.email) _entry(e, _id)],
      if (c.org != null) 'org': _value(c.org!, _orgToMap),
      if (c.title != null) 'title': _value(c.title!, (v) => v),
      if (c.role != null) 'role': _value(c.role!, (v) => v),
      if (c.url.isNotEmpty) 'url': [for (final e in c.url) _entry(e, _id)],
      if (c.note != null) 'note': _value(c.note!, (v) => v),
      if (c.categories.isNotEmpty)
        'categories': [for (final e in c.categories) _entry(e, _strings)],
      if (c.rev != null) 'rev': _value(c.rev!, (v) => v),
      if (c.extra.isNotEmpty)
        'extra': [
          for (final p in c.extra)
            {
              'name': p.name,
              if (p.params.isNotEmpty) 'params': {...p.params},
              'value': p.value,
            },
        ],
    };
    final others = c.other.keys.toList()..sort();
    for (final key in others) {
      map[key] = c.other[key];
    }
    return map;
  }

  /// One record from its map form; [path] names it in an error.
  Contact recordFromMap(Object? raw, {String path = 'record'}) {
    if (raw is! Map) throw ContactsFormatException(path, 'is not a mapping');
    final uidRaw = raw['uid'];
    final uid = _unwrap(uidRaw, '$path.uid');
    final uidValue = uid.$1;
    if (uidValue is! String || uidValue.isEmpty) {
      throw ContactsFormatException('$path.uid', 'is required');
    }
    ContactValue<T>? single<T extends Object>(
      String key,
      T Function(Object, String) read,
    ) {
      if (!raw.containsKey(key) || raw[key] == null) return null;
      final (value, params) = _unwrap(raw[key], '$path.$key');
      return ContactValue(read(value!, '$path.$key'), params: params);
    }

    List<ContactEntry<T>> repeated<T extends Object>(
      String key,
      T Function(Object, String) read,
    ) {
      final list = raw[key];
      if (list == null) return const [];
      if (list is! List)
        throw ContactsFormatException('$path.$key', 'is not a list');
      return [
        for (var i = 0; i < list.length; i++)
          _readEntry(list[i], '$path.$key[$i]', read),
      ];
    }

    final known = contactRecordKeys.toSet();
    return Contact(
      uid: uidValue,
      uidParams: uid.$2,
      kind: single('kind', _readString),
      fn: single('fn', _readString),
      n: single('n', _readName),
      nickname: repeated('nickname', _readStrings),
      photo: single('photo', _readString),
      bday: single('bday', _readString),
      adr: repeated('adr', _readAddress),
      tel: repeated('tel', _readString),
      email: repeated('email', _readString),
      org: single('org', _readOrg),
      title: single('title', _readString),
      role: single('role', _readString),
      url: repeated('url', _readString),
      note: single('note', _readString),
      categories: repeated('categories', _readStrings),
      rev: single('rev', _readString),
      extra: _readExtra(raw['extra'], '$path.extra'),
      other: {
        for (final entry in raw.entries)
          if (!known.contains(entry.key)) '${entry.key}': entry.value,
      },
    );
  }

  // ---- writing ----

  static Object _single(Object value, Map<String, String> params) =>
      params.isEmpty
      ? value
      : {
          'value': value,
          'params': {...params},
        };

  static Object _value<T extends Object>(
    ContactValue<T> v,
    Object Function(T) write,
  ) => _single(write(v.value), v.params);

  static Object _entry<T extends Object>(
    ContactEntry<T> e,
    Object Function(T) write,
  ) => {
    'value': write(e.value),
    if (e.type.isNotEmpty) 'type': [...e.type],
    if (e.pref != null) 'pref': e.pref,
    if (e.label != null) 'label': e.label,
    if (e.params.isNotEmpty) 'params': {...e.params},
  };

  static Object _id(String v) => v;

  static Object _strings(List<String> v) => v.length == 1 ? v.single : [...v];

  static Object _nameToMap(ContactName n) {
    final parts = n.components;
    return {
      for (var i = 0; i < _nameKeys.length; i++)
        if (parts[i].isNotEmpty) _nameKeys[i]: _strings(parts[i]),
    };
  }

  static Object _addressToMap(ContactAddress a) {
    final parts = a.components;
    return {
      for (var i = 0; i < _addressKeys.length; i++)
        if (parts[i].isNotEmpty) _addressKeys[i]: _strings(parts[i]),
    };
  }

  static Object _orgToMap(ContactOrg o) => o.units.isEmpty
      ? o.name
      : {
          'name': o.name,
          'units': [...o.units],
        };

  // ---- reading ----

  /// A single-valued property's value and parameters: the bare value, or
  /// `{value, params}` — told apart by the `value` key, which no `N` or
  /// `ORG` mapping has.
  static (Object?, Map<String, String>) _unwrap(Object? raw, String path) {
    if (raw is Map && raw.containsKey('value')) {
      return (raw['value'], _readParams(raw['params'], '$path.params'));
    }
    return (raw, const {});
  }

  static ContactEntry<T> _readEntry<T extends Object>(
    Object? raw,
    String path,
    T Function(Object, String) read,
  ) {
    if (raw is! Map || !raw.containsKey('value')) {
      // A bare value is an entry with no parameters.
      if (raw == null) throw ContactsFormatException(path, 'is empty');
      return ContactEntry(read(raw, path));
    }
    final pref = raw['pref'];
    final label = raw['label'];
    return ContactEntry(
      read(raw['value'] as Object, '$path.value'),
      type: _readStrings(raw['type'] ?? const <String>[], '$path.type'),
      pref: pref == null ? null : (pref is int ? pref : int.tryParse('$pref')),
      label: label?.toString(),
      params: _readParams(raw['params'], '$path.params'),
    );
  }

  static String _readString(Object raw, String path) {
    if (raw is String) return raw;
    if (raw is num || raw is bool || raw is DateTime) return '$raw';
    throw ContactsFormatException(path, 'is not text');
  }

  static List<String> _readStrings(Object? raw, String path) {
    if (raw == null) return const [];
    if (raw is List)
      return [for (final v in raw) _readString(v as Object, path)];
    return [_readString(raw, path)];
  }

  static ContactName _readName(Object raw, String path) {
    if (raw is! Map) throw ContactsFormatException(path, 'is not a mapping');
    List<String> part(String key) => _readStrings(raw[key], '$path.$key');
    return ContactName(
      family: part('family'),
      given: part('given'),
      additional: part('additional'),
      prefixes: part('prefixes'),
      suffixes: part('suffixes'),
    );
  }

  static ContactAddress _readAddress(Object raw, String path) {
    if (raw is! Map) throw ContactsFormatException(path, 'is not a mapping');
    List<String> part(String key) => _readStrings(raw[key], '$path.$key');
    return ContactAddress(
      pobox: part('pobox'),
      ext: part('ext'),
      street: part('street'),
      locality: part('locality'),
      region: part('region'),
      code: part('code'),
      country: part('country'),
    );
  }

  static ContactOrg _readOrg(Object raw, String path) {
    if (raw is Map) {
      return ContactOrg(
        _readString(raw['name'] ?? '', '$path.name'),
        units: _readStrings(raw['units'], '$path.units'),
      );
    }
    return ContactOrg(_readString(raw, path));
  }

  static Map<String, String> _readParams(Object? raw, String path) {
    if (raw == null) return const {};
    if (raw is! Map) throw ContactsFormatException(path, 'is not a mapping');
    return {for (final e in raw.entries) '${e.key}': '${e.value}'};
  }

  static List<ContactProperty> _readExtra(Object? raw, String path) {
    if (raw == null) return const [];
    if (raw is! List) throw ContactsFormatException(path, 'is not a list');
    return [
      for (var i = 0; i < raw.length; i++)
        if (raw[i] case final Map p)
          ContactProperty(
            _readString(p['name'] ?? '', '$path[$i].name'),
            _readString(p['value'] ?? '', '$path[$i].value'),
            params: _readParams(p['params'], '$path[$i].params'),
          )
        else
          throw ContactsFormatException('$path[$i]', 'is not a mapping'),
    ];
  }
}
