// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../controller.dart';
import '../office_editor_texts.dart';
import '../office_editor_trail.dart';
import 'ribbon_model.dart';

/// The tabbed ribbon (`part-office-editor`, *The ribbon*): the tabs of the
/// document type, each control a UNO command whose state follows
/// `STATE_CHANGED`, the dropdowns filled from `getCommandValues`, the colour
/// split buttons with the colour picker. Tab and the arrow keys move between
/// its controls.
///
/// Its words are `tom_office_editor`'s texts under the scope it is
/// constructed in; every tab button and control is graded by its own element
/// (`ribbon.tabs.homeButton`, `ribbon.controls.boldIconButton`): `none`
/// leaves it out, below `full` it is inactive and its tooltip says the user
/// may not use it. While the editor's grade holds the document read-only,
/// the controls that change it say so too.
class TomOfficeRibbon extends TomStatefulWidget {
  /// The ribbon of [controller]'s document. [onLocal] runs the controls the
  /// editor handles itself (clipboard, zoom).
  TomOfficeRibbon({super.key, required this.controller, required this.onLocal});

  /// The document.
  final TomOfficeEditorController controller;

  /// A local control was used.
  final ValueChanged<RibbonLocalAction> onLocal;

  @override
  TomScope get constructionScope =>
      tomOfficeEditorScopeFor(super.constructionScope);

  @override
  State<TomOfficeRibbon> createState() => _TomOfficeRibbonState();
}

class _TomOfficeRibbonState extends TomState<TomOfficeRibbon> {
  int _tab = 0;
  late final TomTexts texts = TomTexts(widget.constructionScope);

  TomOfficeEditorController get _c => widget.controller;

  @override
  Widget buildContent(BuildContext context) {
    final all = officeRibbonTabs(_c.docType);
    // A tab graded `none` is left out with its controls.
    final tabs = [
      for (final tab in all)
        if (_grade(tab.tomId).isVisible) tab,
    ];
    if (tabs.isEmpty) return const SizedBox.shrink();
    if (_tab >= tabs.length) _tab = 0;
    final theme = Theme.of(context);
    final notPermitted = texts.text('common.notPermittedText.label');
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(
            TraversalDirection.left,
          ),
          SingleActivator(LogicalKeyboardKey.arrowRight):
              DirectionalFocusIntent(TraversalDirection.right),
          SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
            TraversalDirection.up,
          ),
          SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
            TraversalDirection.down,
          ),
        },
        child: FocusTraversalGroup(
          policy: ReadingOrderTraversalPolicy(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final (i, tab) in tabs.indexed)
                      tomOfficeLockedTip(
                        _grade(tab.tomId).isInteractive ? null : notPermitted,
                        TomTextButton(
                          key: ValueKey('ribbon-tab-${tab.id}'),
                          tomId: tab.tomId,
                          style: TextButton.styleFrom(
                            foregroundColor: i == _tab
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            textStyle: TextStyle(
                              fontWeight: i == _tab
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          onPressed: _grade(tab.tomId).isInteractive
                              ? () => setState(() => _tab = i)
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 64,
                // Every control is built (not a lazy list), so focus can
                // move to one scrolled out of view.
                child: SingleChildScrollView(
                  key: const ValueKey('ribbon-groups'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      for (final group in tabs[_tab].groups)
                        _Group(
                          group: group,
                          controller: _c,
                          onLocal: widget.onLocal,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TomAuthState _grade(String tomId) =>
      TomAuthorization.resolveAuth(TomCtr.resolvePath(tomId)!);
}

/// The grade of the element [tomId] under the scope current now (a ribbon
/// part builds in the ribbon's scope).
TomAuthState _gradeOf(String tomId) =>
    TomAuthorization.resolveAuth(TomCtr.resolvePath(tomId)!);

/// How a control presents itself: hidden, or its tooltip and whether it
/// acts. [usable] is whether the document lets it act now; [edits] whether
/// it changes the document.
({bool visible, bool enabled, String? tooltip}) _presentation(
  TomOfficeEditorController c,
  String tomId, {
  required bool usable,
  required bool edits,
}) {
  final grade = _gradeOf(tomId);
  if (!grade.isVisible) return (visible: false, enabled: false, tooltip: null);
  final texts = TomTexts(TomScope.current);
  final notPermitted = texts.text('common.notPermittedText.label');
  if (!grade.isInteractive) {
    return (visible: true, enabled: false, tooltip: notPermitted);
  }
  if (edits && c.readOnlyReason == TomOfficeReadOnlyReason.notPermitted) {
    return (visible: true, enabled: false, tooltip: notPermitted);
  }
  return (visible: true, enabled: usable, tooltip: null);
}

class _Group extends TomStatelessWidget {
  _Group({
    required this.group,
    required this.controller,
    required this.onLocal,
  });

  final RibbonGroup group;
  final TomOfficeEditorController controller;
  final ValueChanged<RibbonLocalAction> onLocal;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final control in group.controls) _control(control)],
          ),
          TomText(tomId: group.tomId, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }

  Widget _control(RibbonControl control) => switch (control) {
    RibbonCommand() => _CommandButton(control: control, controller: controller),
    RibbonChoice() => _ChoiceButton(control: control, controller: controller),
    RibbonColour() => _ColourButton(control: control, controller: controller),
    RibbonLocal() => _LocalButton(
      control: control,
      controller: controller,
      onLocal: onLocal,
    ),
  };
}

bool _usable(TomOfficeEditorController c, {required bool edits}) =>
    c.state == TomOfficeEditorState.open && (!edits || c.acceptsEdits);

class _CommandButton extends TomStatelessWidget {
  _CommandButton({required this.control, required this.controller});

  final RibbonCommand control;
  final TomOfficeEditorController controller;

  @override
  Widget buildContent(BuildContext context) {
    final c = controller;
    final p = _presentation(
      c,
      control.tomId,
      edits: control.edits,
      usable:
          _usable(c, edits: control.edits) &&
          c.allowsCommand(control.command) &&
          c.isEnabled(control.command),
    );
    if (!p.visible) return const SizedBox.shrink();
    final enabled = p.enabled;
    return TomIconButton(
      key: ValueKey('ribbon-${control.id}'),
      tomId: control.tomId,
      tooltip: p.tooltip,
      visualDensity: VisualDensity.compact,
      isSelected: control.toggle ? c.isChecked(control.command) : null,
      style: control.toggle
          ? IconButton.styleFrom(
              backgroundColor: c.isChecked(control.command)
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
            )
          : null,
      onPressed: enabled
          ? () {
              officeTrail('ribbon ${control.id}');
              c.uno(control.command, control.args);
            }
          : null,
      icon: Icon(control.icon, size: 20),
    );
  }
}

class _LocalButton extends TomStatelessWidget {
  _LocalButton({
    required this.control,
    required this.controller,
    required this.onLocal,
  });

  final RibbonLocal control;
  final TomOfficeEditorController controller;
  final ValueChanged<RibbonLocalAction> onLocal;

  @override
  Widget buildContent(BuildContext context) {
    final c = controller;
    final edits = switch (control.action) {
      RibbonLocalAction.cut ||
      RibbonLocalAction.paste ||
      RibbonLocalAction.insertImage => true,
      _ => false,
    };
    final p = _presentation(
      c,
      control.tomId,
      edits: edits,
      usable: _usable(c, edits: edits),
    );
    if (!p.visible) return const SizedBox.shrink();
    return TomIconButton(
      key: ValueKey('ribbon-${control.id}'),
      tomId: control.tomId,
      tooltip: p.tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: p.enabled
          ? () {
              officeTrail('ribbon ${control.id}');
              if (control.action == RibbonLocalAction.insertImage) {
                unawaited(c.insertImage());
              } else {
                onLocal(control.action);
              }
            }
          : null,
      icon: Icon(control.icon, size: 20),
    );
  }
}

class _ChoiceButton extends TomStatefulWidget {
  _ChoiceButton({required this.control, required this.controller});

  final RibbonChoice control;
  final TomOfficeEditorController controller;

  @override
  State<_ChoiceButton> createState() => _ChoiceButtonState();
}

class _ChoiceButtonState extends TomState<_ChoiceButton> {
  RibbonChoice get control => widget.control;
  TomOfficeEditorController get controller => widget.controller;

  /// The choice's element path, under the ribbon's scope.
  String get _path =>
      TomCtr.resolvePath(control.tomId, widget.constructionScope)!;

  /// What [entry] says: its element's label, or its own.
  String _labelOf(RibbonEntry entry) {
    final tomId = entry.tomId;
    if (tomId == null) return entry.label!;
    return TomCtr.text(
      TomCtr.resolvePath(tomId, widget.constructionScope),
      'label',
    );
  }

  /// The entries, as (value, label): fonts, sizes and styles are
  /// LibreOffice's names.
  Future<List<(String, String)>> _entries() async {
    final c = controller;
    switch (control.source) {
      case RibbonChoiceSource.fixed:
        return [for (final e in control.entries) (e.value, _labelOf(e))];
      case RibbonChoiceSource.fonts:
        final fonts = await c.fonts();
        return [for (final f in fonts.keys) (f, f)];
      case RibbonChoiceSource.sizes:
        final fonts = await c.fonts();
        final font = c.stateOf('.uno:CharFontName');
        final sizes =
            fonts[font] ?? (fonts.isEmpty ? _defaultSizes : fonts.values.first);
        return [for (final s in sizes) (s, s)];
      case RibbonChoiceSource.paragraphStyles:
        final styles = await c.styles();
        final list =
            styles['ParagraphStyles'] ?? styles['graphics'] ?? const [];
        return [for (final s in list) (s, s)];
    }
  }

  static const _defaultSizes = [
    '8', '9', '10', '11', '12', '14', '16', '18', '20', '24', '28', '36', //
    '48', '72',
  ];

  String _current(String label) {
    final value = control.command.isEmpty
        ? null
        : controller.stateOf(control.command);
    if (value == null || value.isEmpty) return label;
    for (final e in control.entries) {
      if (e.value == value) return _labelOf(e);
    }
    return value;
  }

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final entries = await _entries();
    if (!context.mounted || entries.isEmpty) return;
    final at = box.localToGlobal(Offset(0, box.size.height), ancestor: overlay);
    final chosen = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & Size(box.size.width, 1),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(maxHeight: 420, minWidth: 140),
      items: [
        for (final (value, label) in entries)
          PopupMenuItem<String>(
            key: ValueKey('ribbon-${control.id}-$value'),
            value: value,
            height: 30,
            child: Text(label),
          ),
      ],
    );
    if (chosen == null) return;
    officeTrail('ribbon ${control.id}');
    if (control.command.isEmpty) {
      // The entry is the command itself (line spacing).
      controller.uno(chosen);
    } else {
      controller.uno(control.command, control.args(chosen));
    }
  }

  @override
  Widget buildContent(BuildContext context) {
    final p = _presentation(
      controller,
      control.tomId,
      edits: true,
      usable:
          _usable(controller, edits: true) &&
          (control.command.isEmpty || controller.isEnabled(control.command)),
    );
    if (!p.visible) return const SizedBox.shrink();
    final enabled = p.enabled;
    final label = TomCtr.text(_path, 'tooltip');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: SizedBox(
        width: control.width,
        height: 30,
        child: Builder(
          builder: (context) => OutlinedButton(
            key: ValueKey('ribbon-${control.id}'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: enabled ? () => unawaited(_open(context)) : null,
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: p.tooltip ?? label,
                    child: Text(
                      _current(label),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColourButton extends TomStatefulWidget {
  _ColourButton({required this.control, required this.controller});

  final RibbonColour control;
  final TomOfficeEditorController controller;

  @override
  State<_ColourButton> createState() => _ColourButtonState();
}

class _ColourButtonState extends TomState<_ColourButton> {
  RibbonColour get control => widget.control;
  TomOfficeEditorController get controller => widget.controller;

  @override
  Widget buildContent(BuildContext context) {
    final c = controller;
    final p = _presentation(
      c,
      control.tomId,
      edits: true,
      usable: _usable(c, edits: true),
    );
    if (!p.visible) return const SizedBox.shrink();
    final enabled = p.enabled;
    final menu = _presentation(
      c,
      control.menuTomId,
      edits: true,
      usable: enabled,
    );
    final colour = c.lastColour(control.command, control.initial);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TomIconButton(
          key: ValueKey('ribbon-${control.id}'),
          tomId: control.tomId,
          tooltip: p.tooltip,
          visualDensity: VisualDensity.compact,
          onPressed: enabled
              ? () => c.applyColour(control.command, control.argument, colour)
              : null,
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(control.icon, size: 18),
              Container(
                width: 18,
                height: 4,
                color: colour < 0 ? Colors.black : Color(0xFF000000 | colour),
              ),
            ],
          ),
        ),
        if (menu.visible)
          SizedBox(
            width: 18,
            child: TomIconButton(
              key: ValueKey('ribbon-${control.id}-menu'),
              tomId: control.menuTomId,
              tooltip: menu.tooltip,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              onPressed: menu.enabled ? () => unawaited(_pick(context)) : null,
              icon: const Icon(Icons.arrow_drop_down, size: 16),
            ),
          ),
      ],
    );
  }

  Future<void> _pick(BuildContext context) async {
    final scope = widget.constructionScope;
    final title = TomCtr.text(
      TomCtr.resolvePath(control.tomId, scope),
      'tooltip',
    );
    final choice = await showDialog<_ColourChoice>(
      context: context,
      builder: (context) => scope.runInScope(
        () => TomOfficeColourPicker(
          title: title,
          recent: controller.recentColours,
        ),
      ),
    );
    if (choice == null) return;
    switch (choice) {
      case _Colour(:final rgb):
        controller.applyColour(control.command, control.argument, rgb);
      case _Custom():
        // LibreOffice's colour dialog has no command of its own: the
        // properties dialog's page holds *Pick…*, which opens it.
        officeTrail('ribbon ${control.id}: custom colour');
        controller.uno(control.customDialog);
    }
  }
}

sealed class _ColourChoice {
  const _ColourChoice();
}

final class _Colour extends _ColourChoice {
  const _Colour(this.rgb);
  final int rgb;
}

final class _Custom extends _ColourChoice {
  const _Custom();
}

/// The colour picker: LibreOffice's palette, the recent colours,
/// *Automatic* and *Custom colour…*, in `tom_office_editor`'s words under
/// the scope it is constructed in.
class TomOfficeColourPicker extends TomStatefulWidget {
  /// A picker titled [title] (in its words) with the [recent] colours.
  TomOfficeColourPicker({super.key, required this.title, required this.recent});

  /// What it picks for.
  final String title;

  /// The recent colours, newest first.
  final List<int> recent;

  @override
  TomScope get constructionScope =>
      tomOfficeEditorScopeFor(super.constructionScope);

  @override
  State<TomOfficeColourPicker> createState() => _ColourPickerState();
}

class _ColourPickerState extends TomState<TomOfficeColourPicker> {
  String get title => widget.title;
  List<int> get recent => widget.recent;

  Widget _swatch(BuildContext context, int rgb, {String prefix = 'colour'}) {
    final hex = rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: Tooltip(
        message: '#$hex',
        child: InkWell(
          key: ValueKey('$prefix-$hex'),
          onTap: () => Navigator.pop(context, _Colour(rgb)),
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: Color(0xFF000000 | rgb),
              border: Border.all(color: Colors.black26),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildContent(BuildContext context) => AlertDialog(
    title: Text(title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TomTextButton(
          key: const ValueKey('colour-automatic'),
          tomId: 'ribbon.colourPicker.automaticButton',
          onPressed: () =>
              Navigator.pop(context, const _Colour(kOfficeAutomaticColour)),
        ),
        for (final row in kOfficePalette)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final rgb in row) _swatch(context, rgb)],
          ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 8),
          TomText(
            tomId: 'ribbon.colourPicker.recentText',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final rgb in recent) _swatch(context, rgb, prefix: 'recent'),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TomTextButton(
        key: const ValueKey('colour-custom'),
        tomId: 'ribbon.colourPicker.customColourButton',
        onPressed: () => Navigator.pop(context, const _Custom()),
      ),
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
    ],
  );
}
