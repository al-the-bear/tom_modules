import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_formula/tom_formula.dart';

import 'clipboard.dart';

/// The lowered Dart expression of the formula [source] at [address], in a
/// copyable, read-only panel.
///
/// Diagnostic only: there is no "edit as Dart", the formula bar keeps showing
/// the source, and nothing here is stored. Its use is teaching — it is how a
/// user discovers the `formula` namespace a script can call, by looking at a
/// formula they already understand. [scope] is the scope the grid was
/// constructed in.
Future<void> showTomSheetFormulaAsDart(
  BuildContext context, {
  required CellAddress address,
  required String source,
  required TomScope scope,
  TomSheetTextClipboard clipboard = const TomSheetSystemClipboard(),
}) {
  final lowered = formulaLowering.lower(source);
  return scope.runInScope(
    () => TomDialogs.showDialog<void>(
      context: context,
      builder: (context) => scope.runInScope(() {
        final theme = Theme.of(context);
        return TomAlertDialog(
          key: const Key('tom-sheet-dart-panel'),
          tomId: 'asDart.dartDialog',
          params: {'address': address.encode()},
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(source, style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                if (lowered == null)
                  TomText(
                    key: const Key('tom-sheet-dart-unparseable'),
                    tomId: 'asDart.unparseableText',
                  )
                else
                  SelectableText(
                    lowered,
                    key: const Key('tom-sheet-dart-expression'),
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                const SizedBox(height: 8),
                TomText(
                  tomId: 'asDart.explanationText',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            if (lowered != null)
              TomTextButton(
                key: const Key('tom-sheet-dart-copy'),
                tomId: 'asDart.copyButton',
                onPressed: () => clipboard.setText(lowered),
              ),
            TomTextButton(
              tomId: 'asDart.closeButton',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );
      }),
    ),
  );
}
