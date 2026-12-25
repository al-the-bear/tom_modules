/// The controls in their words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The controls read `lib/resources/tom_ui_controls_en.json` at the root
/// under the package's name, whatever scope the widget that shows them was
/// constructed in; the search box's buttons are graded by the elements
/// `lib/resources/tom_ui_controls_auth.json` declares.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_ui_controls/tom_ui_controls.dart';

const _package = 'tom_ui_controls';

Future<void> _pump(WidgetTester tester, {String scope = 'some_editor'}) =>
    tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: runInScopePath(
            scope,
            () => SearchBox(
              onSearch: (_) {},
              onNext: () {},
              onPrevious: () {},
              onReplace: (_, _) {},
              showReplace: true,
              matchCount: 3,
              currentMatch: 1,
            ),
          ),
        ),
      ),
    );

IconButton _button(WidgetTester tester, String tooltip) => tester.widget(
  find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
);

void main() {
  testWidgets('built inside another package\'s widget, the search box reads '
      'the package\'s words at the root', (tester) async {
    await _pump(tester, scope: 'host.some_editor');
    expect(find.text('Search…'), findsOneWidget);
    expect(find.text('Replace…'), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    for (final tooltip in const [
      'Previous (Shift+F3)',
      'Next (F3)',
      'Replace',
    ]) {
      expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
    }
  });

  testWidgets('a hint the host passes is its own', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchBox(onSearch: (_) {}, hintText: 'Find a section'),
        ),
      ),
    );
    expect(find.text('Find a section'), findsOneWidget);
  });

  testWidgets('the collapse toggle names itself for assistive technology', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CollapseToggle(isExpanded: true, onToggle: () {})),
      ),
    );
    expect(find.bySemanticsLabel('Collapse'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the replace row graded none is not shown', (tester) async {
    await withAuthGrades(
      {'$_package.search.replaceIconButton': TomAuthState.none},
      () async {
        await _pump(tester);
        expect(find.text('Replace…'), findsNothing);
        expect(find.byTooltip('Replace'), findsNothing);
        expect(find.byTooltip('Next (F3)'), findsOneWidget);
      },
    );
  });

  testWidgets('a navigation button graded disabled is inactive and says it '
      'is not permitted', (tester) async {
    await withAuthGrades(
      {'$_package.search.nextIconButton': TomAuthState.disabled},
      () async {
        await _pump(tester);
        expect(find.byTooltip('Next (F3)'), findsNothing);
        expect(_button(tester, 'You may not change this').onPressed, isNull);
        expect(_button(tester, 'Previous (Shift+F3)').onPressed, isNotNull);
      },
    );
  });
}
