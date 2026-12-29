# tom_office_secrets

Published on pub.dev as [`tom_office_secrets` 0.1.0](https://pub.dev/packages/tom_office_secrets).

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed and published on pub.dev.

The office editor's password host over the **Tom Secrets Manager**, the
user's place for secrets on the machine. It works the way the manager's
browser extension works for web logins: it fills a protected file's password
the manager holds, and after a password the user typed opened the file it
offers to save it there; the manager app takes the proposal, and the user
confirms it. Pure Dart; it names no editor, Forge or Webwork package.

## Features

- **Fill without asking:** `passwordFor` asks `tsm`'s helper
  `office-credential-tsm` for the file's password (the password to open, or
  to modify), waiting at most `timeout` (20 s by default).
- **Offer after the open:** `offersAfterOpen` is true and `placeOf` names
  `Tom Secrets Manager`, so the office editor shows its save bar; *Save*
  (`remember`) proposes the password to the manager app.
- **Never for this file:** `neverFor` keeps the file's key in a
  `TomSecretsOfficeNeverStore` (the application's device state, never the
  vault).
- **Re-key after a save:** `saved` moves the manager's key from the file's
  old bytes to the saved ones.
- A file is named by its key, `tom-file:sha256:<hex>` of its bytes.

## Installation

```yaml
dependencies:
  tom_office_secrets: ^0.1.0
```

The machine needs the Tom Secrets Manager installed, with the office
integration (`tsm integrations install office`, which puts
`office-credential-tsm` beside `tsm`). Without it the host answers nothing
and offers nothing.

## Quick start

```dart
import 'package:tom_office_secrets/tom_office_secrets.dart';

final passwords = TomSecretsOfficePasswords(
  bytesOf: (document) => myFiles.readBytes(document), // null: unreadable
  neverStore: TomSecretsOfficeMemoryNeverStore(),     // or the app's state
);
// Hand it to the office editor last among its password hosts.
```

`example/main.dart` asks the host about one file as the editor does
(`dart run example/main.dart report.docx`).

## Documentation

- [The guide](doc/office_secrets.md): how a file is named, the helper's
  exchanges, the never list, the tests.
- The interfaces it implements: [`tom_office_passwords`](https://pub.dev/packages/tom_office_passwords).

## License

BSD-3-Clause (see [LICENSE](LICENSE)).
