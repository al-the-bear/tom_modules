# tom_office_passwords

Published on pub.dev as [`tom_office_passwords` 0.1.0](https://pub.dev/packages/tom_office_passwords).

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed and published on pub.dev.

The interfaces of the office editor's password hosts, in a package of their
own, so a host implements them without depending on the editor
(`tom_office_editor`, which asks them and exports them as part of its
library). Pure Dart.

## Features

- `TomOfficePasswords`: a host that may supply a protected file's password
  and hears whether it fitted.
- `TomOfficePasswordKeeper`: a host that keeps a typed password — in the
  prompt (*Remember in this document*) or, with `offersAfterOpen`, through
  the editor's save bar after the open (*Save*, *Never for this file*, *Not
  now*); it hears when a save of the file was written (`saved`).
- `TomOfficePasswordPlace`: where a file is kept, as the prompt names it.

## Installation

```yaml
dependencies:
  tom_office_passwords: ^0.1.0
```

## Quick start

```dart
import 'package:tom_office_passwords/tom_office_passwords.dart';

class MyPasswords implements TomOfficePasswords {
  @override
  Future<String?> passwordFor(String document, {required bool toModify}) async =>
      null; // the editor asks the user

  @override
  void passwordFitted(String document,
      {required bool toModify, required bool fitted}) {}
}
```

`example/main.dart` is a host that keeps typed passwords for the session.

## Documentation

- [The guide](doc/office_passwords.md): each type, how the editor asks a
  host made of several keepers, the hosts there are.

## License

BSD-3-Clause (see [LICENSE](LICENSE)).
