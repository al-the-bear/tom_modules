// tom_host_ui on the desktop: copy with formatting, a password copy that
// clears itself, and printing an HTML document through the platform's dialog.
//
// The channel is the application's own: its platform side places the two
// flavours on the system clipboard (see the README).
import 'package:flutter/services.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_host_ui/desktop.dart';

const channel = MethodChannel('my_app/clipboard');

Future<void> main() async {
  // Copy with formatting: both flavours, and an honest answer.
  final placed = await const TomRichClipboard(channel: channel)
      .place(html: '<p><b>Hello</b></p>', text: 'Hello');
  if (placed == TomClipboardPlacement.plainTextOnly) {
    // Say so: the paste will have no formatting.
  }

  // A password copy that clears itself after 30 s.
  final protected = TomProtectedClipboard(
    port: const TomDesktopClipboardPort(channel: channel),
  );
  await protected.copy('hunter2');

  // Print (or save as PDF) through the platform's dialog; the answer says
  // where the job went, in the reader's words.
  final where = await tomPrintHtmlWithPlatform(
    'Report',
    '<html><body><h1>Report</h1></body></html>',
  );
  if (where != null) {
    // Show it to the reader.
  }
}
