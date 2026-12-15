import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_core_storage/tom_core_storage.dart';

Future<void> main() async {
  const names = TomCollaborationNames('forge');
  final store = TomSidecarAnnotationStore(
    medium: TomMemoryBundleMedium(),
    scope: TomAnnotationScope.forDocument('/repo/docs/notes.md', names: names),
  );
  await store.load();
  await store.addComment(
    'docs/notes.md#L12',
    TomComment(
      id: 'c0000000-0000-4000-8000-000000000001',
      created: DateTime.now(),
      author: 'alexis',
      body: 'Typo here.',
    ),
  );
  await store.flush(); // writes collaboration.forge.yaml
}
