import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_storage_ui/tom_storage_ui.dart';

/// A plain-text file: the kind a note-taking application offers.
const text = TomStorageFileKind(
  id: 'text',
  extension: '.txt',
  label: 'Plain text (.txt)',
  description: 'Text without formatting.',
  contentType: 'text/plain',
);

/// A Markdown file, the second kind of the same application.
const markdown = TomStorageFileKind(
  id: 'markdown',
  extension: '.md',
  label: 'Markdown (.md)',
  contentType: 'text/markdown',
);

const kinds = [text, markdown];

const url = 'https://git.example.org/team/notes.git';

/// Pumps a button that runs [run] under the module's scope and keeps what
/// it answers.
Future<Future<T?>> launch<T>(
  WidgetTester tester,
  Future<T?> Function(BuildContext context) run,
) async {
  late Future<T?> answer;
  await tester.pumpWidget(
    MaterialApp(
      // A fresh app per launch: a dialog an earlier launch left open goes
      // with the tree it was shown over.
      key: UniqueKey(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                answer = runInScopePath('tom_storage_ui', () => run(context)),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return answer;
}

TextField field(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)),
);

Future<void> fillGit(
  WidgetTester tester, {
  String? repository,
  String? branch,
  String? path,
}) async {
  if (repository != null) {
    await tester.enterText(
      find.byKey(const Key('tom-storage-git-repository')),
      repository,
    );
  }
  if (branch != null) {
    await tester.enterText(
      find.byKey(const Key('tom-storage-git-branch')),
      branch,
    );
  }
  if (path != null) {
    await tester.enterText(find.byKey(const Key('tom-storage-git-path')), path);
  }
  await tester.tap(find.byKey(const Key('tom-storage-git-locator-confirm')));
  await tester.pumpAndSettle();
}

/// The failure report of a host: every error is final but an unreachable
/// backend.
TomStorageFailure failureOf(
  Object error, {
  required String locator,
  required TomStorageStep step,
}) => TomStorageFailure(
  notice: TomDiagnosticNotice(
    operation: 'file.failed',
    level: TomDiagnosticLevel.error,
    fields: {'error': error.runtimeType.toString(), 'step': step.name},
    message: 'It failed: ${error.runtimeType}',
  ),
  retryable: error is TomUnreachableException,
);

/// A token keeper over an in-memory source.
class Keeper implements TomTokenKeeper {
  Keeper(this.tokens);

  final TomInMemoryTokenSource tokens;

  @override
  bool get keepsBeyondSession => true;

  @override
  Future<List<TomTokenListing>> listTokens() async => tokens.listings;

  @override
  Future<bool> storeToken(TomToken token) async {
    tokens.put(token);
    return true;
  }

  @override
  Future<bool> revokeToken(String host) async {
    tokens.remove(host);
    return true;
  }
}

void main() {
  group('file kinds', () {
    test('a locator names the kind whose extension it ends in, the longest '
        'when several do, in any case', () {
      const bundle = TomStorageFileKind(
        id: 'bundle',
        extension: '.notes',
        label: 'Bundle',
        isDirectory: true,
      );
      const zip = TomStorageFileKind(
        id: 'zip',
        extension: '.notes.zip',
        label: 'Zip',
      );
      expect(TomStorageFileKind.of([bundle, zip], 'a/b.notes.zip'), zip);
      expect(TomStorageFileKind.of([bundle, zip], 'a/B.NOTES/'), bundle);
      expect(TomStorageFileKind.of(kinds, 'a/b.pdf'), isNull);
      expect(tomStorageNameOf('github:o/r/plans/q1.txt', kinds), 'q1');
      expect(tomStorageNameOf('/x/y.pdf', kinds), 'y.pdf');
      expect(tomStorageSlug(' Plans for Q1! '), 'Plans-for-Q1-');
      expect(tomStorageSlug(''), 'untitled');
    });
  });

  group('the location picker', () {
    const handbook = TomStorageLocation(
      displayName: 'Handbook',
      locator: 'github:acme/handbook',
    );

    testWidgets('a registered location answers its locator, "somewhere else" '
        'its tier, a forgotten one leaves the list', (tester) async {
      final forgotten = <String>[];
      var changed = 0;
      var answer = await launch<TomLocationPick>(
        tester,
        (context) => showTomLocationPicker(
          context,
          locations: const [handbook],
          onForget: (_, locator) async => false,
          tiers: TomStorageTier.values,
          onChanged: () => changed++,
        ),
      );
      expect(find.text('Locations'), findsOneWidget);
      expect(find.text('A git repository on a server…'), findsOneWidget);
      await tester.tap(find.text('Handbook'));
      await tester.pumpAndSettle();
      expect((await answer as TomPickedLocation).tier, TomStorageTier.gitHub);

      answer = await launch<TomLocationPick>(
        tester,
        (context) => showTomLocationPicker(
          context,
          locations: const [handbook],
          onForget: (_, locator) async {
            forgotten.add(locator);
            return true;
          },
          tiers: const [TomStorageTier.localFolder, TomStorageTier.gitHub],
          onChanged: () => changed++,
        ),
      );
      expect(find.text('A git repository on a server…'), findsNothing);
      await tester.tap(
        find.byKey(
          const Key('tom-storage-location-forget-github:acme/handbook'),
        ),
      );
      await tester.pumpAndSettle();
      expect(forgotten, ['github:acme/handbook']);
      expect(changed, 1);
      expect(find.text('Handbook'), findsNothing);
      expect(find.text('Where is it?'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('tom-storage-elsewhere-localFolder')),
      );
      await tester.pumpAndSettle();
      expect(
        (await answer as TomPickElsewhere).tier,
        TomStorageTier.localFolder,
      );
    });
  });

  group('the git dialog, with plain-text files', () {
    testWidgets('the three parts become one locator; a file must be named and '
        'be a kind offered; a place must not name a file', (tester) async {
      var answer = await launch<String>(
        tester,
        (context) => showTomGitLocatorDialog(context, kinds: kinds),
      );
      expect(find.text('Open from a git repository'), findsOneWidget);
      await fillGit(tester, repository: url, branch: 'drafts', path: '/q1.txt');
      expect(await answer, 'git:$url#drafts::q1.txt');

      answer = await launch<String>(
        tester,
        (context) => showTomGitLocatorDialog(context, kinds: kinds),
      );
      await fillGit(tester, repository: url, path: '');
      expect(
        field(tester, 'tom-storage-git-path').decoration!.errorText,
        'Name the file inside the repository.',
      );
      await fillGit(tester, path: 'q1.pdf');
      expect(
        field(tester, 'tom-storage-git-path').decoration!.errorText,
        'A file here ends in .txt, .md.',
      );
      await fillGit(tester, repository: 'ftp://x/y', path: 'q1.txt');
      expect(
        field(tester, 'tom-storage-git-repository').decoration!.errorText,
        contains('http(s)'),
      );

      final place = await launch<TomStorageLocation>(
        tester,
        (context) => showTomGitPlaceDialog(context, kinds: kinds),
      );
      expect(find.text('Add a git repository'), findsOneWidget);
      await fillGit(tester, repository: url, path: 'plans/q1.md');
      expect(
        field(tester, 'tom-storage-git-path').decoration!.errorText,
        contains('names a file'),
      );
      await fillGit(tester, path: 'plans');
      expect((await place)!.locator, 'git:$url::plans');
    });

    testWidgets('a host\'s refusal of a repository is shown beside it; a '
        'repository on this computer is fixed and carries its note', (
      tester,
    ) async {
      await launch<String>(
        tester,
        (context) => showTomGitLocatorDialog(
          context,
          kinds: kinds,
          remoteProblem: (uri) => 'not from here',
        ),
      );
      await fillGit(tester, repository: url, path: 'q1.txt');
      expect(
        field(tester, 'tom-storage-git-repository').decoration!.errorText,
        'not from here',
      );

      await launch<String>(
        tester,
        (context) => showTomGitLocatorDialog(
          context,
          title: 'New note',
          kinds: kinds,
          initial: 'git:file:///Users/me/notes/::',
          fixedRepository: true,
        ),
      );
      expect(find.text('New note'), findsOneWidget);
      expect(field(tester, 'tom-storage-git-repository').readOnly, isTrue);
      expect(find.byKey(const Key('tom-storage-git-local-note')), findsOne);
    });

    test('places and folders are named by host and path, keep the branch, '
        'and a name lands inside a picked folder', () {
      final server = tomGitPlaceLocation('git:$url#drafts::plans/');
      expect(server!.locator, 'git:$url#drafts::plans');
      expect(
        server.displayName,
        'git.example.org/team/notes.git (drafts)/plans',
      );
      expect(
        tomGitFolderLocation('git:$url::plans/q1.txt')!.locator,
        'git:$url::plans',
      );
      expect(tomGitJoin('git:$url::plans', 'q2.txt'), 'git:$url::plans/q2.txt');
      expect(tomGitJoin('git:$url::', 'q2.txt'), 'git:$url::q2.txt');
    });
  });

  group('the GitHub dialogs', () {
    testWidgets('a locator is checked by the backend\'s parser; a place may '
        'not name a file', (tester) async {
      final answer = await launch<String>(
        tester,
        (context) => showTomGitHubLocatorDialog(
          context,
          initial: 'github:',
          kinds: kinds,
        ),
      );
      expect(find.text('Open from GitHub'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('tom-storage-github-locator')),
        'github:acme/notes/q1.txt',
      );
      await tester.tap(
        find.byKey(const Key('tom-storage-github-locator-confirm')),
      );
      await tester.pumpAndSettle();
      expect(await answer, 'github:acme/notes/q1.txt');

      final place = await launch<TomStorageLocation>(
        tester,
        (context) => showTomGitHubPlaceDialog(context, kinds: kinds),
      );
      await tester.enterText(
        find.byKey(const Key('tom-storage-github-locator')),
        'github:acme/notes/q1.txt',
      );
      await tester.tap(
        find.byKey(const Key('tom-storage-github-locator-confirm')),
      );
      await tester.pumpAndSettle();
      expect(
        field(tester, 'tom-storage-github-locator').decoration!.errorText,
        contains('names a file'),
      );
      await tester.enterText(
        find.byKey(const Key('tom-storage-github-locator')),
        'github:acme/notes@main/plans',
      );
      await tester.tap(
        find.byKey(const Key('tom-storage-github-locator-confirm')),
      );
      await tester.pumpAndSettle();
      final location = await place;
      expect(location!.locator, 'github:acme/notes/plans');
      expect(location.displayName, 'acme/notes/plans');
    });
  });

  group('the location steps', () {
    test('each tier registers the folder its file is in', () {
      final steps = TomLocationSteps(
        tiers: TomStorageTier.values,
        kinds: kinds,
        local: TomLocalPickers(
          directory: ({initialDirectory}) async => null,
          containerFile: ({initialDirectory}) async => null,
          folderLocation: (folder) =>
              TomStorageLocation(displayName: folder, locator: folder),
          parentFolder: (path) => path.substring(0, path.lastIndexOf('/')),
        ),
      );
      expect(steps.folderOf('/home/me/q1.txt')!.locator, '/home/me');
      expect(
        steps.folderOf('github:acme/notes/plans/q1.txt')!.locator,
        'github:acme/notes/plans',
      );
      expect(
        steps.folderOf('git:$url::plans/q1.txt')!.locator,
        'git:$url::plans',
      );
    });

    testWidgets('a new file inside a picked git folder lands in that folder', (
      tester,
    ) async {
      final steps = TomLocationSteps(
        tiers: const [TomStorageTier.git],
        kinds: kinds,
      );
      final answer = await launch<String>(
        tester,
        (context) => steps.newWithin(
          context,
          const TomPickedLocation('git:$url::plans'),
          kind: text,
          title: 'Meeting notes',
          dialogTitle: 'New note',
        ),
      );
      expect(find.text('New note'), findsOneWidget);
      expect(
        field(tester, 'tom-storage-git-path').controller!.text,
        'plans/Meeting-notes.txt',
      );
      await tester.tap(
        find.byKey(const Key('tom-storage-git-locator-confirm')),
      );
      await tester.pumpAndSettle();
      expect(await answer, 'git:$url::plans/Meeting-notes.txt');
    });
  });

  group('the flows over a file in memory', () {
    late Map<String, String> files;
    late TomInMemoryTokenSource tokens;
    late List<TomDiagnosticNotice> logged;
    var unreachableOnce = false;

    TomStorageFlows flows() => TomStorageFlows(
      kinds: kinds,
      tokens: Keeper(tokens),
      failure: failureOf,
      log: logged.add,
    );

    Future<String> read(String locator) async {
      if (unreachableOnce) {
        unreachableOnce = false;
        throw const TomUnreachableException('github:acme/notes', 'offline');
      }
      if ((await tokens.tokenFor('github.com')) == null) {
        throw const TomTokenRequiredException('github.com');
      }
      final text = files[locator];
      if (text == null) throw TomContainerNotFoundException(locator);
      return text;
    }

    // Built outside the scope a launch runs in, as an application builds it:
    // its scope is the module's name under the scope it is constructed in.
    late TomStorageFlows built;

    setUp(() {
      files = {'github:acme/notes/q1.txt': 'hello'};
      tokens = TomInMemoryTokenSource();
      logged = [];
      built = flows();
      unreachableOnce = false;
    });

    testWidgets('open asks for a token, keeps it and reads the file', (
      tester,
    ) async {
      final opened = <String>[];
      final answer = await launch<String>(
        tester,
        (context) => built.open<String>(
          context,
          pickLocator: (_) async => 'github:acme/notes/q1.txt',
          read: read,
          onOpened: (locator, _) async => opened.add(locator),
        ),
      );
      expect(find.byKey(const Key('tom-token-prompt')), findsOneWidget);
      // In tom_credentials_ui's words, read in that package's own scope.
      expect(find.text('Use this token'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('tom-token-secret')), 's');
      await tester.tap(find.byKey(const Key('tom-token-confirm')));
      await tester.pumpAndSettle();
      expect(await answer, 'hello');
      expect(opened, ['github:acme/notes/q1.txt']);
    });

    testWidgets('a refusal is reported in a dialog and logged; "Try again" '
        'only where it can help', (tester) async {
      tokens.put(const TomToken(host: 'github.com', secret: 's'));
      var answer = await launch<String>(
        tester,
        (context) => built.open<String>(
          context,
          pickLocator: (_) async => 'github:acme/notes/missing.txt',
          read: read,
        ),
      );
      expect(find.text('The file could not be opened'), findsOneWidget);
      expect(find.byKey(const Key('tom-storage-failure-retry')), findsNothing);
      expect(logged.single.operation, 'file.failed');
      await tester.tap(find.byKey(const Key('tom-storage-failure-close')));
      await tester.pumpAndSettle();
      expect(await answer, isNull);

      unreachableOnce = true;
      answer = await launch<String>(
        tester,
        (context) => built.open<String>(
          context,
          pickLocator: (_) async => 'github:acme/notes/q1.txt',
          read: read,
        ),
      );
      await tester.tap(find.byKey(const Key('tom-storage-failure-retry')));
      await tester.pumpAndSettle();
      expect(await answer, 'hello');
    });

    testWidgets('save writes through the codec callback, reported as a save', (
      tester,
    ) async {
      final answer = await launch<bool>(
        tester,
        (context) => built.save<bool>(
          context,
          locator: 'q1.txt',
          write: () async => throw const TomUnreachableException('q1.txt', 'x'),
        ),
      );
      expect(find.text('The file could not be saved'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tom-storage-failure-close')));
      await tester.pumpAndSettle();
      expect(await answer, isNull);
    });

    testWidgets('save as: name and kind, the place, the refusals, then the '
        'write', (tester) async {
      tokens.put(const TomToken(host: 'github.com', secret: 's'));
      final source = 'github:acme/notes/q1.txt';
      var outcome = await launch<TomSaveAsOutcome<bool>>(
        tester,
        (context) => built.saveAs<bool>(
          context,
          source: source,
          pickLocator: (_, request) async => source,
          write: (_, _) async => true,
        ),
      );
      expect(find.text('Save as…'), findsOneWidget);
      expect(field(tester, 'tom-storage-save-as-name').controller!.text, 'q1');
      // Another kind than the source's is chosen first.
      expect(
        tester
            .widget<RadioGroup<TomStorageFileKind>>(
              find.byType(RadioGroup<TomStorageFileKind>),
            )
            .groupValue,
        markdown,
      );
      await tester.tap(find.byKey(const Key('tom-storage-save-as-kind-text')));
      await tester.tap(find.byKey(const Key('tom-storage-save-as-confirm')));
      await tester.pumpAndSettle();
      // The same place is refused.
      expect(find.text('Cannot save there'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(await outcome, isNull);

      final written = <String>[];
      outcome = await launch<TomSaveAsOutcome<bool>>(
        tester,
        (context) => built.saveAs<bool>(
          context,
          source: source,
          details: (context, kind) => [Text('details for ${kind.id}')],
          pickLocator: (_, request) async =>
              'github:acme/notes/${request.name}${request.kind.extension}',
          write: (request, target) async {
            written.add(target);
            return true;
          },
        ),
      );
      expect(find.text('details for markdown'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('tom-storage-save-as-name')),
        'q2',
      );
      await tester.tap(find.byKey(const Key('tom-storage-save-as-confirm')));
      await tester.pumpAndSettle();
      final done = await outcome;
      expect(done!.target, 'github:acme/notes/q2.md');
      expect(done.result, isTrue);
      expect(written, ['github:acme/notes/q2.md']);
    });
  });

  group('grades', () {
    testWidgets('none on a remote tier leaves its row out', (tester) async {
      await withAuthGrades(
        {'tom_storage_ui.picker.gitHubTile': TomAuthState.none},
        () async {
          await launch<TomLocationPick>(
            tester,
            (context) => showTomLocationPicker(
              context,
              locations: const [],
              onForget: (_, _) async => false,
              tiers: TomStorageTier.values,
            ),
          );
          expect(find.text('A GitHub repository…'), findsNothing);
          expect(find.text('A folder on this computer…'), findsOneWidget);
        },
      );
    });

    testWidgets('read: save as cannot be confirmed', (tester) async {
      await withAuthGrades(
        {'tom_storage_ui.saveAs.*': TomAuthState.read},
        () async {
          final answer = await launch<TomSaveAsRequest>(
            tester,
            (context) =>
                showTomSaveAsDialog(context, source: 'q1.txt', kinds: kinds),
          );
          await tester.tap(
            find.byKey(const Key('tom-storage-save-as-confirm')),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('tom-storage-save-as-dialog')),
            findsOneWidget,
          );
          // The whole dialog is read-only under the grade; it is closed
          // the way a barrier tap or Escape closes it.
          Navigator.of(
            tester.element(find.byKey(const Key('tom-storage-save-as-dialog'))),
          ).pop();
          await tester.pumpAndSettle();
          expect(await answer, isNull);
        },
      );
    });
  });
}
