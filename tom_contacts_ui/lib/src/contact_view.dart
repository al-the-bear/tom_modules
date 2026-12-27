/// A contact's view (webwork D41 §3.1, §7): every vCard property the record
/// holds, a repeated one with its types and its preference, the properties
/// the record does not name read-only as written; and the actions a host
/// offers on it — Edit, Export, Delete.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'contacts_scope.dart';

/// [address] as one line: street, locality, code, region, country.
String tomContactAddressLine(ContactAddress address) => [
  ...address.pobox,
  ...address.ext,
  ...address.street,
  ...address.locality,
  ...address.code,
  ...address.region,
  ...address.country,
].where((p) => p.trim().isNotEmpty).join(', ');

/// The words after an entry's value: its types and, when it is preferred,
/// the preference.
String tomContactEntryNote<T extends Object>(
  TomTexts texts,
  ContactEntry<T> entry,
) {
  final parts = [
    if (entry.type.isNotEmpty) entry.type.join(', '),
    if (entry.label case final label? when label.trim().isNotEmpty) label,
    if (entry.pref == 1) texts.text('contactCard.preferredText.label'),
  ];
  return parts.join(' · ');
}

/// A contact, read: its name, organisation and title, its phones, emails,
/// addresses and web addresses with their types, its birthday, groups and
/// note, and the properties the record does not name. [onEdit], [onExport]
/// and [onDelete] are the host's actions; null leaves one out.
class TomContactView extends TomStatelessWidget {
  TomContactView({
    super.key,
    required this.contact,
    this.onEdit,
    this.onExport,
    this.onDelete,
  });

  final Contact contact;
  final VoidCallback? onEdit;
  final VoidCallback? onExport;
  final VoidCallback? onDelete;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomTexts(tomContactsUiScopeFor(TomScope.current));
    final c = contact;
    Widget section(String title, List<Widget> rows) => rows.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 2),
                child: Text(title, style: theme.textTheme.titleSmall),
              ),
              ...rows,
            ],
          );
    Widget row(IconData icon, String value, String note, String key) =>
        ListTile(
          key: ValueKey('tom-contact-view-$key'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, size: 18),
          title: SelectableText(value),
          subtitle: note.isEmpty ? null : Text(note),
        );
    final subtitle = [
      ?c.title?.value,
      ?c.role?.value,
      if (c.org case final org?)
        [org.value.name, ...org.value.units].join(', '),
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    return ListView(
      key: const Key('tom-contact-view'),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            CircleAvatar(
              child: Icon(
                c.kindValue == ContactKind.org
                    ? Icons.business
                    : Icons.person_outline,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.displayName,
                    key: const Key('tom-contact-view-name'),
                    style: theme.textTheme.headlineSmall,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(subtitle, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            if (onEdit != null)
              TomIconButton(
                key: const Key('tom-contact-view-edit'),
                tomId: 'contactCard.editIconButton',
                icon: const Icon(Icons.edit_outlined),
                onPressed: onEdit,
              ),
            if (onExport != null)
              TomIconButton(
                key: const Key('tom-contact-view-export'),
                tomId: 'contactCard.exportIconButton',
                icon: const Icon(Icons.ios_share),
                onPressed: onExport,
              ),
            if (onDelete != null)
              TomIconButton(
                key: const Key('tom-contact-view-delete'),
                tomId: 'contactCard.deleteIconButton',
                icon: const Icon(Icons.delete_outline),
                onPressed: onDelete,
              ),
          ],
        ),
        section(texts.text('contactCard.phonesText.label'), [
          for (final (i, e) in c.tel.indexed)
            row(
              Icons.phone_outlined,
              e.value,
              tomContactEntryNote(texts, e),
              'tel-$i',
            ),
        ]),
        section(texts.text('contactCard.emailsText.label'), [
          for (final (i, e) in c.email.indexed)
            row(
              Icons.mail_outline,
              e.value,
              tomContactEntryNote(texts, e),
              'email-$i',
            ),
        ]),
        section(texts.text('contactCard.addressesText.label'), [
          for (final (i, e) in c.adr.indexed)
            row(
              Icons.place_outlined,
              tomContactAddressLine(e.value),
              tomContactEntryNote(texts, e),
              'adr-$i',
            ),
        ]),
        section(texts.text('contactCard.webText.label'), [
          for (final (i, e) in c.url.indexed)
            row(Icons.link, e.value, tomContactEntryNote(texts, e), 'url-$i'),
        ]),
        section(texts.text('contactCard.detailsText.label'), [
          if (c.nickname.isNotEmpty)
            row(
              Icons.badge_outlined,
              [for (final e in c.nickname) ...e.value].join(', '),
              texts.text('contactCard.nicknameText.label'),
              'nickname',
            ),
          if (c.bday case final bday?)
            row(
              Icons.cake_outlined,
              bday.value,
              texts.text('contactCard.birthdayText.label'),
              'bday',
            ),
          if (c.groups.isNotEmpty)
            row(
              Icons.folder_outlined,
              c.groups.join(', '),
              texts.text('contactCard.groupsText.label'),
              'groups',
            ),
          if (c.note case final note?)
            row(
              Icons.notes,
              note.value,
              texts.text('contactCard.noteText.label'),
              'note',
            ),
        ]),
        section(texts.text('contactCard.otherText.label'), [
          for (final (i, p) in c.extra.indexed)
            row(Icons.more_horiz, p.value, p.name, 'extra-$i'),
        ]),
      ],
    );
  }
}
