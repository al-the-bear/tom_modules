# Changelog

## 0.1.0

- The office editor's password host interfaces in a package of their own (until now part of `tom_office_editor` 0.11.0, which exports them as before): `TomOfficePasswords` (`passwordFor`, `passwordFitted`), `TomOfficePasswordKeeper` (`placeOf`, `remember`, `offersAfterOpen`, `neverFor`, `saved`) and `TomOfficePasswordPlace`. Pure Dart, so a host (`tom_office_secrets`) implements them without the editor.
