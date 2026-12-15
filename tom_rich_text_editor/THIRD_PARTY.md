# Third-party work in tom_rich_text_editor

This package's own files are under the BSD 3-Clause License ([LICENSE](LICENSE)).
It declares one dependency under a copyleft licence.

## `appflowy_editor` — used under MPL-2.0

- **Upstream:** <https://github.com/AppFlowy-IO/appflowy-editor>, by AppFlowy
  and its contributors. Version 6.2.0, released under both the GNU Affero
  General Public License version 3 and the Mozilla Public License 2.0.
- **Used under MPL-2.0.** The MPL is file-level: the editor's files, those
  the fork modified included, stay under MPL-2.0 and their source must stay
  available (MPL §3.2), while this package and an application built with it,
  a Larger Work (MPL §3.3), are conveyed under their own licence. The MPL's
  text is at <https://mozilla.org/MPL/2.0/> and in the fork's `LICENSE`.
- **Modified.** The fork <https://github.com/al-the-bear/tom_appflowy_editor>,
  branch `tom/6.2.0-flutter-3.44`: the published 6.2.0 plus the commits listed
  in [`appflowy_editor_fork.yaml`](appflowy_editor_fork.yaml) (Flutter 3.44
  compatibility, two dependency constraints). The fork carries no behaviour of
  any application.
