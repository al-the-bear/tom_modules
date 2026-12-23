# Changelog

## 0.2.0

- The controls read their words from `lib/resources/tom_ui_controls_en.json` at the root under the package's name, whatever scope the widget that shows them was constructed in: the search box's hints, match count and tooltips, the collapse toggle's and action button's semantic labels. `SearchBox.hintText` is now optional (default the package's `Search…`); words a host passes stay its own.
- The search box's previous, next and replace controls are elements with their own grades (`search.previousIconButton`, `search.nextIconButton`, `search.replaceIconButton`): left out for `none`, inactive under the not-permitted text below `full`.
- New dependency on `tom_core_kernel_base` (Tom Core's text resources).

## 0.1.0

- `TreeView`: a click on a row's content gives the tree the keyboard, so the
  arrows, Enter and Space work at once (a focusable child of the row, such as
  an inline text field, keeps its own focus); a controller change schedules
  the frame that redraws the tree, so a change from the keyboard is drawn at
  once instead of with the next frame something else asks for.
- The tree view (`TreeView`, `TreeController`, `TreeNode`, `TreeTheme`), the
  split panels (`SplitPanel`, `DraggableSeparator`), the search box
  (`SearchBox`), the small controls (`ActionButton`, `CollapseToggle`,
  `NodeActionRow`) and the validation markers (`ValidationBadge`,
  `ValidationTooltip`, `ValidationError`, `ErrorPropagator`), taken out of
  Tom Forge's `tom_editors_shared`, which re-exports them.
- Widget tests for each, and an example: a tree in a split panel with a
  search box.
