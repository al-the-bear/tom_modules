import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'commands.dart';

/// The colours a tool bar offers for text and for its background, by name.
///
/// A fixed few: a body stores any colour, and what a tool bar offers is a
/// choice a reader makes in one glance.
const Map<String, String> tomRichTextPalette = {
  'red': '#D32F2F',
  'orange': '#F57C00',
  'yellow': '#FBC02D',
  'green': '#388E3C',
  'blue': '#1976D2',
  'purple': '#7B1FA2',
  'grey': '#616161',
};

/// The tool bar of a rich-text body: every control of the command set, sent
/// to [sink].
///
/// With no sink every control is **disabled, not absent**: a row that appears
/// and disappears as the caret moves is a row the other buttons shift under.
/// A host with one tool bar for several bodies passes whichever body is in
/// front.
///
/// Its grade is `toolbar.formattingPanel`: `none` builds nothing, `read` and
/// `disabled` show every control inactive. Each control is an element of
/// its own (`toolbar.boldIconButton`, …), so a policy can take single ones
/// away.
class TomRichTextToolbar extends TomStatelessWidget {
  TomRichTextToolbar({super.key, required this.sink, this.wrap = false});

  /// The body the controls command, or null for none.
  final TomRichTextCommandSink? sink;

  /// Lays the controls out in rows that wrap rather than one row, where a
  /// single row would put most controls off-screen (a phone's sheet).
  final bool wrap;

  /// Narrower than an icon button's usual forty pixels: the bar is seventeen
  /// controls long and sits beside other groups.
  static const _tight = BoxConstraints.tightFor(width: 32, height: 36);

  static const _markIcons = {
    TomRichTextMark.bold: Icons.format_bold,
    TomRichTextMark.italic: Icons.format_italic,
    TomRichTextMark.underline: Icons.format_underlined,
    TomRichTextMark.strikethrough: Icons.format_strikethrough,
    TomRichTextMark.code: Icons.code,
  };

  @override
  Widget buildContent(BuildContext context) {
    final grade = TomAuthorization.resolveAuth(
      TomCtr.resolvePath('toolbar.formattingPanel', TomScope.current)!,
    );
    if (!grade.isVisible) return const SizedBox.shrink();
    final sink = grade.isInteractive ? this.sink : null;
    final state = sink?.state ?? TomRichTextState.none;

    VoidCallback? send(TomRichTextCommand command) =>
        sink == null || !sink.supports(command)
        ? null
        : () => sink.apply(command);

    /// A control: [tomId] its element, [key] its widget key's suffix.
    Widget toggle(
      String tomId,
      String key,
      IconData icon,
      TomRichTextCommand command, {
      bool on = false,
    }) => TomIconButton(
      key: Key('tom-format-$key'),
      tomId: tomId,
      isSelected: on,
      visualDensity: VisualDensity.compact,
      constraints: _tight,
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: 18),
      onPressed: send(command),
    );

    bool blockIs(TomRichTextBlock block) => state.block == block;

    /// The block kind a list or code toggle sets: back to a paragraph when
    /// the block already is one.
    TomSetBlock toggled(TomRichTextBlock block) =>
        TomSetBlock(blockIs(block) ? TomRichTextBlock.paragraph : block);

    final children = <Widget>[
      toggle(
        'toolbar.boldIconButton',
        'bold',
        _markIcons[TomRichTextMark.bold]!,
        const TomToggleMark(TomRichTextMark.bold),
        on: state.marks.contains(TomRichTextMark.bold),
      ),
      toggle(
        'toolbar.italicIconButton',
        'italic',
        _markIcons[TomRichTextMark.italic]!,
        const TomToggleMark(TomRichTextMark.italic),
        on: state.marks.contains(TomRichTextMark.italic),
      ),
      toggle(
        'toolbar.underlineIconButton',
        'underline',
        _markIcons[TomRichTextMark.underline]!,
        const TomToggleMark(TomRichTextMark.underline),
        on: state.marks.contains(TomRichTextMark.underline),
      ),
      toggle(
        'toolbar.strikethroughIconButton',
        'strikethrough',
        _markIcons[TomRichTextMark.strikethrough]!,
        const TomToggleMark(TomRichTextMark.strikethrough),
        on: state.marks.contains(TomRichTextMark.strikethrough),
      ),
      toggle(
        'toolbar.inlineCodeIconButton',
        'code',
        _markIcons[TomRichTextMark.code]!,
        const TomToggleMark(TomRichTextMark.code),
        on: state.marks.contains(TomRichTextMark.code),
      ),
      TomIconButton(
        key: const Key('tom-format-link'),
        tomId: 'toolbar.linkIconButton',
        visualDensity: VisualDensity.compact,
        constraints: _tight,
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.link, size: 18),
        // A link is put on text, so it needs some.
        onPressed:
            sink == null ||
                !state.hasRange ||
                !sink.supports(const TomSetLink(''))
            ? null
            : () => _editLink(context, sink),
      ),
      _ColorMenu(
        keyName: 'text-color',
        tomId: 'toolbar.textColorSelect',
        icon: Icons.format_color_text,
        enabled:
            sink != null &&
            state.hasRange &&
            sink.supports(const TomSetTextColor(null)),
        onChosen: (color) => sink?.apply(TomSetTextColor(color)),
      ),
      _ColorMenu(
        keyName: 'background-color',
        tomId: 'toolbar.backgroundColorSelect',
        icon: Icons.format_color_fill,
        enabled:
            sink != null &&
            state.hasRange &&
            sink.supports(const TomSetBackgroundColor(null)),
        onChosen: (color) => sink?.apply(TomSetBackgroundColor(color)),
      ),
      // A divider needs a bounded height; in wrapping rows a gap says the
      // same thing.
      if (wrap)
        const SizedBox(width: 8)
      else
        const VerticalDivider(width: 8, indent: 8, endIndent: 8),
      _BlockMenu(sink: sink, state: state),
      toggle(
        'toolbar.bulletedListIconButton',
        'bulleted-list',
        Icons.format_list_bulleted,
        toggled(TomRichTextBlock.bulletedList),
        on: blockIs(TomRichTextBlock.bulletedList),
      ),
      toggle(
        'toolbar.numberedListIconButton',
        'numbered-list',
        Icons.format_list_numbered,
        toggled(TomRichTextBlock.numberedList),
        on: blockIs(TomRichTextBlock.numberedList),
      ),
      toggle(
        'toolbar.checklistIconButton',
        'todo-list',
        Icons.checklist,
        toggled(TomRichTextBlock.todoList),
        on: blockIs(TomRichTextBlock.todoList),
      ),
      toggle(
        'toolbar.outdentIconButton',
        'outdent',
        Icons.format_indent_decrease,
        const TomOutdent(),
      ),
      toggle(
        'toolbar.indentIconButton',
        'indent',
        Icons.format_indent_increase,
        const TomIndent(),
      ),
      toggle(
        'toolbar.codeBlockIconButton',
        'code-block',
        Icons.terminal,
        toggled(TomRichTextBlock.code),
        on: blockIs(TomRichTextBlock.code),
      ),
      toggle(
        'toolbar.dividerIconButton',
        'divider',
        Icons.horizontal_rule,
        const TomInsertDivider(),
      ),
      toggle(
        'toolbar.pageBreakIconButton',
        'page-break',
        Icons.insert_page_break,
        const TomInsertPageBreak(),
      ),
    ];
    return wrap
        ? Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          )
        : Row(mainAxisSize: MainAxisSize.min, children: children);
  }

  static Future<void> _editLink(
    BuildContext context,
    TomRichTextCommandSink sink,
  ) async {
    final result = await showTomRichTextLinkDialog(context);
    if (result == null) return;
    await sink.apply(TomSetLink(result.$1));
  }
}

/// Paragraph, the six heading levels and quote: what a block is, as one menu,
/// because they exclude one another.
class _BlockMenu extends TomStatelessWidget {
  _BlockMenu({required this.sink, required this.state});

  final TomRichTextCommandSink? sink;
  final TomRichTextState state;

  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    final sink = this.sink;
    bool current(TomSetBlock choice) =>
        state.block == choice.block &&
        (choice.block != TomRichTextBlock.heading ||
            state.headingLevel == choice.level);
    TomCheckedPopupMenuItem<TomSetBlock> item(
      String tomId,
      String keyName,
      TomSetBlock choice, {
      Map<String, Object?>? params,
    }) => TomCheckedPopupMenuItem<TomSetBlock>(
      key: Key('tom-format-block-$keyName'),
      tomId: tomId,
      params: params,
      value: choice,
      checked: current(choice),
      enabled: sink != null && sink.supports(choice),
      child: TomText(tomId: tomId, params: params),
    );

    return TomPopupMenuButton<TomSetBlock>(
      key: const Key('tom-format-block'),
      tomId: 'toolbar.blockStyleSelect',
      enabled: sink != null,
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.title, size: 18),
      onSelected: (choice) => sink?.apply(choice),
      // Built when the menu opens, outside the scope: entered again.
      itemBuilder: (context) => scope.runInScope(
        () => [
          item(
            'blockStyle.paragraphMenuItem',
            'paragraph',
            const TomSetBlock(TomRichTextBlock.paragraph),
          ),
          for (var level = 1; level <= 6; level++)
            item(
              'blockStyle.headingMenuItem',
              'heading-$level',
              TomSetBlock(TomRichTextBlock.heading, level: level),
              params: {'level': level},
            ),
          item(
            'blockStyle.quoteMenuItem',
            'quote',
            const TomSetBlock(TomRichTextBlock.quote),
          ),
        ],
      ),
    );
  }
}

class _ColorMenu extends TomStatelessWidget {
  _ColorMenu({
    required this.keyName,
    required this.tomId,
    required this.icon,
    required this.enabled,
    required this.onChosen,
  });

  final String keyName;
  final String tomId;
  final IconData icon;
  final bool enabled;
  final ValueChanged<String?> onChosen;

  /// A value a menu can hold for "no colour"; null is a dismissed menu.
  static const _none = '';

  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    return TomPopupMenuButton<String>(
      key: Key('tom-format-$keyName'),
      tomId: tomId,
      enabled: enabled,
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: 18),
      onSelected: (value) => onChosen(value == _none ? null : value),
      // Built when the menu opens, outside the scope: entered again.
      itemBuilder: (context) => scope.runInScope(
        () => [
          TomPopupMenuItem(
            key: Key('tom-format-$keyName-none'),
            tomId: 'colors.noneMenuItem',
            value: _none,
            child: TomText(tomId: 'colors.noneMenuItem'),
          ),
          _colorItem('colors.redMenuItem', 'red'),
          _colorItem('colors.orangeMenuItem', 'orange'),
          _colorItem('colors.yellowMenuItem', 'yellow'),
          _colorItem('colors.greenMenuItem', 'green'),
          _colorItem('colors.blueMenuItem', 'blue'),
          _colorItem('colors.purpleMenuItem', 'purple'),
          _colorItem('colors.greyMenuItem', 'grey'),
        ],
      ),
    );
  }

  /// The entry of the palette colour [name], captioned by [tomId].
  PopupMenuItem<String> _colorItem(String tomId, String name) {
    final value = tomRichTextPalette[name]!;
    return TomPopupMenuItem(
      key: Key('tom-format-$keyName-$name'),
      tomId: tomId,
      value: value,
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            color: Color(0xFF000000 | int.parse(value.substring(1), radix: 16)),
          ),
          const SizedBox(width: 8),
          TomText(tomId: tomId),
        ],
      ),
    );
  }
}

/// Asks for a link address: a record holding the address, or null to remove
/// the link; null when dismissed.
Future<(String?,)?> showTomRichTextLinkDialog(BuildContext context) =>
    TomDialogs.showDialog<(String?,)>(
      context: context,
      builder: (context) => _LinkDialog(),
    );

class _LinkDialog extends TomStatefulWidget {
  _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends TomState<_LinkDialog> {
  final _address = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget buildContent(BuildContext context) => TomAlertDialog(
    key: const Key('tom-format-link-dialog'),
    tomId: 'link.linkDialog',
    // Scrollable as a whole, title included: at double text on a phone the
    // field and the three buttons are taller than the screen.
    scrollable: true,
    content: TomTextField(
      key: const Key('tom-format-link-address'),
      tomId: 'link.addressField',
      controller: _address,
      autofocus: true,
      onSubmitted: (_) => _confirm(),
    ),
    actions: [
      TomTextButton(
        tomId: 'link.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomTextButton(
        key: const Key('tom-format-link-remove'),
        tomId: 'link.removeButton',
        onPressed: () => Navigator.pop(context, (null,)),
      ),
      TomFilledButton(
        key: const Key('tom-format-link-confirm'),
        tomId: 'link.confirmButton',
        onPressed: _confirm,
      ),
    ],
  );

  void _confirm() {
    final address = _address.text.trim();
    if (address.isEmpty) return;
    Navigator.pop(context, (address,));
  }
}
