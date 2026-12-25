import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// A row number, with the divider under it that sets the row's height.
///
/// The height a drag reaches is shown while it lasts — as the number, and as
/// the row itself, which [onPreview] redraws at it — and stored when it
/// ends; the row's stored height is the number's tooltip.
///
/// A plain [StatelessWidget], not a `TomStatelessWidget`: the grid redraws
/// the row while a drag lasts, and the header must stay the same element so
/// the drag's recognizer survives; its tooltip is built under [scope].
class TomSheetRowHeader extends StatelessWidget {
  final int row;
  final double Function() height;
  final ValueNotifier<(int, double)?> drag;
  final void Function(int row, double? height) onPreview;

  /// Stores the height a drag reached; null: the row cannot be resized.
  final bool Function(int row, double height)? onResized;

  /// The scope the grid was constructed in, which the tooltip's text is read
  /// under.
  final TomScope scope;

  const TomSheetRowHeader({
    super.key,
    required this.row,
    required this.height,
    required this.drag,
    required this.onPreview,
    required this.onResized,
    required this.scope,
  });

  static const double _minHeight = 16;

  @override
  Widget build(BuildContext context) {
    final resize = onResized;
    return Stack(
      fit: StackFit.expand,
      children: [
        scope.runInScope(
          () => TomTooltip(
            tomId: 'rowHeader.heightTooltip',
            params: {'row': row, 'height': height().round()},
            child: Center(
              child: ValueListenableBuilder(
                valueListenable: drag,
                builder: (context, dragging, _) => Text(
                  dragging != null && dragging.$1 == row
                      ? '${dragging.$2.round()}'
                      : '$row',
                  key: Key('tom-sheet-row-header-$row'),
                ),
              ),
            ),
          ),
        ),
        if (resize != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 6,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeRow,
              child: GestureDetector(
                key: Key('tom-sheet-row-divider-$row'),
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) => drag.value = (row, height()),
                onVerticalDragUpdate: (details) {
                  final current = drag.value;
                  if (current == null) return;
                  final next = current.$2 + details.delta.dy;
                  final reached = next < _minHeight ? _minHeight : next;
                  drag.value = (row, reached);
                  onPreview(row, reached);
                },
                onVerticalDragEnd: (_) {
                  final reached = drag.value;
                  drag.value = null;
                  if (reached == null) return;
                  // A store that changed nothing rebuilds nothing, so the
                  // previewed row is put back at its stored height here.
                  if (!resize(row, reached.$2.roundToDouble())) {
                    onPreview(row, null);
                  }
                },
                onVerticalDragCancel: () {
                  drag.value = null;
                  onPreview(row, null);
                },
              ),
            ),
          ),
      ],
    );
  }
}
