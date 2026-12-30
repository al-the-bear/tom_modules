// A small app using tom_ui_support: a hue kept readable on its background,
// a notice that replaces the earlier one of its kind, and an editing surface
// a host's Copy command acts on.
import 'package:material_ui/material_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

void main() => runApp(const MaterialApp(home: ExamplePage()));

class ExamplePage extends StatelessWidget {
  const ExamplePage({super.key});

  @override
  Widget build(BuildContext context) {
    const chip = Color(0xFFFFE0B2);
    // Orange text on its own tinted chip, darkened until it meets WCAG AA.
    final label = tomReadableOn(Colors.orange, chip);
    return Scaffold(
      body: Column(
        children: [
          Container(
            color: chip,
            padding: const EdgeInsets.all(8),
            child: Text(
              'High priority (contrast '
              '${tomContrastRatio(label, chip).toStringAsFixed(1)}:1)',
              style: TextStyle(color: label),
            ),
          ),
          // The text field a host's clipboard and text commands act on.
          const TomEditingSurface(
            kind: TomEditingSurfaceKind.richText,
            child: TextField(),
          ),
          TextButton(
            // A burst of saves shows the latest notice, not a queue of them.
            onPressed: () => tomShowNotice(
              ScaffoldMessenger.maybeOf(context),
              kind: 'saved',
              message: 'Saved',
            ),
            child: const Text('Save'),
          ),
          TextButton(
            onPressed: () =>
                tomPerformFocusedTextCommand(TomEditingCommand.copy),
            child: const Text('Copy'),
          ),
        ],
      ),
    );
  }
}
