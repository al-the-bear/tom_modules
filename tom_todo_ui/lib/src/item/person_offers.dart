/// The people a host offers an item's people fields (webwork D41 §5): its
/// contacts, each with the address the item stores and the reference to the
/// contact (`[<contacts document>]#<UID>`), and the picker that chooses one
/// and, for the `people` extension, its role (`from`, `to`, `cc`, `bcc`).
///
/// This package knows no contacts store: the host builds the offers.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../todo/todo_agent.dart' show tomTodoUiScopeFor;

/// A person a people field may take.
class TomPersonOffer {
  const TomPersonOffer({
    required this.name,
    required this.address,
    this.contact,
    this.detail,
  });

  /// The name shown and stored.
  final String name;

  /// The address stored (an email address, a phone number or a handle).
  final String address;

  /// The contact reference stored, `[<contacts document>]#<UID>`.
  final String? contact;

  /// A second line in the picker (an organisation, a group).
  final String? detail;

  TomItemAddress get itemAddress =>
      TomItemAddress(address: address, name: name, contact: contact);
}

/// The roles of the `people` extension, in the order the picker offers them.
const List<String> tomPeopleRoles = ['to', 'cc', 'bcc', 'from'];

/// The value of the people field [key] (`assignees` or `people`) with
/// [offer] added in [role] (`people` only): an address already there (the
/// same contact, else the same address) is not added twice; `from` is
/// replaced.
Object tomAddPerson(
  String key,
  Object? current,
  TomPersonOffer offer, {
  String role = 'to',
}) {
  final entry = offer.itemAddress.toMap();
  bool same(Object? other) =>
      other is Map &&
      (offer.contact != null
          ? other['contact'] == offer.contact
          : other['address'] == offer.address);
  List<Object?> appended(Object? value) {
    final list = value is List ? value : const [];
    return [...list, if (!list.any(same)) entry];
  }

  if (key == 'assignees') return appended(current);
  final people = Map<String, Object?>.of(
    (current as Map?)?.cast<String, Object?>() ?? const {},
  );
  if (role == 'from') {
    people['from'] = entry;
  } else {
    people[role] = appended(people[role]);
  }
  return people;
}

/// Shows the person picker over [offers]; answers the chosen offer with its
/// role (always `to` when [withRole] is false), null when nothing is chosen.
Future<({TomPersonOffer offer, String role})?> showTomPersonPicker(
  BuildContext context, {
  required List<TomPersonOffer> offers,
  bool withRole = false,
}) {
  final uiScope = tomTodoUiScopeFor(TomScope.current);
  return showDialog<({TomPersonOffer offer, String role})>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => TomPersonPicker(
        offers: offers,
        withRole: withRole,
        onDone: (choice) => Navigator.of(context).pop(choice),
      ),
    ),
  );
}

/// The person picker: a search over the offers' names, addresses and
/// details, the role for the `people` extension, the offers.
class TomPersonPicker extends TomStatefulWidget {
  TomPersonPicker({
    super.key,
    required this.offers,
    required this.onDone,
    this.withRole = false,
  });

  final List<TomPersonOffer> offers;
  final bool withRole;
  final ValueChanged<({TomPersonOffer offer, String role})?> onDone;

  @override
  TomScope get constructionScope => tomTodoUiScopeFor(super.constructionScope);

  @override
  State<TomPersonPicker> createState() => _TomPersonPickerState();
}

class _TomPersonPickerState extends TomState<TomPersonPicker> {
  late final TomTexts texts = TomTexts(widget.constructionScope);
  final _search = TextEditingController();
  String _role = 'to';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<TomPersonOffer> get _shown {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final o in widget.offers)
        if (q.isEmpty ||
            [
              o.name,
              o.address,
              ?o.detail,
            ].any((s) => s.toLowerCase().contains(q)))
          o,
    ];
  }

  @override
  Widget buildContent(BuildContext context) {
    final shown = _shown;
    return TomAlertDialog(
      key: const Key('tom-person-picker'),
      tomId: 'personPicker.pickDialog',
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TomTextField(
              key: const Key('tom-person-picker-search'),
              tomId: 'personPicker.searchField',
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            if (widget.withRole)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  children: [
                    TomChoiceChip(
                      key: const Key('tom-person-picker-role-to'),
                      tomId: 'personPicker.toChip',
                      selected: _role == 'to',
                      onSelected: (_) => setState(() => _role = 'to'),
                    ),
                    TomChoiceChip(
                      key: const Key('tom-person-picker-role-cc'),
                      tomId: 'personPicker.ccChip',
                      selected: _role == 'cc',
                      onSelected: (_) => setState(() => _role = 'cc'),
                    ),
                    TomChoiceChip(
                      key: const Key('tom-person-picker-role-bcc'),
                      tomId: 'personPicker.bccChip',
                      selected: _role == 'bcc',
                      onSelected: (_) => setState(() => _role = 'bcc'),
                    ),
                    TomChoiceChip(
                      key: const Key('tom-person-picker-role-from'),
                      tomId: 'personPicker.fromChip',
                      selected: _role == 'from',
                      onSelected: (_) => setState(() => _role = 'from'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: TomText(
                        key: const Key('tom-person-picker-empty'),
                        tomId: 'personPicker.emptyText',
                      ),
                    )
                  : ListView(
                      children: [
                        for (final o in shown)
                          ListTile(
                            key: ValueKey(
                              'tom-person-picker-${o.contact ?? o.address}',
                            ),
                            dense: true,
                            leading: const Icon(Icons.person_outline),
                            title: Text(o.name),
                            subtitle: Text([o.address, ?o.detail].join(' · ')),
                            onTap: () => widget.onDone((offer: o, role: _role)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          key: const Key('tom-person-picker-cancel'),
          tomId: 'personPicker.cancelButton',
          onPressed: () => widget.onDone(null),
        ),
      ],
    );
  }
}
