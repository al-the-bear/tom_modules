/// `tom_todo_ui` with what needs `dart:io`: finding the agent offers
/// ([TomTodoAgentOffers]) of the workspace a local path sits in.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_file_system/io.dart';

import 'src/todo/todo_agent.dart';

export 'tom_todo_ui.dart';

/// The agent offers of the nearest workspace at or above [path] — the first
/// folder holding an `_ai` folder with `roles/` or `aspect_guidelines/`,
/// read with [tomReadTodoAgentOffers] (with the `_agent_guidelines` folder
/// beside it, when there is one) — or null when no folder above [path] has
/// one.
Future<TomTodoAgentOffers?> tomFindTodoAgentOffers(String path) async {
  var dir = p.normalize(p.absolute(path));
  if (FileSystemEntity.isFileSync(dir)) dir = p.dirname(dir);
  while (true) {
    final ai = p.join(dir, '_ai');
    if (Directory(p.join(ai, 'roles')).existsSync() ||
        Directory(p.join(ai, 'aspect_guidelines')).existsSync()) {
      final guidelines = p.join(dir, '_agent_guidelines');
      final aiFs = TomLocalFileSystem(ai);
      final guidelinesFs = Directory(guidelines).existsSync()
          ? TomLocalFileSystem(guidelines)
          : null;
      try {
        return await tomReadTodoAgentOffers(ai: aiFs, guidelines: guidelinesFs);
      } finally {
        await aiFs.dispose();
        await guidelinesFs?.dispose();
      }
    }
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}
