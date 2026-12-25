import 'package:material_ui/material_ui.dart';
import '../ui_controls_texts.dart';

/// A simple search box widget reusable across editors.
///
/// Shows a text field with search/clear icons, plus optional buttons for
/// navigation (next/previous) and replace functionality.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.onSearch,
    this.onReplace,
    this.onNext,
    this.onPrevious,
    this.showReplace = false,
    this.showNavigation = true,
    this.hintText,
    this.matchCount,
    this.currentMatch,
  });

  final ValueChanged<String> onSearch;
  final void Function(String search, String replace)? onReplace;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final bool showReplace;
  final bool showNavigation;

  /// The search field's hint; null: the package's own (`Search…`).
  final String? hintText;
  final int? matchCount;
  final int? currentMatch;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _searchController = TextEditingController();
  final _replaceController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = tomUiControlsTexts;
    final previous = texts.grade('search.previousIconButton');
    final next = texts.grade('search.nextIconButton');
    final replace = texts.grade('search.replaceIconButton');
    final notPermitted = texts.word('common.notPermittedText.label');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText:
                      widget.hintText ??
                      texts.word('search.querySearchField.hint'),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            widget.onSearch('');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                style: theme.textTheme.bodySmall,
                onChanged: widget.onSearch,
              ),
            ),
            if (widget.matchCount != null) ...[
              const SizedBox(width: 4),
              Text(
                texts.word(
                  'search.matchCountText.label',
                  params: {
                    'current': widget.currentMatch ?? 0,
                    'total': widget.matchCount,
                  },
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (widget.showNavigation) ...[
              if (previous.isVisible)
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_up, size: 18),
                  onPressed: previous.isInteractive ? widget.onPrevious : null,
                  tooltip: previous.isInteractive
                      ? texts.word('search.previousIconButton.tooltip')
                      : notPermitted,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
              if (next.isVisible)
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                  onPressed: next.isInteractive ? widget.onNext : null,
                  tooltip: next.isInteractive
                      ? texts.word('search.nextIconButton.tooltip')
                      : notPermitted,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
            ],
          ],
        ),
        if (widget.showReplace && replace.isVisible) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replaceController,
                  decoration: InputDecoration(
                    hintText: texts.word('search.replaceSearchField.hint'),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.find_replace, size: 18),
                onPressed: widget.onReplace != null && replace.isInteractive
                    ? () => widget.onReplace!(
                        _searchController.text,
                        _replaceController.text,
                      )
                    : null,
                tooltip: replace.isInteractive
                    ? texts.word('search.replaceIconButton.tooltip')
                    : notPermitted,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
