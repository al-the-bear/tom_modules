/// The access-token half of a storage command: ask for a token when the
/// backend has none, or when it refused the one it had.
///
/// The key prompt's twin. A command that reaches a remote meets
/// [TomTokenRequiredException] when no token is held for the host and
/// [TomTokenRejectedException] when the service refused the one held. Both
/// have the same answer — ask, keep the answer, try again — because a failure
/// report would only tell the user that something they cannot fix from the
/// report went wrong. The same dialog sets or replaces a token from a
/// settings section ([showTomTokenDialog]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'token_keeper.dart';

/// Runs [action], asking for a token and retrying while the backend needs one.
///
/// Null when the user declined the prompt.
/// [keeper] is where an answer is kept; without one there is nowhere to keep
/// a token, so the backend's refusal is passed on rather than asked about.
Future<T?> withTomTokenFlow<T>(
  BuildContext context, {
  required TomTokenKeeper? keeper,
  required Future<T> Function() action,
}) async {
  while (true) {
    final String host;
    final bool rejected;
    try {
      return await action();
    } on TomTokenRequiredException catch (e) {
      if (keeper == null) rethrow;
      host = e.host;
      rejected = false;
    } on TomTokenRejectedException catch (e) {
      if (keeper == null) rethrow;
      host = e.host;
      rejected = true;
    }
    if (!context.mounted) return null;
    final token = await showTomTokenDialog(
      context,
      host: host,
      rejected: rejected,
    );
    if (token == null) return null;
    await keeper.storeToken(token);
  }
}

/// Asks for an access token, answering it or null when the user cancelled.
///
/// [host] names the service the token is for; null asks for the host too —
/// a settings section's "Add a token". The field is empty whatever is held
/// already: a replacement never shows the token it replaces.
///
/// The dialog reads its texts under the scope it is shown from (the
/// workspace guideline `i18n.md`): the scope the application mounts the
/// package under.
Future<TomToken?> showTomTokenDialog(
  BuildContext context, {
  String? host,
  bool rejected = false,
}) {
  final scope = TomScope.current;
  return showDialog<TomToken>(
    context: context,
    builder: (context) =>
        scope.runInScope(() => _TokenPrompt(host: host, rejected: rejected)),
  );
}

class _TokenPrompt extends TomStatefulWidget {
  _TokenPrompt({required this.host, required this.rejected});

  final String? host;
  final bool rejected;

  @override
  State<_TokenPrompt> createState() => _TokenPromptState();
}

class _TokenPromptState extends TomState<_TokenPrompt> {
  final _secret = TextEditingController();
  final _account = TextEditingController();
  final _host = TextEditingController();

  @override
  void dispose() {
    _secret.dispose();
    _account.dispose();
    _host.dispose();
    super.dispose();
  }

  void _submit() {
    final secret = _secret.text.trim();
    final host = widget.host ?? _host.text.trim();
    if (secret.isEmpty || host.isEmpty) return;
    final account = _account.text.trim();
    Navigator.pop(
      context,
      TomToken(
        host: host,
        secret: secret,
        account: account.isEmpty ? null : account,
      ),
    );
  }

  @override
  Widget buildContent(BuildContext context) {
    final host = widget.host;
    final params = {'host': ?host};
    final content = SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          host == null
              ? TomText(tomId: 'token.addExplanationText')
              : widget.rejected
              ? TomText(tomId: 'token.rejectedExplanationText', params: params)
              : TomText(tomId: 'token.explanationText', params: params),
          const SizedBox(height: 12),
          if (host == null)
            TomTextField(
              key: const Key('tom-token-host'),
              tomId: 'token.hostField',
              controller: _host,
              autofocus: true,
              onSubmitted: (_) => _submit(),
            ),
          TomTextField(
            key: const Key('tom-token-secret'),
            tomId: 'token.tokenField',
            controller: _secret,
            autofocus: host != null,
            obscureText: true,
            onSubmitted: (_) => _submit(),
          ),
          TomTextField(
            key: const Key('tom-token-account'),
            tomId: 'token.accountField',
            controller: _account,
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
    final actions = [
      TomTextButton(
        key: const Key('tom-token-cancel'),
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomFilledButton(
        key: const Key('tom-token-confirm'),
        tomId: 'token.useTokenButton',
        onPressed: _submit,
      ),
    ];
    // The explanation, the field and the buttons are taller than a phone in
    // landscape; the dialog scrolls rather than overflows. One dialog per
    // title, so each title is an element of its own.
    return host == null
        ? TomAlertDialog(
            key: const Key('tom-token-prompt'),
            tomId: 'token.addTokenDialog',
            scrollable: true,
            content: content,
            actions: actions,
          )
        : widget.rejected
        ? TomAlertDialog(
            key: const Key('tom-token-prompt'),
            tomId: 'token.rejectedTokenDialog',
            params: params,
            scrollable: true,
            content: content,
            actions: actions,
          )
        : TomAlertDialog(
            key: const Key('tom-token-prompt'),
            tomId: 'token.tokenDialog',
            params: params,
            scrollable: true,
            content: content,
            actions: actions,
          );
  }
}
