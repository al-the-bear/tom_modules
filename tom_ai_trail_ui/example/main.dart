// tom_ai_trail_ui: the live trails of an application's AI sessions as a
// panel. The trails are tom_llm's (the session manager's, in an
// application); the controller follows them, a tab per session.
import 'package:material_ui/material_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_llm/tom_llm.dart';

final trails = LlmTrails();
final trail = TomAiTrailController(trails: trails)
  ..showNotice = (context, {required kind, required message}) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

void main() => runApp(
  MaterialApp(
    home: Scaffold(body: TomAiTrailView(controller: trail)),
  ),
);
