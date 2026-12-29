# Changelog

## 0.1.0

- `TomSecretsOfficePasswords`, the office editor's `TomOfficePasswords` and `TomOfficePasswordKeeper` (`tom_office_passwords`; pure Dart, no editor needed) over the Tom Secrets Manager, through `tsm`'s helper `office-credential-tsm` beside the installed `tsm` (`installedTsm`, `helper`): a file is named by its key `tom-file:sha256:<hex>` of the bytes `bytesOf` reads.
  - `passwordFor` runs `get` (at most `timeout`, 20 s by default; `null` with no service, nothing matching, a refusal or the wait over).
  - `placeOf` names `Tom Secrets Manager` for every file whose key it read, `offersAfterOpen` is true (the editor's save bar), `remember` runs `store` (a proposal to the manager app).
  - `neverFor` keeps the key in a `TomSecretsOfficeNeverStore` (`TomSecretsOfficeMemoryNeverStore` in memory); no place for that file then.
  - `saved` runs `update` from the key read at the open to the saved bytes' key; the never list follows the file.
  - `passwordFitted` forgets nothing.
