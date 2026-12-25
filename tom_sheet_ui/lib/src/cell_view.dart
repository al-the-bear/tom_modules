import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';

/// Draws what an embedded cell holds: the host's object, at [address].
typedef TomSheetEmbeddedCellBuilder = Widget Function(
  BuildContext context,
  CellAddress address,
  Object embedded,
);

/// One spreadsheet cell as the grid draws it.
///
/// PlutoGrid's `renderer` hook is per column, but a sheet decides per cell —
/// so this widget branches on the cell's kind: a literal's value, a formula's
/// computed result (italic, with the sheets it reads as a tooltip), or an
/// embedded cell drawn by the host's [embeddedBuilder].
class TomSheetCellView extends TomStatelessWidget {
  TomSheetCellView({
    super.key,
    required this.address,
    required this.cell,
    required this.engine,
    this.embeddedBuilder,
    this.referencesOf,
  });

  final CellAddress address;
  final FormulaCell? cell;
  final SheetEngine engine;

  /// Draws an embedded cell; without one the cell shows its object as text.
  final TomSheetEmbeddedCellBuilder? embeddedBuilder;

  /// The sheets a formula reads, one line each, shown as a tooltip.
  final List<String> Function(String formula)? referencesOf;

  @override
  Widget buildContent(BuildContext context) {
    final cell = this.cell;
    if (cell == null) return const SizedBox.shrink();
    switch (cell.kind) {
      case FormulaCellKind.embedded:
        final builder = embeddedBuilder;
        if (builder == null) return Text('${cell.embedded}');
        // An embedded object lays out at its natural height; the grid row is
        // a host of a fixed height — 4× the base by default — so the object
        // scrolls (and clips) within the cell instead of overflowing it.
        return ClipRect(
          child: SingleChildScrollView(
            child: builder(context, address, cell.embedded!),
          ),
        );
      case FormulaCellKind.formula:
        final value = Text(
          engine.valueOf(address).display,
          style: const TextStyle(fontStyle: FontStyle.italic),
        );
        final references = referencesOf?.call(cell.formula!) ?? const [];
        if (references.isEmpty) return value;
        return TomTooltip(
          key: Key('tom-sheet-cell-refs-${address.encode()}'),
          tomId: 'cell.referencesTooltip',
          params: {'references': references.join('\n')},
          child: value,
        );
      case FormulaCellKind.value:
        return Text(formulaValueOfLiteral(cell.value).display);
    }
  }
}
