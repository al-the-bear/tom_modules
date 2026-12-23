// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// Installs the texts `buildkit :tom-resources` assembled for the example
/// (`tom_office_zetaoffice`'s, mounted under the scope
/// `tom_office_zetaoffice` at the root, where the view and the controller
/// read them).
Future<void> installExampleTexts() async {
  final json = await rootBundle.loadString(
    'assets/resources/tom_office_zetaoffice_example_en.json',
  );
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(json) as Map<String, dynamic>),
  );
}
