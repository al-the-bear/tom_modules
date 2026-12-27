# tom_contacts_ui

Contact widgets over `tom_contacts_model`: a contact's view and editor of the
vCard 4.0 properties with their types and preferences, the contact list with
its groups (`CATEGORIES`) and search, and the `.vcf` import review and export
over the model's codec. No application is named: a host supplies the contacts
and stores what each act answers.

License: BSD-3-Clause (see [LICENSE](LICENSE)).

## Components

| Component | File | What it does |
| --- | --- | --- |
| Contact view | `lib/src/contact_view.dart` | `TomContactView`: the name, organisation, title and role; the phones, emails, addresses and web addresses, each with its types, label and preference (`tomContactEntryNote`); the nickname, birthday, groups and note; the properties the record does not name, read-only as written. Edit, Export and Delete are the host's callbacks; one left null is not shown. |
| Contact editor | `lib/src/contact_editor.dart` | `TomContactEditor` and `showTomContactEditor`: the formatted name, given and family name, organisation, title, role, birthday, groups and note; phones, emails and web addresses with their types and a preferred star; addresses. A new contact gets a `urn:uuid:` UID (`tomNewContactUid`); saving writes `REV`. What the editor does not show is kept: parameters, labels, the structured name's other parts, organisation units, unknown properties (shown read-only). `readOnly` shows the fields without Save. |
| Contact list | `lib/src/contact_list.dart` | `TomContactList`: the contacts by name with a count, group chips with their counts (`tomContactGroups`), a search over names, organisation, email, phone and note (`tomContactMatches`, `tomFilterContacts`), and New, Import and Export (the contacts shown) as the host's callbacks. |
| `.vcf` transfer | `lib/src/vcf_transfer.dart` | `tomContactsVcf` (vCard 4.0 text of contacts), `tomContactsVcfFileName`, `tomPlanVcfImport` (an import plan matched by `UID`), and the review an import shows before it applies — new, updated, unchanged, not readable (`TomVcfImportReview`, `showTomVcfImportReview`). |

## Texts and authorization

The widgets take their texts from `lib/resources/tom_contacts_ui_en.json` and declare their elements in `lib/resources/tom_contacts_ui_auth.json` (workspace guidelines `i18n.md` and `ui_authorization.md`). An application mounts the package (scope `tom_contacts_ui`) and constructs the widgets in that scope (`tomContactsUiScopeFor`). The editing elements carry the tag `edit`, the exports `export`, Delete `destructive`.

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_contacts_ui/tom_contacts_ui.dart` | the view, editor, list and `.vcf` transfer | all |

## Dependencies

Flutter, `material_ui`, `tom_contacts_model`, `tom_flutter_ui` and `tom_core_kernel_base` (texts and grades), `uuid`.

## Tests

`flutter test` from this folder.
