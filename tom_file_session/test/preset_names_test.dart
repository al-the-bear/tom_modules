/// The built-in presets' names are the package's texts, not English in code
/// (webwork filesessionintl): each built-in has a stable id a filter choice
/// stores, and a name read from `lib/resources/tom_file_session_en.json`
/// under the package's scope; a choice stored under an English name before
/// the ids still selects its preset.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_file_session/tom_file_session.dart';

Map<String, dynamic> _texts() =>
    jsonDecode(
          File('lib/resources/tom_file_session_en.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  tearDown(TomTextResourceProvider.clearAppResourceProvider);

  test('PRESETNAMES-1: each built-in has a stable id apart from its name', () {
    expect(
      [for (final p in ForgeBuiltInPresets.all) p.id],
      [
        ForgeBuiltInPresets.allFilesId,
        ForgeBuiltInPresets.textFilesId,
        ForgeBuiltInPresets.questFolderId,
      ],
    );
    expect(ForgeBuiltInPresets.all.every((p) => p.builtIn), isTrue);
    expect(const ForgeFilterPreset('Mine', ForgeFilter([])).builtIn, isFalse);
  });

  test('PRESETNAMES-2: a built-in is named from the package\'s texts, read '
      'under its own scope; a user preset by the name it was given', () {
    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(_texts()),
    );
    expect(
      [for (final p in ForgeBuiltInPresets.all) p.label()],
      ['All files', 'Text files', 'Tom quest folder'],
    );
    expect(const ForgeFilterPreset('Mine', ForgeFilter([])).label(), 'Mine');
  });

  test('PRESETNAMES-3: another language\'s texts name the built-ins; without '
      'texts the name is the id\'s path, so what is missing is seen', () {
    expect(
      ForgeBuiltInPresets.allFiles.label(),
      'tom_file_session.filterPresets.allFilesOption.label',
    );
    final german = _texts();
    ((german['tom_file_session'] as Map)['filterPresets']
        as Map)['allFilesOption'] = {
      'label': 'Alle Dateien',
    };
    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(german),
    );
    expect(ForgeBuiltInPresets.allFiles.label(), 'Alle Dateien');
  });

  test('PRESETNAMES-4: a choice stored under a built-in\'s English name '
      'selects it by id; any other stored name is the preset\'s own id', () {
    expect(ForgeBuiltInPresets.presetIdOf('All files'), 'allFiles');
    expect(ForgeBuiltInPresets.presetIdOf('Text files'), 'textFiles');
    expect(ForgeBuiltInPresets.presetIdOf('Tom quest folder'), 'questFolder');
    expect(ForgeBuiltInPresets.presetIdOf('allFiles'), 'allFiles');
    expect(ForgeBuiltInPresets.presetIdOf('Mine'), 'Mine');
  });

  test('PRESETNAMES-5: a user preset may not take a built-in\'s id, its '
      'shown name or an English name stored choices read as a built-in', () {
    final german = _texts();
    ((german['tom_file_session'] as Map)['filterPresets']
        as Map)['allFilesOption'] = {
      'label': 'Alle Dateien',
    };
    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(german),
    );
    for (final name in [
      'allFiles',
      'Alle Dateien',
      'All files',
      'Text files',
    ]) {
      expect(ForgeBuiltInPresets.reservesName(name), isTrue, reason: name);
    }
    expect(ForgeBuiltInPresets.reservesName('Mine'), isFalse);
  });
}
