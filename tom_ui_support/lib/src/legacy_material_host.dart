// The one place a Tom UI module meets the in-SDK Material library: the
// third-party widgets the modules embed (a calendar, a grid, a rich-text
// editor, Markdown and code views, a terminal, a camera preview) are still
// built on `package:flutter/material.dart`, whose types are distinct from
// `package:material_ui`'s. This file is the deliberate exception to "no
// import of package:flutter/material.dart"; it goes when the last of those
// packages moves to material_ui.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:material_ui/material_ui.dart';

/// Hosts [child], a widget of a package still built on the in-SDK Material
/// library, inside a `material_ui` application.
///
/// The two libraries' types are distinct, so such a widget finds neither the
/// application's theme nor its Material localizations, and its ink (an
/// `InkWell`, a button) asserts that it has no Material ancestor. The host
/// supplies all three: [MaterialUiCompatibilityBridge] maps the application's
/// `material_ui` theme onto the in-SDK one and provides the in-SDK
/// localizations, and a transparent in-SDK `Material` gives the ink a surface
/// without painting anything.
///
/// ```dart
/// TomLegacyMaterialHost(child: TableCalendar(...))
/// ```
class TomLegacyMaterialHost extends StatelessWidget {
  /// Hosts [child].
  const TomLegacyMaterialHost({super.key, required this.child});

  /// The widget of a package still on the in-SDK Material library.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Widget bridged = MaterialUiCompatibilityBridge(
      child: legacy.Material(
        type: legacy.MaterialType.transparency,
        child: child,
      ),
    );
    // Why: the bridge overrides the enclosing Localizations, which a widget
    // hosted without an application (a bare `Directionality`) lacks; such a
    // host opens a scope of its own for the bridge to override.
    if (Localizations.maybeLocaleOf(context) != null) return bridged;
    return Localizations(
      locale: const Locale('en', 'US'),
      delegates: const [DefaultWidgetsLocalizations.delegate],
      child: bridged,
    );
  }
}

/// A `MaterialApp.builder` that hosts the whole application in
/// [TomLegacyMaterialHost]: what a widget of a package still built on the
/// in-SDK Material library shows in an overlay — a menu, a dialog, a popup —
/// is built above the widget's own place, under the navigator, so only a host
/// above the navigator reaches it.
///
/// The application's own widgets look as they did without it: the in-SDK
/// theme and `Material` the host inserts also set the widgets-level icon
/// theme and default text style, so the builder puts the application's back
/// below them. Only what reads the in-SDK `Theme` sees the mapped theme.
///
/// ```dart
/// MaterialApp(builder: tomLegacyMaterialBuilder, home: ...)
/// ```
Widget tomLegacyMaterialBuilder(BuildContext context, Widget? child) {
  final iconTheme = IconTheme.of(context);
  final text = DefaultTextStyle.of(context);
  return TomLegacyMaterialHost(
    child: IconTheme(
      data: iconTheme,
      child: DefaultTextStyle(
        style: text.style,
        textAlign: text.textAlign,
        softWrap: text.softWrap,
        overflow: text.overflow,
        maxLines: text.maxLines,
        textWidthBasis: text.textWidthBasis,
        textHeightBehavior: text.textHeightBehavior,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
}
