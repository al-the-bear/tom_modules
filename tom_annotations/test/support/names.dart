/// The names the tests store annotations under.
library;

import 'package:tom_annotations/tom_annotations.dart';

/// The namespace the stored format was first written under. The tests pin its
/// bytes — file names, issue labels and markers — so a change to the format
/// shows here before it reaches a host's files.
const testNames = TomCollaborationNames('webwork');

/// Where a test journal keeps its entries.
const journalPath = '.webwork/annotation-journal';
