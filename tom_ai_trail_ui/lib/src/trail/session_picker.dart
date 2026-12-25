/// The session an AI gesture runs in, chosen where the gesture is
/// made.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_llm/tom_llm.dart';

import 'trail_scope.dart';

/// A dropdown of every session; choosing one makes it the
/// session the agent runs in when [agent], and the session of the other AI
/// actions otherwise.
///
/// Constructed under `tom_ai_trail_ui`'s scope: its label is the entry
/// `session.sessionField`, and it is graded as that element.
class TomAiSessionPicker extends TomStatelessWidget {
  TomAiSessionPicker({
    super.key,
    required this.registry,
    required this.agent,
    this.onChanged,
  });

  final LlmSessionRegistry registry;
  final bool agent;

  /// Called with the chosen session after the registry took it — the agent
  /// run's docked view moves itself to that session's tab.
  final void Function(String id)? onChanged;

  @override
  Widget buildContent(BuildContext context) {
    // The stream's builder runs outside the build, so it re-enters the scope.
    final scope = TomScope.current;
    return StreamBuilder<void>(
      stream: registry.changes,
      builder: (context, _) => scope.runInScope(() {
        final current = agent ? registry.agentSession : registry.actionSession;
        // A labelled field rather than a row with a label beside it: at a
        // phone's width and double text the label and the menu do not fit
        // side by side.
        return TomDropdownButtonFormField<String>(
          key: ValueKey('tom-ai-session-picker-$current'),
          tomId: 'session.sessionField',
          isExpanded: true,
          value: current,
          items: [
            for (final s in registry.sessions)
              DropdownMenuItem(
                value: s.id,
                child: s.kind == LlmSessionKind.quest
                    ? TomText(
                        tomId: 'session.questSessionText',
                        params: {'name': s.name},
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
          ],
          onChanged: (id) {
            if (id == null) return;
            agent ? registry.useForAgent(id) : registry.useForActions(id);
            onChanged?.call(id);
          },
        );
      }),
    );
  }
}

/// The line a run's view shows to say which session it is in, in the words
/// of `tom_ai_trail_ui` as the application mounts it ([tomAiTrailUiScope]).
String tomAiSessionLine(LlmSessionRegistry registry, String id) {
  final session = registry.byId(id);
  final texts = TomTexts(tomAiTrailUiScope);
  return texts.text(
    'session.lineMessage.text',
    params: {
      'name': session?.name ?? id,
      'quest': session?.kind == LlmSessionKind.quest,
    },
  );
}
