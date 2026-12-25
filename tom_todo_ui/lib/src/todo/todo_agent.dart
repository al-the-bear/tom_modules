/// A todo's agent fields — the role it runs in and the guideline aspects it
/// chooses (webwork D1 §3.5.7) — in the details editor and as badges.
///
/// Shown and edited **as stored**: no level is resolved and no `when:` or
/// `remove_when:` is evaluated, since a todo editor runs no prompt. What the
/// roles and the aspects' choices are is the host's to say
/// ([TomTodoAgentOffers]); with no offers both are typed.
///
/// The section and the badges read their texts and grades under the scope
/// the details editor or the row was constructed in; a host that constructs
/// those outside any scope gets the package's own ([tomTodoUiScope]), where
/// every application mounts this package's texts.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthorization, TomScope, TomScopeBase, TomTexts;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:yaml/yaml.dart';

import 'todo_badges.dart';

/// The package's scope at the root: where an application mounts the texts and
/// declarations of `tom_todo_ui`, and the scope a part of it constructs
/// itself in when it cannot know the scope of whoever showed it.
final TomScope tomTodoUiScope = TomScopeBase(
  scopeId: 'tom_todo_ui',
  parentScope: TomScope.defaultScope,
);

/// The scope a part of the package reads its texts and grades under: [scope],
/// the one it was constructed in, when that is a scope the package is mounted
/// under (its id `tom_todo_ui`, at the root or below a host's scope), else
/// [tomTodoUiScope]. A host that constructs it outside any scope, and another
/// package's widget that embeds a part (the board's card showing the badges,
/// built in the board's scope), get the package's own at the root.
TomScope tomTodoUiScopeFor(TomScope scope) =>
    scope.id == 'tom_todo_ui' ? scope : tomTodoUiScope;

/// The roles and the guideline aspects a host can offer for a todo: the
/// folder names under `_ai/roles/`, and each aspect of `_ai/aspect_guidelines/`
/// with its choices. A convenience: a value that is not offered can still be
/// typed.
class TomTodoAgentOffers {
  const TomTodoAgentOffers({this.roles = const [], this.aspects = const {}});

  /// Nothing to offer.
  static const TomTodoAgentOffers none = TomTodoAgentOffers();

  /// The roles, sorted.
  final List<String> roles;

  /// Each aspect with its choices, both sorted.
  final Map<String, List<String>> aspects;
}

/// Reads the offers of a workspace: [ai] is its `_ai` folder, [guidelines]
/// (optional) the `_agent_guidelines` folder beside it, whose
/// `aspects/<aspect>/<choice>.md` files are choices too.
///
/// A role is a folder of `roles/` whose name does not start with `_` or `.`.
/// An aspect's choices are the `name`s of its `aspect.yaml` `choices`, its
/// `default`, and the stems of the Markdown files in its folder and in
/// [guidelines]' `aspects/<aspect>/`. A folder or file that cannot be read is
/// left out rather than failing the editor.
Future<TomTodoAgentOffers> tomReadTodoAgentOffers({
  required TomFileSystem ai,
  TomFileSystem? guidelines,
}) async {
  final roles = <String>{
    for (final e in await _listOrEmpty(ai, 'roles/'))
      if (e.isDirectory && _offered(e.name)) e.name,
  };
  final aspects = <String, Set<String>>{};
  for (final e in await _listOrEmpty(ai, 'aspect_guidelines/')) {
    if (!e.isDirectory || !_offered(e.name)) continue;
    final choices = aspects[e.name] = <String>{};
    for (final f in await _listOrEmpty(ai, 'aspect_guidelines/${e.name}/')) {
      if (f.isDirectory) continue;
      if (f.name == 'aspect.yaml') {
        choices.addAll(await _aspectYamlChoices(ai, e.name));
      } else if (f.name.endsWith('.md')) {
        choices.add(f.name.substring(0, f.name.length - 3));
      }
    }
    if (guidelines != null) {
      for (final f in await _listOrEmpty(guidelines, 'aspects/${e.name}/')) {
        if (!f.isDirectory && f.name.endsWith('.md')) {
          choices.add(f.name.substring(0, f.name.length - 3));
        }
      }
    }
  }
  return TomTodoAgentOffers(
    roles: roles.toList()..sort(),
    aspects: {
      for (final name in aspects.keys.toList()..sort())
        name: (aspects[name]!.where(TomTodoAgentDraft.isChoiceName).toList()
          ..sort()),
    },
  );
}

bool _offered(String name) => !name.startsWith('_') && !name.startsWith('.');

Future<List<TomFileEntry>> _listOrEmpty(TomFileSystem fs, String dir) async {
  try {
    return await fs.list(fs.uriOf(dir));
  } on Object {
    return const [];
  }
}

Future<Iterable<String>> _aspectYamlChoices(
  TomFileSystem fs,
  String aspect,
) async {
  try {
    final doc = loadYaml(
      await fs.readText(fs.uriOf('aspect_guidelines/$aspect/aspect.yaml')),
    );
    if (doc is! YamlMap) return const [];
    return [
      if (doc['default'] case final String d) d,
      if (doc['choices'] case final YamlList list)
        for (final c in list)
          if (c is YamlMap && c['name'] is String) c['name'] as String,
    ];
  } on Object {
    return const [];
  }
}

/// How an aspect's choices combine with the levels below (D1 §3.5.7).
enum TomGuidelineMode {
  /// The choices replace those of the levels below.
  replace,

  /// The choices are added to those of the levels below (`+` on each).
  add,

  /// Nothing is sent for the aspect (`remove`).
  remove,
}

/// One aspect of the guidelines being edited: its mode and its choices,
/// without the `+` an added choice is written with. One mode per row, so a
/// row cannot mix them.
class TomGuidelineRow {
  TomGuidelineRow(this.aspect, this.mode, [List<String>? choices])
    : choices = choices ?? [];

  final String aspect;
  TomGuidelineMode mode;
  final List<String> choices;

  /// The stored value, or null when the row would store nothing (no choice
  /// in replace or add mode: the aspect then inherits).
  List<String>? get stored => switch (mode) {
    TomGuidelineMode.remove => [TomItemWorkflow.removeGuideline],
    TomGuidelineMode.add when choices.isNotEmpty => [
      for (final c in choices) '${TomItemWorkflow.addGuidelinePrefix}$c',
    ],
    TomGuidelineMode.replace when choices.isNotEmpty => List.of(choices),
    _ => null,
  };
}

/// The agent fields being edited: the role's text and the guideline rows.
class TomTodoAgentDraft extends ChangeNotifier {
  /// The draft of [item]'s stored role and guidelines.
  TomTodoAgentDraft.of(TomItem item)
    : role = item.workflow?.role ?? '',
      rows = [
        for (final MapEntry(:key, :value)
            in (item.workflow?.guidelines ?? const {}).entries)
          _rowOf(key, value),
      ];

  static TomGuidelineRow _rowOf(String aspect, List<String> stored) {
    if (stored.length == 1 &&
        stored.single == TomItemWorkflow.removeGuideline) {
      return TomGuidelineRow(aspect, TomGuidelineMode.remove);
    }
    const plus = TomItemWorkflow.addGuidelinePrefix;
    if (stored.isNotEmpty && stored.every((c) => c.startsWith(plus))) {
      return TomGuidelineRow(aspect, TomGuidelineMode.add, [
        for (final c in stored) c.substring(plus.length),
      ]);
    }
    return TomGuidelineRow(aspect, TomGuidelineMode.replace, List.of(stored));
  }

  /// The role as typed; empty means none.
  String role;

  /// One row per aspect, in the stored order and then the order added.
  final List<TomGuidelineRow> rows;

  static final RegExp _rolePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$');

  /// Whether [name] may be an aspect or a choice: not empty, no surrounding
  /// space, no `/` or line break, not `remove` and not starting with `+`.
  static bool isChoiceName(String name) =>
      name.isNotEmpty &&
      name.trim() == name &&
      !name.contains('/') &&
      !name.contains('\n') &&
      !name.contains('\r') &&
      name != TomItemWorkflow.removeGuideline &&
      !name.startsWith(TomItemWorkflow.addGuidelinePrefix);

  /// Whether the role is empty or a valid role name.
  bool get roleIsValid =>
      role.trim().isEmpty || _rolePattern.hasMatch(role.trim());

  /// Whether nothing is set: the section then starts collapsed.
  bool get isEmpty =>
      role.trim().isEmpty && rows.every((r) => r.stored == null);

  void setRole(String value) {
    role = value;
    notifyListeners();
  }

  /// Adds a row for [aspect] in replace mode, or answers false when the name
  /// is not one or the aspect has a row already.
  bool addAspect(String aspect) {
    final name = aspect.trim();
    if (!isChoiceName(name) || rows.any((r) => r.aspect == name)) return false;
    rows.add(TomGuidelineRow(name, TomGuidelineMode.replace));
    notifyListeners();
    return true;
  }

  void removeAspect(TomGuidelineRow row) {
    rows.remove(row);
    notifyListeners();
  }

  void setMode(TomGuidelineRow row, TomGuidelineMode mode) {
    row.mode = mode;
    notifyListeners();
  }

  /// Adds [choice] to [row], a leading `+` dropped (the mode says whether it
  /// is added); answers false when it is no choice name or already there.
  bool addChoice(TomGuidelineRow row, String choice) {
    var name = choice.trim();
    if (name.startsWith(TomItemWorkflow.addGuidelinePrefix)) {
      name = name.substring(TomItemWorkflow.addGuidelinePrefix.length);
    }
    if (!isChoiceName(name) || row.choices.contains(name)) return false;
    row.choices.add(name);
    notifyListeners();
    return true;
  }

  void removeChoice(TomGuidelineRow row, String choice) {
    row.choices.remove(choice);
    notifyListeners();
  }

  /// Writes the role and the guidelines onto [item]: an empty role is none,
  /// a row that stores nothing is left out, so its aspect inherits.
  void applyTo(TomItem item) {
    final workflow = item.workflow ??= TomItemWorkflow();
    workflow
      ..role = role.trim().isEmpty ? null : role.trim()
      ..guidelines = {for (final row in rows) row.aspect: ?row.stored};
  }
}

/// The details editor's *Agent* section: the role and the guideline rows.
///
/// [offers] fill in the lists when they arrive; until then, and without
/// them, roles, aspects and choices are typed.
///
/// Its grade comes from `agent.agentSection`: `none` leaves it out, `read`
/// shows it without input, as [readOnly] does.
class TomTodoAgentSection extends TomStatefulWidget {
  TomTodoAgentSection({
    super.key,
    required this.draft,
    this.offers,
    this.readOnly = false,
  });

  final TomTodoAgentDraft draft;
  final Future<TomTodoAgentOffers?>? offers;
  final bool readOnly;

  @override
  State<TomTodoAgentSection> createState() => _TomTodoAgentSectionState();
}

class _TomTodoAgentSectionState extends TomState<TomTodoAgentSection> {
  late final String _sectionPath = TomCtr.resolvePath(
    'agent.agentSection',
    widget.constructionScope,
  )!;
  late final String _rolePath = TomCtr.resolvePath(
    'agent.roleField',
    widget.constructionScope,
  )!;
  late final TextEditingController _role = TextEditingController(
    text: widget.draft.role,
  );
  final TextEditingController _aspect = TextEditingController();
  final Map<TomGuidelineRow, TextEditingController> _choiceFields = {};
  TomTodoAgentOffers _offers = TomTodoAgentOffers.none;

  bool get _readOnly =>
      widget.readOnly ||
      !TomAuthorization.resolveAuth(_sectionPath).isInteractive;

  @override
  void initState() {
    super.initState();
    widget.draft.addListener(_changed);
    final offers = widget.offers;
    if (offers != null) {
      unawaited(
        offers.then((offers) {
          if (mounted && offers != null) setState(() => _offers = offers);
          // The offers are a convenience over typing: a lookup that fails
          // leaves the fields typed, as a host without offers does.
        }, onError: (Object _) {}),
      );
    }
  }

  @override
  void dispose() {
    widget.draft.removeListener(_changed);
    _role.dispose();
    _aspect.dispose();
    for (final c in _choiceFields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  TextEditingController _choiceField(TomGuidelineRow row) =>
      _choiceFields.putIfAbsent(row, TextEditingController.new);

  void _submitChoice(TomGuidelineRow row) {
    final field = _choiceField(row);
    if (widget.draft.addChoice(row, field.text)) field.clear();
  }

  void _submitAspect() {
    if (widget.draft.addAspect(_aspect.text)) _aspect.clear();
  }

  @override
  Widget buildContent(BuildContext context) {
    if (!TomAuthorization.resolveAuth(_sectionPath).isVisible) {
      return const SizedBox.shrink();
    }
    final draft = widget.draft;
    final readOnly = _readOnly;
    final theme = Theme.of(context);
    final offeredRoles = [
      for (final r in _offers.roles)
        if (r != draft.role.trim()) r,
    ];
    final offeredAspects = [
      for (final a in _offers.aspects.keys)
        if (!draft.rows.any((r) => r.aspect == a)) a,
    ];
    return ExpansionTile(
      key: const Key('tom-todo-details-agent'),
      title: Text(TomCtr.text(_sectionPath, 'title')),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: !draft.isEmpty,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TomTextField(
                key: const Key('tom-todo-details-role'),
                tomId: 'agent.roleField',
                controller: _role,
                readOnly: readOnly,
                decoration: InputDecoration(
                  errorText: draft.roleIsValid
                      ? null
                      : TomCtr.text(_rolePath, 'error.pattern'),
                  errorMaxLines: 2,
                ),
                onChanged: draft.setRole,
              ),
            ),
            if (!readOnly && offeredRoles.isNotEmpty)
              TomPopupMenuButton<String>(
                key: const Key('tom-todo-details-role-offers'),
                tomId: 'agent.offeredRoleSelect',
                icon: const Icon(Icons.arrow_drop_down),
                onSelected: (role) {
                  _role.text = role;
                  draft.setRole(role);
                },
                itemBuilder: (context) => [
                  for (final r in offeredRoles)
                    PopupMenuItem(value: r, child: Text(r)),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        TomText(
          tomId: 'agent.guidelinesText',
          style: theme.textTheme.labelLarge,
        ),
        for (final row in draft.rows) _row(context, row, readOnly),
        if (!readOnly)
          Row(
            children: [
              Expanded(
                child: TomTextField(
                  key: const Key('tom-todo-details-add-aspect'),
                  tomId: 'agent.aspectField',
                  controller: _aspect,
                  onSubmitted: (_) => _submitAspect(),
                ),
              ),
              if (offeredAspects.isNotEmpty)
                TomPopupMenuButton<String>(
                  key: const Key('tom-todo-details-aspect-offers'),
                  tomId: 'agent.offeredAspectSelect',
                  icon: const Icon(Icons.arrow_drop_down),
                  onSelected: draft.addAspect,
                  itemBuilder: (context) => [
                    for (final a in offeredAspects)
                      PopupMenuItem(value: a, child: Text(a)),
                  ],
                ),
            ],
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _row(BuildContext context, TomGuidelineRow row, bool readOnly) {
    final draft = widget.draft;
    final removeChoicePath = TomCtr.resolvePath(
      'agent.removeChoiceMessage',
      widget.constructionScope,
    )!;
    final offered = [
      for (final c in _offers.aspects[row.aspect] ?? const <String>[])
        if (!row.choices.contains(c)) c,
    ];
    final prefix = row.mode == TomGuidelineMode.add
        ? TomItemWorkflow.addGuidelinePrefix
        : '';
    return Card(
      key: Key('tom-todo-details-aspect-${row.aspect}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  // The aspect's name is data, not a text of this package.
                  child: Text(
                    row.aspect,
                    style: Theme.of(context).textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!readOnly)
                  TomIconButton(
                    key: Key('tom-todo-details-remove-aspect-${row.aspect}'),
                    tomId: 'agent.removeAspectIconButton',
                    icon: const Icon(Icons.close),
                    onPressed: () => draft.removeAspect(row),
                  ),
              ],
            ),
            TomSegmentedButton<TomGuidelineMode>(
              key: Key('tom-todo-details-mode-${row.aspect}'),
              tomId: 'agent.modeSelect',
              selected: {row.mode},
              onSelectionChanged: readOnly
                  ? null
                  : (modes) => draft.setMode(row, modes.single),
              segments: [
                ButtonSegment(
                  value: TomGuidelineMode.replace,
                  label: TomText(tomId: 'agent.replaceOption'),
                ),
                ButtonSegment(
                  value: TomGuidelineMode.add,
                  label: TomText(tomId: 'agent.addOption'),
                ),
                ButtonSegment(
                  value: TomGuidelineMode.remove,
                  label: TomText(tomId: 'agent.removeOption'),
                ),
              ],
            ),
            if (row.mode != TomGuidelineMode.remove) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final choice in row.choices)
                    // A choice's name is data; only the delete tooltip is a
                    // text of this package.
                    InputChip(
                      key: Key('tom-todo-details-choice-${row.aspect}-$choice'),
                      label: Text('$prefix$choice'),
                      onDeleted: readOnly
                          ? null
                          : () => draft.removeChoice(row, choice),
                      deleteButtonTooltipMessage: TomCtr.text(
                        removeChoicePath,
                        'text',
                      ),
                    ),
                  if (!readOnly)
                    SizedBox(
                      width: 160,
                      child: TomTextField(
                        key: Key('tom-todo-details-add-choice-${row.aspect}'),
                        tomId: 'agent.choiceField',
                        controller: _choiceField(row),
                        decoration: const InputDecoration(isDense: true),
                        onSubmitted: (_) => _submitChoice(row),
                      ),
                    ),
                  if (!readOnly && offered.isNotEmpty)
                    TomPopupMenuButton<String>(
                      key: Key('tom-todo-details-choice-offers-${row.aspect}'),
                      tomId: 'agent.offeredChoiceSelect',
                      icon: const Icon(Icons.arrow_drop_down),
                      onSelected: (c) => draft.addChoice(row, c),
                      itemBuilder: (context) => [
                        for (final c in offered)
                          PopupMenuItem(value: c, child: Text(c)),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The badges of a todo's agent fields on a row or a card: the role's name,
/// and the number of aspects with their stored values as the tooltip.
class TomTodoAgentBadges extends TomStatelessWidget {
  TomTodoAgentBadges({super.key, required this.item});

  final TomItem item;

  /// Whether [item] carries a role or guidelines.
  static bool hasAny(TomItem item) =>
      (item.workflow?.role ?? '').isNotEmpty ||
      (item.workflow?.guidelines ?? const {}).isNotEmpty;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts();
    final role = item.workflow?.role ?? '';
    final guidelines = item.workflow?.guidelines ?? const {};
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        if (role.isNotEmpty)
          Tooltip(
            key: Key('tom-todo-role-${item.id}'),
            message: texts.text(
              'agent.roleBadgeMessage.text',
              params: {'role': role},
            ),
            child: TomTodoBadgeChip(
              text: role,
              color: Colors.teal,
              icon: Icons.badge_outlined,
            ),
          ),
        if (guidelines.isNotEmpty)
          Tooltip(
            key: Key('tom-todo-guidelines-${item.id}'),
            message: [
              texts.count('agent.guidelinesBadgeMessage', guidelines.length),
              for (final MapEntry(:key, :value) in guidelines.entries)
                '$key: ${value.join(', ')}',
            ].join('\n'),
            child: TomTodoBadgeChip(
              text: '${guidelines.length}',
              color: Colors.blueGrey,
              icon: Icons.rule,
            ),
          ),
      ],
    );
  }
}
