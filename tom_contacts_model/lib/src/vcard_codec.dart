/// `.vcf` reading and writing: vCard 4.0 (RFC 6350), vCard 3.0 read as well.
library;

import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'contact.dart';

/// What a `.vcf` reader could not take, by kind; a host words it.
enum VCardProblemKind {
  /// A `BEGIN:VCARD` without its `END:VCARD`: the card is dropped.
  unclosedCard,

  /// A content line without a `:`: the line is dropped.
  malformedLine,

  /// A line outside any card: dropped.
  outsideCard,

  /// A card's `VERSION` is neither 3.0 nor 4.0: read as 4.0.
  unknownVersion,

  /// A card had no `UID`: one was minted ([VCardProblem.detail] names it).
  mintedUid,
}

/// One finding of a read: its kind, the 1-based line it starts on, and the
/// text concerned (the line, the version, the minted id).
final class VCardProblem {
  /// A finding.
  const VCardProblem(this.kind, this.line, this.detail);

  /// What happened.
  final VCardProblemKind kind;

  /// The physical line (1-based) the finding is about.
  final int line;

  /// The text concerned.
  final String detail;

  @override
  String toString() => 'VCardProblem(${kind.name}, line $line, $detail)';
}

/// The cards of a `.vcf` file and what reading them found.
final class VCardReadResult {
  /// A result.
  const VCardReadResult(this.contacts, this.problems);

  /// The cards, in file order.
  final List<Contact> contacts;

  /// The findings, in file order.
  final List<VCardProblem> problems;
}

/// Reads and writes `.vcf` text.
///
/// Reading unfolds lines, splits parameters (quoted values included), maps
/// the properties the record names onto a [Contact] and keeps every other one
/// in [Contact.extra] as written. vCard 3.0 is read too: `TYPE=pref` becomes
/// `PREF=1` and an inline `PHOTO;ENCODING=b` a `data:` URI.
///
/// Writing emits vCard 4.0: `VERSION:4.0` on every card, text escaped, lines
/// folded at 75 octets, `CRLF` line ends, UTF-8.
final class VCardCodec {
  /// A codec; [mintUid] makes the id of a card without a `UID`
  /// (`urn:uuid:` and a random UUID by default).
  VCardCodec({String Function()? mintUid})
    : _mintUid = mintUid ?? (() => 'urn:uuid:${const Uuid().v4()}');

  final String Function() _mintUid;

  // ------------------------------------------------------------------ read

  /// The cards of [text].
  VCardReadResult decode(String text) {
    final contacts = <Contact>[];
    final problems = <VCardProblem>[];
    _CardBuilder? card;
    for (final line in _unfold(text)) {
      if (line.text.trim().isEmpty) continue;
      final parsed = _parseLine(line.text);
      if (parsed == null) {
        problems.add(
          VCardProblem(
            card == null
                ? VCardProblemKind.outsideCard
                : VCardProblemKind.malformedLine,
            line.number,
            line.text,
          ),
        );
        continue;
      }
      final upper = parsed.name.toUpperCase();
      if (upper == 'BEGIN' && parsed.value.toUpperCase() == 'VCARD') {
        if (card != null) {
          problems.add(
            VCardProblem(
              VCardProblemKind.unclosedCard,
              card.line,
              'BEGIN:VCARD',
            ),
          );
        }
        card = _CardBuilder(line.number);
        continue;
      }
      if (card == null) {
        problems.add(
          VCardProblem(VCardProblemKind.outsideCard, line.number, line.text),
        );
        continue;
      }
      if (upper == 'END' && parsed.value.toUpperCase() == 'VCARD') {
        contacts.add(card.build(_mintUid, problems));
        card = null;
        continue;
      }
      if (upper == 'VERSION' && parsed.group == null) {
        final version = parsed.value.trim();
        if (version != '4.0' && version != '3.0') {
          problems.add(
            VCardProblem(VCardProblemKind.unknownVersion, line.number, version),
          );
        }
        card.version = version;
        continue;
      }
      card.add(parsed);
    }
    if (card != null) {
      problems.add(
        VCardProblem(VCardProblemKind.unclosedCard, card.line, 'BEGIN:VCARD'),
      );
    }
    return VCardReadResult(contacts, problems);
  }

  // ----------------------------------------------------------------- write

  /// [contacts] as one `.vcf` file of vCard 4.0 cards.
  String encode(Iterable<Contact> contacts) {
    final out = StringBuffer();
    for (final c in contacts) {
      for (final line in _cardLines(c)) {
        out
          ..write(_fold(line))
          ..write('\r\n');
      }
    }
    return out.toString();
  }

  /// The cards of [contacts] in [group] (a `CATEGORIES` value).
  String encodeGroup(Iterable<Contact> contacts, String group) =>
      encode(contacts.where((c) => c.groups.contains(group)));

  List<String> _cardLines(Contact c) {
    final lines = <String>['BEGIN:VCARD', 'VERSION:4.0'];
    void single<T extends Object>(
      String name,
      ContactValue<T>? v,
      String Function(T) write,
    ) {
      if (v == null) return;
      lines.add(_line(name, _paramsOf(v.params), write(v.value), v.params));
    }

    void repeated<T extends Object>(
      String name,
      List<ContactEntry<T>> entries,
      String Function(T) write,
    ) {
      for (final e in entries) {
        final params = <String>[
          if (e.type.isNotEmpty) 'TYPE=${e.type.join(',')}',
          if (e.pref != null) 'PREF=${e.pref}',
          if (e.label != null) 'LABEL=${_quoteParam(e.label!)}',
          ..._paramsOf(e.params),
        ];
        lines.add(_line(name, params, write(e.value), e.params));
      }
    }

    lines.add(_line('UID', _paramsOf(c.uidParams), c.uid, c.uidParams));
    single('KIND', c.kind, _escape);
    single('FN', c.fn, _escape);
    single('N', c.n, (n) => _structured(n.components));
    repeated('NICKNAME', c.nickname, _list);
    single('PHOTO', c.photo, (v) => v);
    single('BDAY', c.bday, _escape);
    repeated('ADR', c.adr, (a) => _structured(a.components));
    repeated('TEL', c.tel, _escape);
    repeated('EMAIL', c.email, _escape);
    single('ORG', c.org, (o) => [o.name, ...o.units].map(_escape).join(';'));
    single('TITLE', c.title, _escape);
    single('ROLE', c.role, _escape);
    repeated('URL', c.url, (v) => v);
    single('NOTE', c.note, _escape);
    repeated('CATEGORIES', c.categories, _list);
    single('REV', c.rev, (v) => v);
    for (final p in c.extra) {
      final params = [for (final e in p.params.entries) '${e.key}=${e.value}'];
      lines.add(
        params.isEmpty
            ? '${p.name}:${p.value}'
            : '${p.name};${params.join(';')}:${p.value}',
      );
    }
    lines.add('END:VCARD');
    return lines;
  }

  static String _line(
    String name,
    List<String> params,
    String value,
    Map<String, String> raw,
  ) {
    final group = raw[contactGroupKey];
    final head = group == null ? name : '$group.$name';
    return params.isEmpty ? '$head:$value' : '$head;${params.join(';')}:$value';
  }

  static List<String> _paramsOf(Map<String, String> params) => [
    for (final e in params.entries)
      if (e.key != contactGroupKey) '${e.key}=${e.value}',
  ];

  static String _list(List<String> values) => values.map(_escape).join(',');

  static String _structured(List<List<String>> components) =>
      components.map((c) => c.map(_escape).join(',')).join(';');

  /// RFC 6350 §3.4: backslash, comma, semicolon and newline escaped.
  static String _escape(String text) => text
      .replaceAll(r'\', r'\\')
      .replaceAll('\r\n', r'\n')
      .replaceAll('\n', r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');

  /// A parameter value, quoted, with RFC 6868's `^` escapes.
  static String _quoteParam(String text) {
    final escaped = text
        .replaceAll('^', '^^')
        .replaceAll('\r\n', '^n')
        .replaceAll('\n', '^n')
        .replaceAll('"', "^'");
    return '"$escaped"';
  }

  /// RFC 6350 §3.2: lines longer than 75 octets continue on lines starting
  /// with a space; a UTF-8 sequence is never split.
  static String _fold(String line) {
    final bytes = utf8.encode(line);
    if (bytes.length <= 75) return line;
    final out = StringBuffer();
    var start = 0;
    var limit = 75;
    while (start < bytes.length) {
      var end = start + limit;
      if (end >= bytes.length) {
        end = bytes.length;
      } else {
        // Back off to the start of a UTF-8 sequence (not a 10xxxxxx byte).
        while (end > start && (bytes[end] & 0xC0) == 0x80) {
          end--;
        }
      }
      if (start > 0) out.write('\r\n ');
      out.write(utf8.decode(bytes.sublist(start, end)));
      start = end;
      limit = 74;
    }
    return out.toString();
  }
}

// -------------------------------------------------------------- the lexer

final class _PhysicalLine {
  const _PhysicalLine(this.number, this.text);
  final int number;
  final String text;
}

/// Logical lines: a line starting with a space or a tab continues the one
/// before it (RFC 6350 §3.2).
List<_PhysicalLine> _unfold(String text) {
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final out = <_PhysicalLine>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (out.isNotEmpty &&
        line.isNotEmpty &&
        (line.startsWith(' ') || line.startsWith('\t'))) {
      final last = out.removeLast();
      out.add(_PhysicalLine(last.number, last.text + line.substring(1)));
    } else {
      out.add(_PhysicalLine(i + 1, line));
    }
  }
  if (out.isNotEmpty && out.last.text.isEmpty) out.removeLast();
  return out;
}

final class _ContentLine {
  _ContentLine(this.group, this.name, this.params, this.value);

  /// The group prefix, or null.
  final String? group;

  /// The property name as written.
  final String name;

  /// The parameters in order: (NAME upper-case or null for a bare v2.1/3.0
  /// value, value as written).
  final List<(String?, String)> params;

  final String value;
}

/// `[group "."] name *(";" param) ":" value`; null when there is no `:`
/// outside a quoted parameter value.
_ContentLine? _parseLine(String line) {
  var i = 0;
  while (i < line.length && line[i] != ';' && line[i] != ':') {
    i++;
  }
  if (i >= line.length) return null;
  final head = line.substring(0, i);
  final dot = head.indexOf('.');
  final group = dot < 0 ? null : head.substring(0, dot);
  final name = dot < 0 ? head : head.substring(dot + 1);
  if (name.isEmpty) return null;
  final params = <(String?, String)>[];
  while (i < line.length && line[i] == ';') {
    final start = ++i;
    var quoted = false;
    while (i < line.length && (quoted || (line[i] != ';' && line[i] != ':'))) {
      if (line[i] == '"') quoted = !quoted;
      i++;
    }
    final raw = line.substring(start, i);
    final eq = raw.indexOf('=');
    params.add(
      eq < 0
          ? (null, raw)
          : (raw.substring(0, eq).toUpperCase(), raw.substring(eq + 1)),
    );
  }
  if (i >= line.length || line[i] != ':') return null;
  return _ContentLine(group, name, params, line.substring(i + 1));
}

/// A parameter value's parts: split on commas outside quotes, unquoted, with
/// RFC 6868's `^` escapes read.
List<String> _paramValues(String raw) {
  final out = <String>[];
  final current = StringBuffer();
  var quoted = false;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == '"') {
      quoted = !quoted;
    } else if (ch == ',' && !quoted) {
      out.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  out.add(current.toString());
  return out.map(_caret).toList();
}

String _caret(String text) =>
    text.replaceAll('^n', '\n').replaceAll("^'", '"').replaceAll('^^', '^');

/// Text unescaped (RFC 6350 §3.4); an unknown escape keeps its backslash.
String _unescape(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == r'\' && i + 1 < text.length) {
      final next = text[i + 1];
      switch (next) {
        case 'n' || 'N':
          out.write('\n');
        case ',' || ';' || r'\':
          out.write(next);
        default:
          out.write(ch);
          out.write(next);
      }
      i++;
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

/// [text] split on [separator] where it is not escaped, each part still
/// escaped.
List<String> _splitUnescaped(String text, String separator) {
  final out = <String>[];
  final current = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == r'\' && i + 1 < text.length) {
      current
        ..write(ch)
        ..write(text[i + 1]);
      i++;
    } else if (ch == separator) {
      out.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  out.add(current.toString());
  return out;
}

List<String> _textList(String value) => [
  for (final part in _splitUnescaped(value, ','))
    if (part.isNotEmpty) _unescape(part),
];

List<List<String>> _components(String value, int count) {
  final parts = _splitUnescaped(value, ';');
  return [
    for (var i = 0; i < count; i++)
      i < parts.length ? _textList(parts[i]) : const <String>[],
  ];
}

// ------------------------------------------------------------- the card

const _singles = {
  'FN',
  'N',
  'KIND',
  'PHOTO',
  'BDAY',
  'ORG',
  'TITLE',
  'ROLE',
  'NOTE',
  'UID',
  'REV',
};

const _repeated = {'NICKNAME', 'ADR', 'TEL', 'EMAIL', 'URL', 'CATEGORIES'};

final class _CardBuilder {
  _CardBuilder(this.line);

  final int line;
  String version = '4.0';
  final _lines = <_ContentLine>[];

  void add(_ContentLine line) => _lines.add(line);

  Contact build(String Function() mintUid, List<VCardProblem> problems) {
    final seen = <String>{};
    final singles = <String, ContactValue<Object>>{};
    var uid = '';
    var uidParams = const <String, String>{};
    final nickname = <ContactEntry<List<String>>>[];
    final adr = <ContactEntry<ContactAddress>>[];
    final tel = <ContactEntry<String>>[];
    final email = <ContactEntry<String>>[];
    final url = <ContactEntry<String>>[];
    final categories = <ContactEntry<List<String>>>[];
    final extra = <ContactProperty>[];

    for (final l in _lines) {
      final upper = l.name.toUpperCase();
      if (_singles.contains(upper) && seen.add(upper)) {
        final (value, params) = _single(upper, l);
        if (upper == 'UID') {
          uid = value as String;
          uidParams = params;
        } else {
          singles[upper] = ContactValue<Object>(value, params: params);
        }
        continue;
      }
      if (_repeated.contains(upper)) {
        switch (upper) {
          case 'NICKNAME':
            nickname.add(_entry(l, _textList(l.value)));
          case 'CATEGORIES':
            categories.add(_entry(l, _textList(l.value)));
          case 'ADR':
            final c = _components(l.value, 7);
            adr.add(
              _entry(
                l,
                ContactAddress(
                  pobox: c[0],
                  ext: c[1],
                  street: c[2],
                  locality: c[3],
                  region: c[4],
                  code: c[5],
                  country: c[6],
                ),
              ),
            );
          case 'TEL':
            tel.add(_entry(l, _unescape(l.value)));
          case 'EMAIL':
            email.add(_entry(l, _unescape(l.value)));
          case 'URL':
            url.add(_entry(l, l.value));
        }
        continue;
      }
      extra.add(
        ContactProperty(
          l.group == null ? l.name : '${l.group}.${l.name}',
          l.value,
          params: _joined(l.params),
        ),
      );
    }

    if (uid.isEmpty) {
      uid = mintUid();
      problems.add(VCardProblem(VCardProblemKind.mintedUid, line, uid));
    }
    ContactValue<T>? get<T extends Object>(String name) {
      final v = singles[name];
      return v == null ? null : ContactValue<T>(v.value as T, params: v.params);
    }

    return Contact(
      uid: uid,
      uidParams: uidParams,
      kind: get('KIND'),
      fn: get('FN'),
      n: get('N'),
      nickname: nickname,
      photo: get('PHOTO'),
      bday: get('BDAY'),
      adr: adr,
      tel: tel,
      email: email,
      org: get('ORG'),
      title: get('TITLE'),
      role: get('ROLE'),
      url: url,
      note: get('NOTE'),
      categories: categories,
      rev: get('REV'),
      extra: extra,
    );
  }

  /// A single-valued property's value and parameters.
  (Object, Map<String, String>) _single(String upper, _ContentLine l) {
    final params = <String, String>{
      if (l.group != null) contactGroupKey: l.group!,
    };
    var value = l.value;
    // vCard 3.0: an inline binary photo becomes a data: URI.
    if (upper == 'PHOTO') {
      final encoding = _param(l, 'ENCODING')?.toLowerCase();
      if (encoding == 'b' || encoding == 'base64') {
        final type = _param(l, 'TYPE')?.toLowerCase() ?? 'jpeg';
        final mime = type.contains('/') ? type : 'image/$type';
        value = 'data:$mime;base64,${value.replaceAll(RegExp(r'\s'), '')}';
        for (final (name, raw) in l.params) {
          if (name != 'ENCODING' && name != 'TYPE' && name != null) {
            params[name] = raw;
          }
        }
        return (value, params);
      }
    }
    params.addAll(_joined(l.params));
    return switch (upper) {
      'N' => (_name(value), params),
      'ORG' => (_org(value), params),
      'PHOTO' || 'UID' || 'REV' => (value, params),
      _ => (_unescape(value), params),
    };
  }

  /// The parameters by upper-case name, as written; a name given twice has
  /// its values joined by commas, a bare value (vCard 2.1/3.0) is a `TYPE`.
  static Map<String, String> _joined(List<(String?, String)> params) {
    final out = <String, String>{};
    for (final (name, raw) in params) {
      final key = name ?? 'TYPE';
      out[key] = out.containsKey(key) ? '${out[key]},$raw' : raw;
    }
    return out;
  }

  static ContactName _name(String value) {
    final c = _components(value, 5);
    return ContactName(
      family: c[0],
      given: c[1],
      additional: c[2],
      prefixes: c[3],
      suffixes: c[4],
    );
  }

  static ContactOrg _org(String value) {
    final parts = [for (final p in _splitUnescaped(value, ';')) _unescape(p)];
    return ContactOrg(
      parts.first,
      units: [
        for (final u in parts.skip(1))
          if (u.isNotEmpty) u,
      ],
    );
  }

  /// An entry: `TYPE` values lower-case (a 3.0 `pref` type made `PREF=1`),
  /// `PREF`, `LABEL`, the other parameters verbatim, the group kept.
  ContactEntry<T> _entry<T extends Object>(_ContentLine l, T value) {
    final type = <String>[];
    int? pref;
    String? label;
    final params = <String, String>{
      if (l.group != null) contactGroupKey: l.group!,
    };
    for (final (name, raw) in l.params) {
      switch (name) {
        case 'TYPE' || null:
          for (final t in _paramValues(raw)) {
            final lower = t.trim().toLowerCase();
            if (lower == 'pref') {
              pref ??= 1;
            } else if (lower.isNotEmpty && !type.contains(lower)) {
              type.add(lower);
            }
          }
        case 'PREF':
          pref = int.tryParse(_paramValues(raw).first.trim()) ?? pref;
        case 'LABEL':
          label = _paramValues(raw).join(',');
        default:
          params[name] = params.containsKey(name)
              ? '${params[name]},$raw'
              : raw;
      }
    }
    return ContactEntry(
      value,
      type: type,
      pref: pref,
      label: label,
      params: params,
    );
  }

  static String? _param(_ContentLine l, String name) {
    for (final (n, raw) in l.params) {
      if (n == name) return _paramValues(raw).first;
    }
    return null;
  }
}
