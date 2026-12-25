// A widget built on the in-SDK Material library, inside a material_ui
// application: without the host its ink asserts that it has no Material
// ancestor and it reads the in-SDK default theme; with it, its ink works and
// it reads the application's colours.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';

/// Stands in for a third-party widget: an in-SDK InkWell, and the primary
/// colour it reads from the in-SDK theme.
class _LegacyWidget extends StatelessWidget {
  const _LegacyWidget({required this.onPrimary});
  final void Function(Color) onPrimary;

  @override
  Widget build(BuildContext context) {
    onPrimary(legacy.Theme.of(context).colorScheme.primary);
    return legacy.InkWell(onTap: () {}, child: const Text('legacy'));
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B0000)),
  ),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('LEGACYHOST-1: without the host the legacy ink finds no '
      'Material ancestor', (tester) async {
    await tester.pumpWidget(_app(_LegacyWidget(onPrimary: (_) {})));
    expect(tester.takeException(), isAssertionError);
  });

  testWidgets('LEGACYHOST-2: inside the host the legacy ink works and reads '
      'the application\'s colours', (tester) async {
    Color? seen;
    late Color expected;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            expected = Theme.of(context).colorScheme.primary;
            return TomLegacyMaterialHost(
              child: _LegacyWidget(onPrimary: (c) => seen = c),
            );
          },
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('legacy'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(seen, expected);
  });

  testWidgets('LEGACYHOST-3: a host without an application (no '
      'Localizations above it) still hosts the legacy widget', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TomLegacyMaterialHost(child: _LegacyWidget(onPrimary: (_) {})),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('legacy'), findsOneWidget);
  });

  testWidgets('LEGACYHOST-4: as the application\'s builder the host leaves '
      'the application\'s own icon theme and text style as they were', (
    tester,
  ) async {
    IconThemeData? withoutHost;
    TextStyle? textWithout;
    IconThemeData? withHost;
    TextStyle? textWith;
    Widget probe(void Function(IconThemeData, TextStyle) seen) => Builder(
      builder: (context) {
        seen(IconTheme.of(context), DefaultTextStyle.of(context).style);
        return const SizedBox();
      },
    );
    ThemeData theme() => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B0000)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme(),
        home: probe((i, t) {
          withoutHost = i;
          textWithout = t;
        }),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme(),
        builder: tomLegacyMaterialBuilder,
        home: probe((i, t) {
          withHost = i;
          textWith = t;
        }),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(withHost, withoutHost);
    expect(textWith, textWithout);
  });
}
