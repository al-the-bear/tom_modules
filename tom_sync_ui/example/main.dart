// tom_sync_ui's three-way merge view over an application's own conflicts:
// each conflict is a row with its sides and a seed, drawn by the renderer
// registered for its kind, and confirmed by the application.
import 'package:material_ui/material_ui.dart';
import 'package:tom_sync_ui/tom_sync_ui.dart';

/// A note both devices changed.
class NoteRow extends TomMergeRow {
  const NoteRow(this.id, this.ours, this.theirs);

  final String id;
  final String? ours;
  final String? theirs;

  @override
  String get kind => 'note';
  @override
  String get locator => 'notes.json';
  @override
  String get key => TomMergeRow.joinKey([locator, id]);
  @override
  String get headline => id;
  @override
  String get subtitle => 'note';
  @override
  List<TomMergeSide> get sides => [
    TomMergeSide('ours', ours),
    TomMergeSide('theirs', theirs),
  ];
  @override
  TomMergeResolution get seed =>
      TomMergeResolution(value: ours, source: 'ours');
}

void main() => runApp(
  MaterialApp(
    home: Scaffold(
      body: TomMergeView(
        rows: const [NoteRow('Shopping', 'Milk, eggs', 'Milk, bread')],
        renderers: TomMergeRendererRegistry()
          ..register('note', (context, request) => Text('${request.value}')),
        onConfirm: (row, resolution) async {
          // Write resolution.value into the note, then retire the conflict.
        },
      ),
    ),
  ),
);
