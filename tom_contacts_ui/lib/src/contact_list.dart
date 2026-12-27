/// The contact list (webwork D41 §7): contacts by name, narrowed by a group
/// (a `CATEGORIES` value, with its count) and by a search over names,
/// organisation, email, phone and notes; New, Import and Export (the shown
/// contacts or a group) as the host's actions.
///
/// Controlled: the host passes the contacts, the group and the search words
/// and stores what each act asks for.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'contacts_scope.dart';

/// The groups of [contacts] with how many contacts each holds, by name.
Map<String, int> tomContactGroups(Iterable<Contact> contacts) {
  final counts = <String, int>{};
  for (final contact in contacts) {
    for (final group in contact.groups.toSet()) {
      counts[group] = (counts[group] ?? 0) + 1;
    }
  }
  return Map.fromEntries(
    counts.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase())),
  );
}

/// Whether [contact] holds [query] in its name, organisation, email, phone
/// or note (any case); an empty query matches every contact.
bool tomContactMatches(Contact contact, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final haystack = [
    contact.displayName,
    ?contact.fn?.value,
    if (contact.n case final n?) n.value.display,
    ?contact.org?.value.name,
    for (final e in contact.email) e.value,
    for (final e in contact.tel) e.value,
    ?contact.note?.value,
    for (final e in contact.nickname) ...e.value,
  ];
  return haystack.any((s) => s.toLowerCase().contains(q));
}

/// [contacts] in [group] (null: all) matching [query], by name.
List<Contact> tomFilterContacts(
  Iterable<Contact> contacts, {
  String? group,
  String query = '',
}) =>
    [
      for (final c in contacts)
        if ((group == null || c.groups.contains(group)) &&
            tomContactMatches(c, query))
          c,
    ]..sort(
      (a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );

/// A contact list.
class TomContactList extends TomStatelessWidget {
  TomContactList({
    super.key,
    required this.contacts,
    this.selectedUid,
    this.group,
    this.query = '',
    this.onSelect,
    this.onGroup,
    this.onNew,
    this.onImport,
    this.onExport,
  });

  /// Every contact the list may show; it shows those [group] and [query]
  /// let through.
  final List<Contact> contacts;
  final String? selectedUid;

  /// The group shown; null: every contact.
  final String? group;
  final String query;
  final ValueChanged<Contact>? onSelect;

  /// Chooses a group (null: all); null leaves the group chips out.
  final ValueChanged<String?>? onGroup;
  final VoidCallback? onNew;
  final VoidCallback? onImport;

  /// Exports the contacts shown.
  final ValueChanged<List<Contact>>? onExport;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomTexts(tomContactsUiScopeFor(TomScope.current));
    final shown = tomFilterContacts(contacts, group: group, query: query);
    final groups = tomContactGroups(contacts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  texts.count('contactList.countMessage', shown.length),
                  key: const Key('tom-contact-list-count'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (onNew != null)
                TomIconButton(
                  key: const Key('tom-contact-list-new'),
                  tomId: 'contactList.newIconButton',
                  icon: const Icon(Icons.person_add_alt),
                  onPressed: onNew,
                ),
              if (onImport != null)
                TomIconButton(
                  key: const Key('tom-contact-list-import'),
                  tomId: 'contactList.importIconButton',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: onImport,
                ),
              if (onExport != null)
                TomIconButton(
                  key: const Key('tom-contact-list-export'),
                  tomId: 'contactList.exportIconButton',
                  icon: const Icon(Icons.ios_share),
                  onPressed: shown.isEmpty ? null : () => onExport!(shown),
                ),
            ],
          ),
        ),
        if (onGroup != null && groups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                TomChoiceChip(
                  key: const Key('tom-contact-list-group-all'),
                  tomId: 'contactList.allGroupsChip',
                  selected: group == null,
                  onSelected: (_) => onGroup!(null),
                ),
                for (final MapEntry(key: name, value: count) in groups.entries)
                  TomChoiceChip(
                    key: ValueKey('tom-contact-list-group-$name'),
                    tomId: 'contactList.groupChip',
                    params: {'group': name, 'count': count},
                    selected: group == name,
                    onSelected: (_) => onGroup!(name),
                  ),
              ],
            ),
          ),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: TomText(
                    key: const Key('tom-contact-list-empty'),
                    tomId: 'contactList.emptyText',
                  ),
                )
              : ListView(
                  key: const Key('tom-contact-list-rows'),
                  children: [
                    for (final c in shown)
                      ListTile(
                        key: ValueKey('tom-contact-list-row-${c.uid}'),
                        dense: true,
                        selected: c.uid == selectedUid,
                        leading: Icon(
                          c.kindValue == ContactKind.org
                              ? Icons.business
                              : Icons.person_outline,
                          size: 18,
                        ),
                        title: Text(c.displayName),
                        subtitle: c.email.isEmpty && c.org == null
                            ? null
                            : Text(
                                [
                                  ?c.org?.value.name,
                                  if (c.email.isNotEmpty) c.email.first.value,
                                ].join(' · '),
                              ),
                        onTap: onSelect == null ? null : () => onSelect!(c),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
