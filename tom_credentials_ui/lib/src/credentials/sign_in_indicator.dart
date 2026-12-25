/// A status line's sign-in item.
///
/// An affordance rather than a report, so it does not vanish when nothing is
/// wrong. Signed out it reads **Sign in** and raises the token dialog
/// ([showTomTokenDialog], the same one a storage command raises when a backend
/// has no token); signed in it shows the host and account, and its popover
/// says how long the credential lasts and offers to replace it or sign out.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'sign_in.dart';
import 'token_dialog.dart';

class TomSignInIndicator extends TomStatelessWidget {
  final TomSignIn controller;

  /// Drops the label and keeps the icon — the phone's compact strip, where
  /// the tooltip (long-press) and the tap still work.
  final bool iconOnly;

  TomSignInIndicator({
    super.key,
    required this.controller,
    this.iconOnly = false,
  });

  /// Raises the token dialog for the controller's host and keeps the answer;
  /// null when the user cancelled.
  static Future<TomSignIn?> signIn(
    BuildContext context,
    TomSignIn controller,
  ) async {
    final token = await showTomTokenDialog(context, host: controller.host);
    if (token == null) return null;
    await controller.storeToken(token);
    return controller;
  }

  /// Read under the scope the item was constructed in (the workspace
  /// guideline `i18n.md`); the builders, which run later, re-enter it.
  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => scope.runInScope(() {
        final signedIn = controller.signedIn;
        final style = Theme.of(context).textTheme.labelSmall;
        final note = controller.sessionNote;
        if (signedIn == null) {
          final params = {'host': controller.host, 'note': ?note};
          return TomTooltip(
            tomId: 'signIn.signInButton',
            params: params,
            child: TomInkWell(
              key: const Key('tom-sign-in'),
              tomId: 'signIn.signInButton',
              onTap: () => scope.runInScope(() => signIn(context, controller)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.login, size: 14),
                    if (!iconOnly) ...[
                      const SizedBox(width: 4),
                      Flexible(
                        child: TomText(
                          tomId: 'signIn.signInButton',
                          params: params,
                          key: const Key('tom-sign-in-label'),
                          style: style,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        final account = signedIn.account;
        final texts = TomTexts(scope);
        final who = texts.text(
          'signIn.whoText.label',
          params: {'host': signedIn.host, 'account': ?account},
        );
        return MenuAnchor(
          menuChildren: [
            Padding(
              key: const Key('tom-signed-in-popover'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row(
                      context,
                      texts.text('signIn.signedInToText.label'),
                      signedIn.host,
                    ),
                    if (account != null)
                      _row(
                        context,
                        texts.text('signIn.accountText.label'),
                        account,
                      ),
                    _row(
                      context,
                      texts.text('signIn.keptText.label'),
                      note ?? texts.text('signIn.keptInSettingsText.label'),
                    ),
                  ],
                ),
              ),
            ),
            TomMenuItemButton(
              key: const Key('tom-sign-in-replace'),
              tomId: 'signIn.replaceMenuItem',
              leadingIcon: const Icon(Icons.edit_outlined, size: 16),
              onPressed: () =>
                  scope.runInScope(() => signIn(context, controller)),
            ),
            TomMenuItemButton(
              key: const Key('tom-sign-out'),
              tomId: 'signIn.signOutMenuItem',
              leadingIcon: const Icon(Icons.logout, size: 16),
              onPressed: controller.signOut,
            ),
          ],
          // Runs later, outside the scope: it re-enters it.
          builder: (context, menu, _) => scope.runInScope(
            () => TomInkWell(
              key: const Key('tom-signed-in'),
              tomId: 'signIn.signedInButton',
              onTap: () => menu.isOpen ? menu.close() : menu.open(),
              child: TomTooltip(
                tomId: 'signIn.signedInButton',
                params: {'who': who, 'note': ?note},
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.account_circle_outlined, size: 14),
                      if (!iconOnly) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          child: TomText(
                            tomId: 'signIn.signedInButton',
                            params: {'who': who},
                            key: const Key('tom-signed-in-label'),
                            style: style,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  /// One line of the popover: [label] (its own text, with its colon) and
  /// [value].
  static Widget _row(BuildContext context, String label, String value) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: label, style: theme.labelMedium),
            const TextSpan(text: ' '),
            TextSpan(text: value, style: theme.bodySmall),
          ],
        ),
      ),
    );
  }
}
