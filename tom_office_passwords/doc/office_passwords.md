# Tom Office Passwords — guide

The interfaces of the office editor's password hosts, in a package of their
own: a host implements them without depending on the editor
(`tom_office_editor`, which asks them and exports them as part of its
library).

| Type | What it is |
| --- | --- |
| `TomOfficePasswords` | A host that may supply a protected file's password (`passwordFor`, the password to open or to modify) and hears whether it fitted (`passwordFitted`). |
| `TomOfficePasswordKeeper` | A host that keeps a typed password: `placeOf` names where the file is kept (the prompt says it), `remember` keeps the password once it opened the file. A keeper that `offersAfterOpen` is offered the password by the editor's save bar after the open (*Save*, *Never for this file* — `neverFor` —, *Not now*) instead of a checkbox in the prompt. `saved` hears that a save of the file was written. |
| `TomOfficePasswordPlace` | Where a file is kept, as the prompt names it: a headline and the container. |

The editor reads `offersAfterOpen` right after `placeOf` answered a place,
so a host made of several keepers answers for the keeper that named it.

## Example

`example/main.dart`: a host that keeps typed passwords for the session.

## Hosts

- `tom_office_secrets`: the Tom Secrets Manager.
- Webwork's desktop host: a file section's password in its KDBX document.
- `ForgeOfficePasswordHosts` (`tom_forge_office_lok`): several hosts as one.
