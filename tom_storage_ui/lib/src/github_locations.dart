/// The GitHub tier: naming a `github:` locator, a place on GitHub, and the
/// repository folder a file there registers as a location.
///
/// The validation is the locator parser itself, so a dialog accepts exactly
/// what the backend accepts.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'file_kind.dart';

/// Asks for a `github:owner/repo[@branch]/path` locator; null when
/// cancelled.
///
/// [title] replaces the dialog's own title — what the step is for ("Open",
/// "Save as") is the caller's. [kinds] are the kinds of file offered; the
/// field's example ends in the first one's extension. [note] is the host's
/// one line about what it can carry there. Texts are read under the scope
/// this is called in.
Future<String?> showTomGitHubLocatorDialog(
  BuildContext context, {
  String? title,
  required String initial,
  List<TomStorageFileKind> kinds = const [],
  String? note,
}) {
  final scope = TomScope.current;
  return TomDialogs.showDialog<String>(
    context: context,
    builder: (_) => scope.runInScope(
      () => TomGitHubLocatorDialog(
        title: title,
        initial: initial,
        note: note,
        extension: kinds.isEmpty ? '' : kinds.first.extension,
        problem: (value) {
          try {
            TomGitHubLocator.parse(value);
          } on FormatException catch (e) {
            return e.message;
          }
          return null;
        },
      ),
    ),
  );
}

/// Asks for a **place** on GitHub — `github:owner/repo[@branch][/folder]`,
/// no file — for a host's Add of a location; null when cancelled.
///
/// The same dialog as [showTomGitHubLocatorDialog] with the grammar of
/// [tomGitHubPlaceLocation] behind it, and one refusal of its own: text
/// ending in one of [kinds]' extensions names a file, which is the one thing
/// a location is not — the folder it sits in is.
Future<TomStorageLocation?> showTomGitHubPlaceDialog(
  BuildContext context, {
  String? title,
  List<TomStorageFileKind> kinds = const [],
  String? note,
}) async {
  final scope = TomScope.current;
  final texts = TomTexts(scope);
  final value = await TomDialogs.showDialog<String>(
    context: context,
    builder: (_) => scope.runInScope(
      () => TomGitHubLocatorDialog(
        title: title,
        initial: 'github:',
        note: note,
        place: true,
        problem: (value) {
          if (tomGitHubPlaceLocation(value) == null) {
            return texts.text('github.placeErrorText.label');
          }
          if (TomStorageFileKind.of(kinds, value) != null) {
            return texts.text('github.namesFileErrorText.label');
          }
          return null;
        },
      ),
    ),
  );
  return value == null ? null : tomGitHubPlaceLocation(value);
}

/// The location a place `github:owner/repo[@branch][/folder]` registers, on
/// the terms [tomGitHubFolderLocation] registers a file's folder: the
/// locator without the branch, named `owner/repo[/folder]`. Null when the
/// text names no place — no owner, no repository, an empty segment.
///
/// A branch is accepted and dropped, as it is for a file's folder: a
/// location names a place, and the branch is the storage backend's business.
TomStorageLocation? tomGitHubPlaceLocation(String place) {
  var text = place.trim();
  if (!text.startsWith(TomGitHubLocator.scheme)) return null;
  text = text.substring(TomGitHubLocator.scheme.length);
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  final segments = text.split('/');
  if (segments.length < 2 || segments.any((s) => s.isEmpty)) return null;
  final owner = segments[0];
  final repoAndBranch = segments[1];
  final at = repoAndBranch.indexOf('@');
  final repo = at < 0 ? repoAndBranch : repoAndBranch.substring(0, at);
  if (repo.isEmpty || (at >= 0 && at == repoAndBranch.length - 1)) {
    return null;
  }
  final folder = segments.sublist(2).join('/');
  final repository = '$owner/$repo';
  return TomStorageLocation(
    displayName: folder.isEmpty ? repository : '$repository/$folder',
    locator: 'github:$repository${folder.isEmpty ? '' : '/$folder'}',
  );
}

/// The location [locator]'s file registers: the folder it sits in inside its
/// repository, or the repository itself for a file at its root. Null for a
/// locator that does not parse.
TomStorageLocation? tomGitHubFolderLocation(String locator) {
  final TomGitHubLocator parsed;
  try {
    parsed = TomGitHubLocator.parse(locator);
  } on FormatException {
    return null;
  }
  final segments = parsed.path.split('/');
  final folder = segments.length <= 1
      ? ''
      : segments.sublist(0, segments.length - 1).join('/');
  final repo = '${parsed.owner}/${parsed.repo}';
  return TomStorageLocation(
    displayName: folder.isEmpty ? repo : '$repo/$folder',
    locator: 'github:$repo${folder.isEmpty ? '' : '/$folder'}',
  );
}

/// The dialog of [showTomGitHubLocatorDialog] and [showTomGitHubPlaceDialog].
class TomGitHubLocatorDialog extends TomStatefulWidget {
  final String? title;
  final String initial;
  final String? note;

  /// The extension the field's example ends in.
  final String extension;

  /// Whether a place is asked for rather than a file.
  final bool place;

  /// Why the text is refused, or null to accept it.
  final String? Function(String value) problem;

  TomGitHubLocatorDialog({
    super.key,
    this.title,
    required this.initial,
    required this.problem,
    this.note,
    this.extension = '',
    this.place = false,
  });

  @override
  State<TomGitHubLocatorDialog> createState() => _TomGitHubLocatorDialogState();
}

class _TomGitHubLocatorDialogState extends TomState<TomGitHubLocatorDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    final problem = widget.problem(value);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, value);
  }

  Widget _field() {
    final decoration = InputDecoration(errorText: _error);
    return widget.place
        ? TomTextField(
            key: const Key('tom-storage-github-locator'),
            tomId: 'github.placeField',
            controller: _controller,
            autofocus: true,
            decoration: decoration,
            onSubmitted: (_) => _submit(),
          )
        : TomTextField(
            key: const Key('tom-storage-github-locator'),
            tomId: 'github.locatorField',
            params: {'extension': widget.extension},
            controller: _controller,
            autofocus: true,
            decoration: decoration,
            onSubmitted: (_) => _submit(),
          );
  }

  @override
  Widget buildContent(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(),
        if (widget.note != null) ...[
          const SizedBox(height: 8),
          Text(widget.note!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
    final actions = [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomFilledButton(
        key: const Key('tom-storage-github-locator-confirm'),
        tomId: 'common.okButton',
        onPressed: _submit,
      ),
    ];
    // A phone in landscape is shorter than the field and its note; the
    // dialog scrolls rather than overflows.
    return widget.place
        ? TomAlertDialog(
            key: const Key('tom-storage-github-locator-dialog'),
            tomId: 'github.placeDialog',
            titleText: widget.title,
            scrollable: true,
            content: content,
            actions: actions,
          )
        : TomAlertDialog(
            key: const Key('tom-storage-github-locator-dialog'),
            tomId: 'github.locatorDialog',
            titleText: widget.title,
            scrollable: true,
            content: content,
            actions: actions,
          );
  }
}
