# Tom Todo Model Guidelines

**Project:** `tom_todo_model`

## Test Ids

A test name starts with its id, `<PREFIX>-<n>: <description>`. A prefix names the area a test covers and belongs to one test file: `ITEM-*` to `item_model_test.dart` (`ITEM-R` to `workspace_round_trip_test.dart`), `STORE-*` to `item_store_test.dart`, `COLLAB2`, `TODOGROUP`, `TODOMODEL-*` and `PROF` to `todo_model_test.dart`, the `WONETESTA<n>-*` codes of the Webwork todo that added a file.

Every id is unique in the package (the workspace rule: `dart/test_tracking.md` § ID Conventions): `issuekit :validate` reports a second use as `Duplicate <id>`. A new test continues after the highest number of its prefix (`grep -rhoE "COLLAB2-[0-9]+" test | sort -t- -k2 -n | tail -1`); a new area gets a prefix of its own; a group that carries an id takes `<PREFIX>-G<n>`.
