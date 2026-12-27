/// A contact's editor (webwork D41 §3.1, §7): the vCard properties with
/// their types and preferences — the formatted and structured name, the
/// organisation, title and role, the phones, emails, web addresses and
/// postal addresses, the birthday, the groups (`CATEGORIES`) and the note;
/// the properties the record does not name shown read-only and kept. It
/// edits a copy and answers it, `REV` set to the moment of the save; a
/// parameter or label it does not show is kept as it was.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:uuid/uuid.dart';

import 'contacts_scope.dart';

/// A new contact's `UID`: a `urn:uuid:` URI.
String tomNewContactUid() => 'urn:uuid:${const Uuid().v4()}';

List<String> _split(String text) => [
  for (final part in text.split(','))
    if (part.trim().isNotEmpty) part.trim(),
];

/// One repeated entry being edited: its value, its types, its preference;
/// what it does not show comes from [original].
class _EntryDraft {
  _EntryDraft({
    String value = '',
    List<String> type = const [],
    this.pref = false,
    this.original,
  }) : value = TextEditingController(text: value),
       type = TextEditingController(text: type.join(', '));

  factory _EntryDraft.of(ContactEntry<String> entry) => _EntryDraft(
    value: entry.value,
    type: entry.type,
    pref: entry.pref == 1,
    original: entry,
  );

  final TextEditingController value;
  final TextEditingController type;
  bool pref;
  final ContactEntry<Object>? original;

  ContactEntry<String>? build() {
    final text = value.text.trim();
    if (text.isEmpty) return null;
    return ContactEntry(
      text,
      type: _split(type.text),
      pref: pref ? 1 : _otherPref,
      label: original?.label,
      params: original?.params ?? const {},
    );
  }

  /// A preference other than 1 the entry had (the editor sets only 1).
  int? get _otherPref {
    final p = original?.pref;
    return p == null || p == 1 ? null : p;
  }

  void dispose() {
    value.dispose();
    type.dispose();
  }
}

class _AddressDraft {
  _AddressDraft([ContactEntry<ContactAddress>? entry])
    : original = entry,
      street = TextEditingController(
        text: (entry?.value.street ?? const []).join(', '),
      ),
      locality = TextEditingController(
        text: (entry?.value.locality ?? const []).join(', '),
      ),
      code = TextEditingController(
        text: (entry?.value.code ?? const []).join(', '),
      ),
      country = TextEditingController(
        text: (entry?.value.country ?? const []).join(', '),
      ),
      type = TextEditingController(text: (entry?.type ?? const []).join(', ')),
      pref = entry?.pref == 1;

  final ContactEntry<ContactAddress>? original;
  final TextEditingController street;
  final TextEditingController locality;
  final TextEditingController code;
  final TextEditingController country;
  final TextEditingController type;
  bool pref;

  ContactEntry<ContactAddress>? build() {
    final address = ContactAddress(
      pobox: original?.value.pobox ?? const [],
      ext: original?.value.ext ?? const [],
      street: _split(street.text),
      locality: _split(locality.text),
      region: original?.value.region ?? const [],
      code: _split(code.text),
      country: _split(country.text),
    );
    if ([
      address.street,
      address.locality,
      address.code,
      address.country,
    ].every((p) => p.isEmpty)) {
      return null;
    }
    final otherPref = original?.pref;
    return ContactEntry(
      address,
      type: _split(type.text),
      pref: pref ? 1 : (otherPref == 1 ? null : otherPref),
      label: original?.label,
      params: original?.params ?? const {},
    );
  }

  void dispose() {
    for (final c in [street, locality, code, country, type]) {
      c.dispose();
    }
  }
}

/// Opens the editor on [contact] (null: a new contact, its `UID` minted);
/// answers the edited contact on Save, null on Cancel. [now] is the `REV`
/// written. With [readOnly] (its section cannot be edited) every field is
/// shown and nothing can be changed.
Future<Contact?> showTomContactEditor(
  BuildContext context, {
  Contact? contact,
  required DateTime now,
  bool readOnly = false,
}) {
  final uiScope = tomContactsUiScopeFor(TomScope.current);
  return showDialog<Contact>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
          child: TomContactEditor(
            contact: contact,
            now: now,
            readOnly: readOnly,
            onDone: (edited) => Navigator.of(context).pop(edited),
          ),
        ),
      ),
    ),
  );
}

/// The editor's form; [onDone] gets the edited contact, or null on Cancel.
class TomContactEditor extends TomStatefulWidget {
  TomContactEditor({
    super.key,
    this.contact,
    required this.now,
    required this.onDone,
    this.readOnly = false,
  });

  final Contact? contact;
  final DateTime now;
  final ValueChanged<Contact?> onDone;
  final bool readOnly;

  @override
  TomScope get constructionScope =>
      tomContactsUiScopeFor(super.constructionScope);

  @override
  State<TomContactEditor> createState() => _TomContactEditorState();
}

class _TomContactEditorState extends TomState<TomContactEditor> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  late final Contact _original =
      widget.contact ?? Contact(uid: tomNewContactUid());

  late final TextEditingController _fn = TextEditingController(
    text: _original.fn?.value ?? '',
  );
  late final TextEditingController _given = TextEditingController(
    text: (_original.n?.value.given ?? const []).join(' '),
  );
  late final TextEditingController _family = TextEditingController(
    text: (_original.n?.value.family ?? const []).join(' '),
  );
  late final TextEditingController _org = TextEditingController(
    text: _original.org?.value.name ?? '',
  );
  late final TextEditingController _title = TextEditingController(
    text: _original.title?.value ?? '',
  );
  late final TextEditingController _role = TextEditingController(
    text: _original.role?.value ?? '',
  );
  late final TextEditingController _bday = TextEditingController(
    text: _original.bday?.value ?? '',
  );
  late final TextEditingController _groups = TextEditingController(
    text: _original.groups.join(', '),
  );
  late final TextEditingController _note = TextEditingController(
    text: _original.note?.value ?? '',
  );
  late final List<_EntryDraft> _tel = [
    for (final e in _original.tel) _EntryDraft.of(e),
  ];
  late final List<_EntryDraft> _email = [
    for (final e in _original.email) _EntryDraft.of(e),
  ];
  late final List<_EntryDraft> _url = [
    for (final e in _original.url) _EntryDraft.of(e),
  ];
  late final List<_AddressDraft> _adr = [
    for (final e in _original.adr) _AddressDraft(e),
  ];

  @override
  void dispose() {
    for (final c in [
      _fn,
      _given,
      _family,
      _org,
      _title,
      _role,
      _bday,
      _groups,
      _note,
    ]) {
      c.dispose();
    }
    for (final d in [..._tel, ..._email, ..._url]) {
      d.dispose();
    }
    for (final d in _adr) {
      d.dispose();
    }
    super.dispose();
  }

  ContactValue<String>? _value(
    TextEditingController controller,
    ContactValue<String>? before,
  ) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    if (before?.value == text) return before;
    return ContactValue(text, params: before?.params ?? const {});
  }

  /// The contact the fields say, `REV` set to now.
  Contact _build() {
    final o = _original;
    final given = _split(_given.text.replaceAll(' ', ','));
    final family = _split(_family.text.replaceAll(' ', ','));
    final n = given.isEmpty && family.isEmpty
        ? null
        : ContactValue(
            ContactName(
              family: family,
              given: given,
              additional: o.n?.value.additional ?? const [],
              prefixes: o.n?.value.prefixes ?? const [],
              suffixes: o.n?.value.suffixes ?? const [],
            ),
            params: o.n?.params ?? const {},
          );
    final orgName = _org.text.trim();
    final org = orgName.isEmpty
        ? null
        : ContactValue(
            ContactOrg(orgName, units: o.org?.value.units ?? const []),
            params: o.org?.params ?? const {},
          );
    final groups = _split(_groups.text);
    final categories = groups.isEmpty
        ? const <ContactEntry<List<String>>>[]
        : (_sameList(groups, o.groups) ? o.categories : [ContactEntry(groups)]);
    return Contact(
      uid: o.uid,
      uidParams: o.uidParams,
      kind: o.kind,
      fn: _value(_fn, o.fn),
      n: n,
      nickname: o.nickname,
      photo: o.photo,
      bday: _value(_bday, o.bday),
      adr: [for (final d in _adr) ?d.build()],
      tel: [for (final d in _tel) ?d.build()],
      email: [for (final d in _email) ?d.build()],
      org: org,
      title: _value(_title, o.title),
      role: _value(_role, o.role),
      url: [for (final d in _url) ?d.build()],
      note: _value(_note, o.note),
      categories: categories,
      extra: o.extra,
      other: o.other,
    ).touched(widget.now);
  }

  static bool _sameList(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  /// Answers the contact as the fields say it now (for a host or a test).
  Contact draft() => _build();

  Widget _field(
    TextEditingController controller,
    String key, {
    required String tomId,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TomTextField(
      key: Key('tom-contact-editor-$key'),
      tomId: tomId,
      controller: controller,
      readOnly: widget.readOnly,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 4,
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _entries(String heading, List<_EntryDraft> drafts, String kind) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(heading, style: theme.textTheme.titleSmall),
        for (final (i, d) in drafts.indexed)
          Row(
            key: ValueKey('tom-contact-editor-$kind-$i'),
            children: [
              Expanded(
                flex: 3,
                child: TomTextField(
                  key: ValueKey('tom-contact-editor-$kind-$i-value'),
                  tomId: 'contactForm.valueField',
                  controller: d.value,
                  readOnly: widget.readOnly,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TomTextField(
                  key: ValueKey('tom-contact-editor-$kind-$i-type'),
                  tomId: 'contactForm.typesField',
                  controller: d.type,
                  readOnly: widget.readOnly,
                ),
              ),
              TomIconButton(
                key: ValueKey('tom-contact-editor-$kind-$i-pref'),
                tomId: 'contactForm.preferredIconButton',
                icon: Icon(d.pref ? Icons.star : Icons.star_border),
                onPressed: widget.readOnly
                    ? null
                    : () => setState(() {
                        for (final other in drafts) {
                          other.pref = false;
                        }
                        d.pref = true;
                      }),
              ),
              if (!widget.readOnly)
                TomIconButton(
                  key: ValueKey('tom-contact-editor-$kind-$i-remove'),
                  tomId: 'contactForm.removeEntryIconButton',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => drafts.removeAt(i).dispose()),
                ),
            ],
          ),
        if (!widget.readOnly)
          Align(
            alignment: Alignment.centerLeft,
            child: TomTextButton(
              key: ValueKey('tom-contact-editor-add-$kind'),
              tomId: 'contactForm.addEntryButton',
              onPressed: () => setState(() => drafts.add(_EntryDraft())),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _addresses() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          texts.text('contactForm.addressesText.label'),
          style: theme.textTheme.titleSmall,
        ),
        for (final (i, d) in _adr.indexed)
          Card(
            key: ValueKey('tom-contact-editor-adr-$i'),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  TomTextField(
                    key: ValueKey('tom-contact-editor-adr-$i-street'),
                    tomId: 'contactForm.streetField',
                    controller: d.street,
                    readOnly: widget.readOnly,
                  ),
                  TomTextField(
                    key: ValueKey('tom-contact-editor-adr-$i-locality'),
                    tomId: 'contactForm.localityField',
                    controller: d.locality,
                    readOnly: widget.readOnly,
                  ),
                  TomTextField(
                    key: ValueKey('tom-contact-editor-adr-$i-code'),
                    tomId: 'contactForm.postalCodeField',
                    controller: d.code,
                    readOnly: widget.readOnly,
                  ),
                  TomTextField(
                    key: ValueKey('tom-contact-editor-adr-$i-country'),
                    tomId: 'contactForm.countryField',
                    controller: d.country,
                    readOnly: widget.readOnly,
                  ),
                  TomTextField(
                    key: ValueKey('tom-contact-editor-adr-$i-type'),
                    tomId: 'contactForm.typesField',
                    controller: d.type,
                    readOnly: widget.readOnly,
                  ),
                  if (!widget.readOnly)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TomIconButton(
                        key: ValueKey('tom-contact-editor-adr-$i-remove'),
                        tomId: 'contactForm.removeEntryIconButton',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () =>
                            setState(() => _adr.removeAt(i).dispose()),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (!widget.readOnly)
          Align(
            alignment: Alignment.centerLeft,
            child: TomTextButton(
              key: const Key('tom-contact-editor-add-adr'),
              tomId: 'contactForm.addAddressButton',
              onPressed: () => setState(() => _adr.add(_AddressDraft())),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  bool get _named =>
      [_fn, _given, _family, _org].any((c) => c.text.trim().isNotEmpty) ||
      _email.any((d) => d.value.text.trim().isNotEmpty);

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final readOnly = widget.readOnly;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: TomText(
            tomId: 'contactForm.headingText',
            style: theme.textTheme.titleLarge,
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(_fn, 'fn', tomId: 'contactForm.formattedNameField'),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        _given,
                        'given',
                        tomId: 'contactForm.givenNameField',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _field(
                        _family,
                        'family',
                        tomId: 'contactForm.familyNameField',
                      ),
                    ),
                  ],
                ),
                _field(_org, 'org', tomId: 'contactForm.organisationField'),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        _title,
                        'title',
                        tomId: 'contactForm.titleField',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _field(
                        _role,
                        'role',
                        tomId: 'contactForm.roleField',
                      ),
                    ),
                  ],
                ),
                _entries(
                  texts.text('contactForm.phonesText.label'),
                  _tel,
                  'tel',
                ),
                _entries(
                  texts.text('contactForm.emailsText.label'),
                  _email,
                  'email',
                ),
                _entries(
                  texts.text('contactForm.webText.label'),
                  _url,
                  'url',
                ),
                _addresses(),
                _field(_bday, 'bday', tomId: 'contactForm.birthdayField'),
                _field(_groups, 'groups', tomId: 'contactForm.groupsField'),
                _field(
                  _note,
                  'note',
                  tomId: 'contactForm.noteField',
                  lines: 3,
                ),
                if (_original.extra.isNotEmpty) ...[
                  TomText(
                    tomId: 'contactForm.otherText',
                    style: theme.textTheme.titleSmall,
                  ),
                  for (final (i, p) in _original.extra.indexed)
                    ListTile(
                      key: ValueKey('tom-contact-editor-extra-$i'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.value),
                      subtitle: Text(p.name),
                    ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (readOnly)
                TomTextButton(
                  key: const Key('tom-contact-editor-cancel'),
                  tomId: 'contactForm.closeButton',
                  onPressed: () => widget.onDone(null),
                )
              else ...[
                TomTextButton(
                  key: const Key('tom-contact-editor-cancel'),
                  tomId: 'contactForm.cancelButton',
                  onPressed: () => widget.onDone(null),
                ),
                const SizedBox(width: 8),
                TomFilledButton(
                  key: const Key('tom-contact-editor-save'),
                  tomId: 'contactForm.saveButton',
                  onPressed: _named ? () => widget.onDone(_build()) : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
