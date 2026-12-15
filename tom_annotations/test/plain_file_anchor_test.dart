/// Annotations on plain files, with no Webwork package anywhere: a host with
/// its own namespace anchors comments and todos on lines of a Markdown file,
/// and the module keeps them under those anchors without reading them.
library;

import 'package:test/test.dart';
import 'package:tom_annotations/github.dart';
import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const _names = TomCollaborationNames('forge');

/// Anchors a file host would choose: a path, a line, characters the module
/// must not split on.
const _lineAnchor = 'docs/notes.md#L12';
const _fileAnchor = 'docs/notes.md';

final _t0 = DateTime.utc(2026, 12, 15, 9);

TomComment _comment(String id, String body) =>
    TomComment(id: id, created: _t0, author: 'alexis', body: body);

void main() {
  group('a host with plain files and its own namespace', () {
    test('its file sits in the folder of the file it annotates, under its '
        'names', () {
      final scope = TomAnnotationScope.forDocument(
        '/repo/docs/notes.md',
        names: _names,
      );
      expect(scope.folder, '/repo/docs');
      expect(
        TomCollaborationForm.yaml.locatorIn(scope),
        '/repo/docs/collaboration.forge.yaml',
      );
      expect(
        TomCollaborationForm.kdbx.locatorIn(scope),
        '/repo/docs/collaboration.forge.kdbx',
      );
    });

    test('annotations are kept under the anchors the host chose and come '
        'back from a fresh store', () async {
      final medium = TomMemoryBundleMedium();
      const scope = TomAnnotationScope('/repo/docs', names: _names);
      final store = TomSidecarAnnotationStore(medium: medium, scope: scope);
      await store.load();
      await store.addComment(
        _lineAnchor,
        _comment('c0000000-0000-4000-8000-000000000001', 'Typo here.'),
      );
      await store.addTodo(
        _fileAnchor,
        TomAnnotatedTodo(
          todo: TomItem(
            id: 'd0000000-0000-4000-8000-000000000001',
            headline: 'Split the long section',
          ),
          envelope: TomAnnotationEnvelope(created: _t0, author: 'alexis'),
        ),
      );
      await store.flush();

      expect(await medium.exists('collaboration.forge.yaml'), isTrue);
      expect(await medium.exists('collaboration.webwork.yaml'), isFalse);
      final text = await medium.readString('collaboration.forge.yaml');
      expect(
        text,
        contains(_lineAnchor),
        reason: 'the anchor is written as it was given',
      );

      final reopened = TomSidecarAnnotationStore(medium: medium, scope: scope);
      await reopened.load();
      expect(reopened.knownAnchors().toSet(), {_lineAnchor, _fileAnchor});
      expect(
        reopened.annotationsFor(_lineAnchor).comments.single.body,
        'Typo here.',
      );
      expect(
        reopened.annotationsFor(_fileAnchor).todos.single.todo.headline,
        'Split the long section',
      );
      await store.dispose();
      await reopened.dispose();
    });

    test('two hosts in one folder keep their annotations apart', () async {
      final medium = TomMemoryBundleMedium();
      final mine = TomSidecarAnnotationStore(
        medium: medium,
        scope: const TomAnnotationScope('/repo/docs', names: _names),
      );
      final theirs = TomSidecarAnnotationStore(
        medium: medium,
        scope: const TomAnnotationScope(
          '/repo/docs',
          names: TomCollaborationNames('other'),
        ),
      );
      await mine.load();
      await theirs.load();
      await mine.addComment(
        _lineAnchor,
        _comment('c0000000-0000-4000-8000-000000000002', 'Mine.'),
      );
      await mine.flush();
      await theirs.load();

      expect(theirs.knownAnchors(), isEmpty);
      expect(await medium.exists('collaboration.other.yaml'), isFalse);
      await mine.dispose();
      await theirs.dispose();
    });

    test('the issue format builds every label and marker from the names', () {
      const format = TomIssueFormat(_names);
      expect(format.familyLabel, 'forge:annotations');
      expect(format.anchorLabel(_fileAnchor), 'forge:s:$_fileAnchor');
      final body = format.encodeIssueBody(
        _lineAnchor,
        'Notes on line 12.',
        TomAnchorAnnotations(),
      );
      expect(format.anchorOf(body), _lineAnchor);
      expect(
        format.retiredAnchorOf(format.retireIssueBody(body, _lineAnchor)),
        _lineAnchor,
      );
    });
  });
}
