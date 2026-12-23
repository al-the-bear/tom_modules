/// Every user-visible text of `tom_agentic_ui` is an entry of
/// `lib/resources/tom_agentic_ui_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_agentic_ui',
      carriers: const [
        // Hints, labels, tooltips, the change summaries and the send
        // controller's own failures, read through a TomTexts captured under
        // the component's scope.
        TextIdCarrier.call(
          r'\b_?(texts|words)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        // The send controller's own refusal: its message is the developer's
        // (logs); the user reads send.noBridgeMessage /
        // send.connectionLostMessage (AgentSendController.errorText).
        r'^_SendRefusal$',
      ],
    );
  });
}
