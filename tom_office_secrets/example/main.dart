// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The office password host over the Tom Secrets Manager, as an application
/// wires it: the documents' bytes from its file system, the never list in its
/// device state (here in memory), and the `tsm` of this machine's install.
///
/// ```bash
/// dart run example/main.dart report.docx
/// ```
library;

import 'dart:io';

import 'package:tom_office_secrets/tom_office_secrets.dart';

Future<void> main(List<String> arguments) async {
  final file = arguments.isEmpty ? 'budget.ods' : arguments.first;
  final passwords = TomSecretsOfficePasswords(
    bytesOf: (document) async {
      final f = File(Uri.parse(document).toFilePath());
      return f.existsSync() ? f.readAsBytes() : null;
    },
    neverStore: TomSecretsOfficeMemoryNeverStore(),
  );
  final document = File(file).absolute.uri.toString();
  stdout.writeln('tsm: ${TomSecretsOfficePasswords.installedTsm() ?? 'none'}');
  stdout.writeln('helper: ${passwords.helper ?? 'none'}');
  // The office editor asks before its prompt; null: it asks the user.
  final password = await passwords.passwordFor(document, toModify: false);
  stdout.writeln(password == null ? 'no password kept' : 'a password is kept');
  // After an open with a typed password, the editor's save bar offers this.
  final place = passwords.placeOf(document);
  stdout.writeln(
    place == null
        ? 'nothing to offer'
        : 'offer: save the password of ${place.headline} in '
              '${place.container}',
  );
}
