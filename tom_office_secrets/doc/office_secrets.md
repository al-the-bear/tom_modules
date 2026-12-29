# Tom Office Secrets — guide

The office editor's password host over the **Tom Secrets Manager**, the
user's place for secrets on the machine. It works the way the manager's
browser extension works for web logins:

- it fills a protected file's password the manager holds, without asking;
- after a password the user typed opened the file, the editor offers to save
  it there (*Save*, *Never for this file*, *Not now*);
- the manager app takes the proposal, and the user confirms it there.

`TomSecretsOfficePasswords` implements `TomOfficePasswords` and
`TomOfficePasswordKeeper` (`tom_office_passwords`, the office editor's
password host interfaces in their own package). It is pure Dart and names no
editor, Forge or Webwork package: an application gives it a document's bytes
and a place for its device state, and hands it to the office editor
(`tom_office_editor`) among its password hosts.

## How a file is named

By its key, `tom-file:sha256:<64 hex>`: the SHA-256 of the file's bytes as
`bytesOf` reads them (`tomSecretsFileKey` of `tom_secrets_client`). A save
of an encrypted file changes its bytes, so after each save the editor makes
(`saved`) the host moves the key of the manager's entries to the new hash.

## The helper

Every exchange runs `tsm` under its fourth name, `office-credential-tsm`,
beside the installed `tsm` (`tsm integrations install office` links it; a
package may put it on `PATH`). The service admits it by its measured
executable, as it admits `git-credential-tsm`. One JSON object goes to its
standard input:

| Call | Helper | Answer |
| --- | --- | --- |
| `passwordFor` | `get {key, name, toModify, timeoutMs}` | `{"password"}`, or nothing: `null`, the editor asks the user |
| `remember` (*Save*) | `store {key, name, password, toModify}` | a proposal in the manager app |
| `saved` | `update {from, to}` | `{"entries"}` |

The host waits at most `timeout` (20 s by default) for an answer and stops
the helper after it. With no `tsm` installed, no helper beside it, or a file
it cannot read, it answers nothing and offers nothing.

## The never list

*Never for this file* (`neverFor`) keeps the file's key in a
`TomSecretsOfficeNeverStore`: the application's device state, never the
vault. `TomSecretsOfficeMemoryNeverStore` keeps it in memory; an application
adapts its own state store. The list follows a file through its saves.

## Usage

```dart
final passwords = TomSecretsOfficePasswords(
  bytesOf: (document) => myFiles.readBytes(document), // null: unreadable
  neverStore: myNeverStore,
  // tsmExecutable: defaults to the installed tsm
);
// Last among the application's password hosts, so a document that keeps
// its own passwords wins (ForgeOfficePasswordHosts asks in order).
```

`example/main.dart` asks the host about one file as the editor does
(`dart run example/main.dart report.docx`).

## Tests

`dart test` runs the host against the Tom Secrets Manager conformance
suite's fake service (`secrets_clients/conformance/fake_service` of the
workspace, compiled once per run) with `tsm`'s own `office-credential-tsm`
(`tsmOfficeCredential` of `tom_secrets_tsm`, compiled under that name):
a password filled without asking, no service, the wait's timeout, *Save*
proposing, *Never for this file* kept, a save moving the key.
