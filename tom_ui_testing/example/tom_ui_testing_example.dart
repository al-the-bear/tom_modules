// A widget test with tom_ui_testing: real fonts, a golden case that is
// skipped with its reason where goldens do not run, a shot that checks its
// content, contrast and machine paths before its pixels, and a wait for a
// network-backed action.
//
// Put a file like this under your package's `test/` and run `flutter test`.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_ui_testing/tom_ui_testing.dart';

void main() {
  setUpAll(() async {
    await loadTomGoldenFonts();
    // Failure pictures go to testlog/goldens/, never beside the test.
    useTomTestlogComparator('test/greeting_golden_test.dart');
  });

  tomGoldenTestWidgets('the greeting card', 'greeting_card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Hello, Tom'))),
      ),
    );
    await expectTomShot(
      tester,
      shot: find.byType(MaterialApp),
      content: find.byType(Scaffold),
      marker: 'Hello, Tom',
      reason: 'the card shows its greeting',
      path: 'goldens/greeting_card.png',
    );
  });

  testWidgets('a result arrives from the network', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Loader()));
    // Real time passes between frames until the text shows, or the test
    // fails naming what was on screen.
    await tester.pumpUntil(find.text('Loaded'));
  });
}

class _Loader extends StatefulWidget {
  const _Loader();

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  String _text = 'Loading';

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 50), () {
      if (mounted) setState(() => _text = 'Loaded');
    });
  }

  @override
  Widget build(BuildContext context) => Text(_text);
}
