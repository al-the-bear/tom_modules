/// The key fields every dialog asking for a container key shares.
///
/// Creating an encrypted container, opening one and converting to one all ask
/// the same thing the same way: a passphrase, a key file, or both, and
/// whether to remember it for this file. One widget, so a key file can be
/// chosen wherever a passphrase can be typed, and "remember" means the same
/// per-file key everywhere.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

/// What a key prompt or a key step collected.
class TomKeyRequest {
  final TomKeyMaterial material;

  /// The "remember for this file" checkbox — keep it as this file's key.
  final bool remember;

  const TomKeyRequest({required this.material, required this.remember});
}

/// A key file the host read for a key dialog.
class TomKeyFile {
  /// Where it lives (a storage locator, a path on the desktop). A remembered
  /// key stores this, not the bytes, and reads it again next session.
  final String locator;

  final Uint8List bytes;

  const TomKeyFile({required this.locator, required this.bytes});

  /// The file's own name, for the field that shows it.
  String get name {
    final cut = locator.lastIndexOf(RegExp(r'[/\\]'));
    return cut < 0 ? locator : locator.substring(cut + 1);
  }
}

/// The host's file picker for a key file.
///
/// Implemented by an application that can reach a local file — through the
/// platform's file dialog on the desktop. Without a picker the key-file row
/// is not shown.
abstract interface class TomKeyFilePicker {
  /// The chosen key file, read, or null when the user chose none.
  Future<TomKeyFile?> pickKeyFile(BuildContext context);
}

/// The state behind [TomKeyFields] and [TomKeyStep].
///
/// A controller rather than widget state, because the dialog that hosts the
/// fields owns the confirm button: it has to know whether the key is complete
/// ([ready]) and read it ([request]) when it is pressed.
class TomKeyStepController extends ChangeNotifier {
  /// Whether the default key can be chosen. A key step offers it and
  /// preselects it when there is one; the key prompt never does — it is shown
  /// because the default key did not open the file.
  final bool hasDefaultKey;

  late bool _useDefault = hasDefaultKey;
  final TextEditingController passphrase = TextEditingController();
  TomKeyFile? _keyFile;
  bool _remember = true;

  TomKeyStepController({this.hasDefaultKey = false}) {
    passphrase.addListener(notifyListeners);
  }

  bool get useDefault => _useDefault;
  set useDefault(bool value) {
    if (value && !hasDefaultKey) return;
    _useDefault = value;
    notifyListeners();
  }

  TomKeyFile? get keyFile => _keyFile;
  set keyFile(TomKeyFile? value) {
    _keyFile = value;
    notifyListeners();
  }

  bool get remember => _remember;
  set remember(bool value) {
    _remember = value;
    notifyListeners();
  }

  /// Whether [repeat] is what was typed as the passphrase — the check a
  /// dialog that asks for it twice makes. Answered here, against the typed
  /// text, so no surface has to read the material's secret to ask it. An empty
  /// passphrase matches anything: there is nothing to repeat.
  bool repeatMatches(String repeat) =>
      passphrase.text.isEmpty || passphrase.text == repeat;

  /// The key typed and chosen, whether or not it is complete.
  TomKeyMaterial get material => TomKeyMaterial(
    passphrase: passphrase.text.isEmpty ? null : passphrase.text,
    keyFileBytes: _keyFile?.bytes,
    keyFileLocator: _keyFile?.locator,
  );

  /// Whether the dialog may go on: the default key, or material that opens
  /// something — a passphrase, a key file, or both.
  bool get ready => _useDefault || material.isResolvable;

  /// The file's own key, or null for the default key.
  TomKeyRequest? get request => _useDefault
      ? null
      : TomKeyRequest(material: material, remember: _remember);

  @override
  void dispose() {
    passphrase.dispose();
    super.dispose();
  }
}

/// A key of this file's own: passphrase, key file, remember.
///
/// Widget keys are `<keyPrefix>-passphrase`, `<keyPrefix>-keyfile` (choose),
/// `<keyPrefix>-keyfile-name`, `<keyPrefix>-keyfile-clear` and
/// `<keyPrefix>-remember`.
class TomKeyFields extends TomStatefulWidget {
  final TomKeyStepController controller;
  final String keyPrefix;

  /// The host's picker; the key-file row is shown only with one.
  final TomKeyFilePicker? keyFiles;

  /// Runs the host's picker. A dialog's own context sits above whatever the
  /// application installed below its root, so the picker is handed the
  /// context the dialog was opened from.
  final BuildContext? pickerContext;

  /// Whether the "Remember for this file" row is shown. A settings editor
  /// leaves it out: what it sets is kept by definition, so the question would
  /// have one answer.
  final bool offersRemember;

  final bool autofocus;
  final VoidCallback? onSubmitted;

  TomKeyFields({
    super.key,
    required this.controller,
    required this.keyPrefix,
    this.keyFiles,
    this.pickerContext,
    this.offersRemember = true,
    this.autofocus = false,
    this.onSubmitted,
  });

  @override
  State<TomKeyFields> createState() => _TomKeyFieldsState();
}

class _TomKeyFieldsState extends TomState<TomKeyFields> {
  bool _obscure = true;

  Future<void> _chooseKeyFile() async {
    final picker = widget.keyFiles;
    if (picker == null) return;
    final pickerContext = widget.pickerContext ?? context;
    final file = await picker.pickKeyFile(pickerContext);
    if (file == null || !mounted) return;
    widget.controller.keyFile = file;
  }

  @override
  Widget buildContent(BuildContext context) {
    final prefix = widget.keyPrefix;
    final small = Theme.of(context).textTheme.bodySmall;
    // The builder runs later, outside the construction scope; it re-enters
    // it, so the fields read their texts where the widget was made.
    final scope = TomScope.current;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => scope.runInScope(() {
        final keyFile = widget.controller.keyFile;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TomTextField(
              key: Key('$prefix-passphrase'),
              tomId: 'fields.passphraseField',
              controller: widget.controller.passphrase,
              obscureText: _obscure,
              autofocus: widget.autofocus,
              decoration: InputDecoration(
                suffixIcon: _obscure
                    ? TomIconButton(
                        tomId: 'fields.showPassphraseIconButton',
                        icon: const Icon(Icons.visibility),
                        onPressed: () => setState(() => _obscure = false),
                      )
                    : TomIconButton(
                        tomId: 'fields.hidePassphraseIconButton',
                        icon: const Icon(Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = true),
                      ),
              ),
              onSubmitted: (_) => widget.onSubmitted?.call(),
            ),
            if (widget.keyFiles != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    TomText(
                      tomId: 'fields.keyFileText',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      // The file's own name, as the user chose it, else the
                      // package's word for none.
                      child: keyFile == null
                          ? TomText(
                              key: Key('$prefix-keyfile-name'),
                              tomId: 'fields.noKeyFileText',
                              style: small,
                              overflow: TextOverflow.ellipsis,
                            )
                          : Text(
                              keyFile.name,
                              key: Key('$prefix-keyfile-name'),
                              style: small,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                    if (keyFile != null)
                      TomIconButton(
                        key: Key('$prefix-keyfile-clear'),
                        tomId: 'fields.clearKeyFileIconButton',
                        icon: const Icon(Icons.close),
                        onPressed: () => widget.controller.keyFile = null,
                      ),
                    TomTextButton(
                      key: Key('$prefix-keyfile'),
                      tomId: 'fields.chooseKeyFileButton',
                      onPressed: _chooseKeyFile,
                    ),
                  ],
                ),
              ),
            if (widget.offersRemember)
              TomCheckboxListTile(
                key: Key('$prefix-remember'),
                tomId: 'fields.rememberCheckbox',
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: widget.controller.remember,
                onChanged: (v) => widget.controller.remember = v ?? false,
              ),
          ],
        );
      }),
    );
  }
}

/// The key step of creating or converting an encrypted container: the
/// default key, or a key for this file only ([TomKeyFields]).
///
/// Widget keys are `<keyPrefix>-key-default` and `<keyPrefix>-key-own`, plus
/// those of [TomKeyFields].
class TomKeyStep extends TomStatelessWidget {
  final TomKeyStepController controller;
  final String keyPrefix;
  final TomKeyFilePicker? keyFiles;
  final BuildContext? pickerContext;

  /// What the default key is called — "My default document key"; null: the
  /// package's own words (`step.defaultKeyTile`).
  final String? defaultKeyLabel;

  /// What is said when there is no default key; null: the package's own
  /// words (`step.noDefaultKeyText`).
  final String? noDefaultKeyLabel;

  TomKeyStep({
    super.key,
    required this.controller,
    required this.keyPrefix,
    this.keyFiles,
    this.pickerContext,
    this.defaultKeyLabel,
    this.noDefaultKeyLabel,
  });

  @override
  Widget buildContent(BuildContext context) {
    final scope = TomScope.current;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => scope.runInScope(
        () => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            TomText(
              tomId: 'step.keyText',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            // Each choice is a tile of its own, graded by its id (a radio as its
            // leading widget, the selection the group's): a host can withhold
            // the default key or a key of the file's own.
            RadioGroup<bool>(
              groupValue: controller.useDefault,
              onChanged: (v) => controller.useDefault = v!,
              child: Column(
                children: [
                  TomListTile(
                    key: Key('$keyPrefix-key-default'),
                    tomId: 'step.defaultKeyTile',
                    titleText: defaultKeyLabel,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    enabled: controller.hasDefaultKey,
                    leading: Radio<bool>(
                      value: true,
                      enabled: controller.hasDefaultKey,
                    ),
                    onTap: () => controller.useDefault = true,
                    subtitle: controller.hasDefaultKey
                        ? null
                        : noDefaultKeyLabel != null
                        ? Text(noDefaultKeyLabel!)
                        : TomText(tomId: 'step.noDefaultKeyText'),
                  ),
                  TomListTile(
                    key: Key('$keyPrefix-key-own'),
                    tomId: 'step.ownKeyTile',
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Radio<bool>(value: false),
                    onTap: () => controller.useDefault = false,
                  ),
                ],
              ),
            ),
            if (!controller.useDefault)
              TomKeyFields(
                controller: controller,
                keyPrefix: keyPrefix,
                keyFiles: keyFiles,
                pickerContext: pickerContext,
              ),
          ],
        ),
      ),
    );
  }
}
