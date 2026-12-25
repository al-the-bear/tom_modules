/// The git tier: naming a `git:` locator, a place in a git repository, and
/// the folder a file there registers as a location.
///
/// A git locator is `git:<repository>[#<branch>]::<path>`, which nobody
/// should have to type: the dialog asks for its three parts and builds it,
/// and the validation is the locator parser itself, so the dialog accepts
/// exactly what the backend accepts.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'file_kind.dart';

/// What [showTomGitLocatorDialog] asks for: a file, or a place.
enum TomGitLocatorKind {
  /// A file — the path must name one.
  file,

  /// A place: the repository, or a folder in it.
  place,
}

/// A `git:` locator cut where it divides: the repository and branch before
/// `::` (`git:<url>[#<branch>]`), the path inside it after. Null for any
/// other locator.
///
/// The cut is at `::` because the repository is a URL — `/` is everywhere in
/// it — so a rule that reads a folder by the last `/` lands inside the URL
/// for a file at the repository root. `::` never occurs in a URL.
({String repository, String path})? tomGitLocatorParts(String locator) {
  if (!locator.startsWith(TomGitLocator.scheme)) return null;
  final split = locator.lastIndexOf('::');
  if (split < 0) return null;
  return (
    repository: locator.substring(0, split),
    path: locator.substring(split + 2),
  );
}

/// A repository as a person names it: `host/path` for a server's, the
/// folder's own name for one on this device.
String tomGitRepositoryName(Uri repository) {
  final segments = [
    for (final s in repository.pathSegments)
      if (s.isNotEmpty) s,
  ];
  if (repository.isScheme('file')) {
    return segments.isEmpty ? repository.toString() : segments.last;
  }
  return [repository.host, ...segments].join('/');
}

/// [name] inside the `git:` place [place] names: `git:<repository>::<folder>`
/// and a name become `git:<repository>::<folder>/<name>`.
String tomGitJoin(String place, String name) {
  final parts = tomGitLocatorParts(place);
  if (parts == null) return '$place/$name';
  final folder = _trimmed(parts.path);
  return '${parts.repository}::${folder.isEmpty ? name : '$folder/$name'}';
}

/// Asks for a file in a git repository and answers its `git:` locator; null
/// when cancelled.
///
/// [initial] fills the fields: a `git:` locator, complete or a prefix of one
/// (`git:<repository>[#<branch>]::[folder/]`). With [fixedRepository] the
/// repository is shown and not edited — a folder the host's directory dialog
/// already chose. A [TomGitLocatorKind.file] must end in one of [kinds]'
/// extensions. [remoteProblem] lets a host refuse a repository it cannot
/// reach (a browser and `github.com`); [note] is the host's one line about
/// what it can carry there. [title] replaces the dialog's own. Texts are
/// read under the scope this is called in.
Future<String?> showTomGitLocatorDialog(
  BuildContext context, {
  String? title,
  String initial = '',
  bool fixedRepository = false,
  TomGitLocatorKind kind = TomGitLocatorKind.file,
  List<TomStorageFileKind> kinds = const [],
  String? Function(Uri repository)? remoteProblem,
  String? note,
}) {
  final scope = TomScope.current;
  return TomDialogs.showDialog<String>(
    context: context,
    builder: (_) => scope.runInScope(
      () => TomGitLocatorDialog(
        title: title,
        initial: initial,
        fixedRepository: fixedRepository,
        kind: kind,
        kinds: kinds,
        remoteProblem: remoteProblem,
        note: note,
      ),
    ),
  );
}

/// Asks for a **place** in a git repository — the repository, or a folder in
/// it — for a host's Add of a location; null when cancelled.
Future<TomStorageLocation?> showTomGitPlaceDialog(
  BuildContext context, {
  String? title,
  String initial = '',
  bool fixedRepository = false,
  List<TomStorageFileKind> kinds = const [],
  String? Function(Uri repository)? remoteProblem,
  String? note,
}) async {
  final locator = await showTomGitLocatorDialog(
    context,
    title: title,
    initial: initial,
    fixedRepository: fixedRepository,
    kind: TomGitLocatorKind.place,
    kinds: kinds,
    remoteProblem: remoteProblem,
    note: note,
  );
  return locator == null ? null : tomGitPlaceLocation(locator);
}

/// The location the place [locator] names — a repository, or a folder in
/// one — named the way a person says it: the repository's host and path (a
/// server's) or folder name (one on this device), then the branch and the
/// folder. Null when [locator] is not a git locator.
///
/// The branch is **kept**, unlike a GitHub location's: in a repository on
/// this device the branch `HEAD` names is the one checked out, which is read
/// and never written, so the branch a person chose to save to is part of
/// where their files are.
TomStorageLocation? tomGitPlaceLocation(String locator) {
  final TomGitLocator parsed;
  try {
    parsed = TomGitLocator.parse(locator);
  } on FormatException {
    return null;
  }
  final folder = _trimmed(parsed.path);
  final place = TomGitLocator(
    remote: parsed.remote,
    branch: parsed.branch,
    path: folder,
  );
  final name = [
    tomGitRepositoryName(parsed.remote),
    if (parsed.branch != null) '(${parsed.branch})',
  ].join(' ');
  return TomStorageLocation(
    displayName: folder.isEmpty ? name : '$name/$folder',
    locator: place.toString(),
  );
}

/// The location [locator]'s file registers: the folder it sits in inside its
/// repository, on its branch. Null for a locator that does not parse.
TomStorageLocation? tomGitFolderLocation(String locator) {
  final parts = tomGitLocatorParts(locator);
  if (parts == null) return null;
  final cut = parts.path.lastIndexOf('/');
  return tomGitPlaceLocation(
    '${parts.repository}::${cut < 0 ? '' : parts.path.substring(0, cut)}',
  );
}

String _trimmed(String path) {
  var text = path;
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  while (text.startsWith('/')) {
    text = text.substring(1);
  }
  return text;
}

/// The three parts of [initial], as far as it has them.
({String repository, String branch, String path}) _partsOf(String initial) {
  final parts = tomGitLocatorParts(initial);
  final text =
      parts?.repository ??
      (initial.startsWith(TomGitLocator.scheme) ? initial : '');
  var repository = text.startsWith(TomGitLocator.scheme)
      ? text.substring(TomGitLocator.scheme.length)
      : text;
  var branch = '';
  final hash = repository.indexOf('#');
  if (hash >= 0) {
    branch = repository.substring(hash + 1);
    repository = repository.substring(0, hash);
  }
  return (repository: repository, branch: branch, path: parts?.path ?? '');
}

/// The dialog of [showTomGitLocatorDialog] and [showTomGitPlaceDialog].
class TomGitLocatorDialog extends TomStatefulWidget {
  final String? title;
  final String initial;
  final bool fixedRepository;
  final TomGitLocatorKind kind;
  final List<TomStorageFileKind> kinds;
  final String? Function(Uri repository)? remoteProblem;
  final String? note;

  TomGitLocatorDialog({
    super.key,
    this.title,
    required this.initial,
    this.fixedRepository = false,
    this.kind = TomGitLocatorKind.file,
    this.kinds = const [],
    this.remoteProblem,
    this.note,
  });

  @override
  State<TomGitLocatorDialog> createState() => _TomGitLocatorDialogState();
}

class _TomGitLocatorDialogState extends TomState<TomGitLocatorDialog> {
  late final TomTexts _texts = TomTexts(widget.constructionScope);
  late final ({String repository, String branch, String path}) _initial =
      _partsOf(widget.initial);
  late final TextEditingController _repository = TextEditingController(
    text: _initial.repository,
  );
  late final TextEditingController _branch = TextEditingController(
    text: _initial.branch,
  );
  late final TextEditingController _path = TextEditingController(
    text: _initial.path,
  );
  String? _repositoryError;
  String? _pathError;

  bool get _local =>
      Uri.tryParse(_repository.text.trim())?.isScheme('file') ?? false;

  @override
  void dispose() {
    _repository.dispose();
    _branch.dispose();
    _path.dispose();
    super.dispose();
  }

  void _submit() {
    final repository = _repository.text.trim();
    final branch = _branch.text.trim();
    final path = _trimmed(_path.text.trim());
    final locator =
        '${TomGitLocator.scheme}$repository'
        '${branch.isEmpty ? '' : '#$branch'}::$path';
    String? repositoryError;
    String? pathError;
    try {
      final parsed = TomGitLocator.parse(locator);
      repositoryError = widget.remoteProblem?.call(parsed.remote);
    } on FormatException catch (e) {
      repositoryError = e.message;
    }
    if (repositoryError == null) {
      pathError = switch (widget.kind) {
        TomGitLocatorKind.file => _fileProblem(path),
        TomGitLocatorKind.place =>
          _namesFile(path) ? _texts.text('git.namesFileErrorText.label') : null,
      };
    }
    if (repositoryError != null || pathError != null) {
      setState(() {
        _repositoryError = repositoryError;
        _pathError = pathError;
      });
      return;
    }
    Navigator.pop(context, locator);
  }

  String? _fileProblem(String path) {
    if (path.isEmpty) return _texts.text('git.nameFileErrorText.label');
    if (widget.kinds.isNotEmpty && !_namesFile(path)) {
      return _texts.text(
        'git.kindErrorText.label',
        params: {
          'extensions': [for (final k in widget.kinds) k.extension].join(', '),
        },
      );
    }
    return null;
  }

  bool _namesFile(String path) =>
      path.isNotEmpty && TomStorageFileKind.of(widget.kinds, path) != null;

  Widget _branchField() => _local
      ? TomTextField(
          key: const Key('tom-storage-git-branch'),
          tomId: 'git.localBranchField',
          controller: _branch,
        )
      : TomTextField(
          key: const Key('tom-storage-git-branch'),
          tomId: 'git.branchField',
          controller: _branch,
        );

  Widget _pathField() {
    final decoration = InputDecoration(errorText: _pathError);
    return switch (widget.kind) {
      TomGitLocatorKind.file => TomTextField(
        key: const Key('tom-storage-git-path'),
        tomId: 'git.fileField',
        params: {
          'extension': widget.kinds.isEmpty ? '' : widget.kinds.first.extension,
        },
        controller: _path,
        autofocus: widget.fixedRepository,
        decoration: decoration,
        onSubmitted: (_) => _submit(),
      ),
      TomGitLocatorKind.place => TomTextField(
        key: const Key('tom-storage-git-path'),
        tomId: 'git.folderField',
        controller: _path,
        autofocus: widget.fixedRepository,
        decoration: decoration,
        onSubmitted: (_) => _submit(),
      ),
    };
  }

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TomTextField(
          key: const Key('tom-storage-git-repository'),
          tomId: 'git.repositoryField',
          controller: _repository,
          readOnly: widget.fixedRepository,
          autofocus: !widget.fixedRepository,
          decoration: InputDecoration(errorText: _repositoryError),
          onChanged: (_) => setState(() {}),
        ),
        _branchField(),
        _pathField(),
        if (_local) ...[
          const SizedBox(height: 8),
          TomText(
            key: const Key('tom-storage-git-local-note'),
            tomId: 'git.localNoteText',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (widget.note != null) ...[
          const SizedBox(height: 8),
          Text(widget.note!, style: theme.textTheme.bodySmall),
        ],
      ],
    );
    final actions = [
      TomTextButton(
        tomId: 'common.cancelButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomFilledButton(
        key: const Key('tom-storage-git-locator-confirm'),
        tomId: 'common.okButton',
        onPressed: _submit,
      ),
    ];
    return switch (widget.kind) {
      TomGitLocatorKind.file => TomAlertDialog(
        key: const Key('tom-storage-git-locator-dialog'),
        tomId: 'git.locatorDialog',
        titleText: widget.title,
        scrollable: true,
        content: content,
        actions: actions,
      ),
      TomGitLocatorKind.place => TomAlertDialog(
        key: const Key('tom-storage-git-locator-dialog'),
        tomId: 'git.placeDialog',
        titleText: widget.title,
        scrollable: true,
        content: content,
        actions: actions,
      ),
    };
  }
}
