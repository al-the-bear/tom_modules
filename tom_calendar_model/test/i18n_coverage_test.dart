/// Every sentence `tom_calendar_model` says is an entry of
/// `lib/resources/tom_calendar_model_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`, webwork 05d_woneb17): the appointment's
/// times, the repeat rule's sentence and the iCalendar import warnings. The
/// exceptions' messages are for developers and stay English.
library;

import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_calendar_model',
      carriers: const [
        TextIdCarrier.call(
          r'\bwords\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // An exception's message is for developers (i18n.md § 5).
      nonUserCalls: const [r'(Error|Exception)(\.[a-z]\w*)?$'],
    );
  });
}
