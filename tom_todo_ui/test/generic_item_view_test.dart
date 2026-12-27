/// The generic item view (webwork 07_woneb1, D2 §2.6): every field of an
/// item as a group in the object model's order.
///
/// - G1: the groups name every flat key of the item model once, the types
///   aside;
/// - G2: on a document item each kind of field is edited — a line, text, a
///   date, a number, a list, a flag, the status, the priority and a
///   structured value — and each edit is answered as the whole item;
/// - G2b: every field but the identity and the derived `blocking` is
///   editable there, every extension added;
/// - G3: a value the model refuses is shown at its field and not handed out;
/// - G4: the stored types are added and removed, the computed ones shown
///   read-only with what they come from;
/// - G5: a field the home store cannot hold is disabled with the reason, an
///   extension it cannot hold offers no Add; a todo file holds every field;
/// - G6: an extension the item lacks is added;
/// - G7: a read-only home disables everything; a password item shows no
///   values;
/// - G8: graded read, nothing is edited; graded none, it is not built; the
///   dialog's Save answers the edited copy, Cancel null;
/// - G9: with the host's people offers, `assignees` and `people` get Add
///   person: the picked contact is stored with its address and reference,
///   in the chosen role, once; without offers there is no Add person.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';

final _document = TomItemHomeCapabilities(
  heldFields: TomFieldSet.all,
  kind: TomItemHomeKind.document,
);

TomItem _item() => TomItem(
  id: '6a1f0e2c-0000-4000-8000-000000000001',
  headline: 'Water the roses',
  description: 'Every evening.',
  due: DateTime.utc(2026, 12, 28),
  tags: const ['garden'],
);

Future<List<TomItem>> _pump(
  WidgetTester tester, {
  TomItem? item,
  TomItemHomeCapabilities? home,
  bool conceal = false,
  TomItemTypeContext typeContext = const TomItemTypeContext(),
  List<TomPersonOffer> offers = const [],
}) async {
  tester.view.physicalSize = const Size(900, 8000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final changes = <TomItem>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: runInScopePath(
          'tom_todo_ui',
          () => TomGenericItemView(
            item: item ?? _item(),
            home: home ?? _document,
            concealValues: conceal,
            typeContext: typeContext,
            peopleOffers: offers,
            onChanged: changes.add,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

Finder _input(String key) => find.descendant(
  of: find.byKey(ValueKey('item-field-$key')),
  matching: find.byType(TextField),
);

TextField _textField(WidgetTester tester, String key) =>
    tester.widget<TextField>(_input(key));

void main() {
  test('G1: the groups name every flat key once, the types aside [1226]', () {
    final keys = [for (final g in tomItemFieldGroups) ...g.keys];
    expect(keys.toSet().length, keys.length, reason: 'no key twice');
    expect(
      {...keys, 'item_types'},
      TomItem.fields,
      reason: 'every field of the item model, and nothing else',
    );
  });

  testWidgets('G2: every stored field of a document item is editable, each '
      'edit answered as the whole item [1226]', (tester) async {
    final changes = await _pump(tester);
    for (final g in tomItemFieldGroups) {
      expect(find.byKey(ValueKey('item-group-${g.id}')), findsOneWidget);
    }
    expect(find.text('Planning'), findsOneWidget);
    expect(find.text('Not stored in documents'), findsNothing);

    await tester.enterText(_input('title'), 'Water the tulips');
    await tester.enterText(_input('summary'), 'Daily');
    await tester.enterText(_input('notes'), 'Use rain water.\nNot tap.');
    await tester.enterText(_input('start'), '2026-12-20');
    await tester.enterText(_input('repeat_count'), '3');
    await tester.enterText(_input('categories'), 'home\nplants');
    await tester.enterText(_input('reminders'), '- at: 2026-12-28T18:00Z');
    // The workflow is an extension: added, then its fields are there.
    await tester.tap(find.byKey(const ValueKey('item-add-workflow')));
    await tester.pumpAndSettle();
    await tester.enterText(_input('role'), 'gardener');
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('item-field-flag')),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('item-field-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('In progress').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('item-field-priority')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('High').last);
    await tester.pumpAndSettle();

    final last = changes.last;
    expect(last.headline, 'Water the tulips');
    expect(last.summary, 'Daily');
    expect(last.notes, 'Use rain water.\nNot tap.');
    expect(last.start, DateTime.utc(2026, 12, 20));
    expect(last.repeatCount, 3);
    expect(last.categories, ['home', 'plants']);
    expect(last.reminders.single.at, '2026-12-28T18:00Z');
    expect(last.workflow?.role, 'gardener');
    expect(last.flag, isTrue);
    expect(last.status, TomTodoStatus.inProgress);
    expect(last.priority, TomTodoPriority.high);
    expect(last.due, DateTime.utc(2026, 12, 28), reason: 'untouched kept');

    // Emptied, a field is removed.
    await tester.enterText(_input('summary'), '');
    expect(changes.last.summary, isNull);

    // The identity and the derived field are never edited.
    expect(_textField(tester, 'id').enabled, isFalse);
    expect(find.text('The item\'s identity; it does not change.'), findsOne);
    expect(_textField(tester, 'blocking').enabled, isFalse);
    expect(find.text('Derived from the items blocked by this one.'), findsOne);
  });

  testWidgets('G2b: on a document item every field but the identity and the '
      'derived one is editable, every extension added [1226]', (tester) async {
    await _pump(tester);
    for (final group in tomItemFieldGroups) {
      if (group.extension == null) continue;
      await tester.tap(find.byKey(ValueKey('item-add-${group.id}')));
      await tester.pumpAndSettle();
    }
    for (final key in [for (final g in tomItemFieldGroups) ...g.keys]) {
      final field = find.byKey(ValueKey('item-field-$key'));
      expect(field, findsOneWidget, reason: key);
      final kind = tomItemFieldKind(key);
      final bool enabled;
      switch (kind) {
        case TomItemFieldKind.flag:
          enabled =
              tester
                  .widget<Switch>(
                    find.descendant(of: field, matching: find.byType(Switch)),
                  )
                  .onChanged !=
              null;
        case TomItemFieldKind.status || TomItemFieldKind.priority:
          enabled =
              tester
                  .widget<DropdownButton<Object?>>(
                    find.descendant(
                      of: field,
                      matching: find.byWidgetPredicate(
                        (w) => w is DropdownButton,
                      ),
                    ),
                  )
                  .onChanged !=
              null;
        default:
          enabled = _textField(tester, key).enabled ?? true;
      }
      expect(
        enabled,
        kind != TomItemFieldKind.identity && kind != TomItemFieldKind.derived,
        reason: key,
      );
    }
  });

  testWidgets('G3: a refused value is shown at its field, not handed out '
      '[1226]', (tester) async {
    final changes = await _pump(tester);
    await tester.enterText(_input('due'), '28.12.2026');
    await tester.pump();
    expect(changes, isEmpty);
    expect(
      _textField(tester, 'due').decoration?.errorText,
      contains('Not kept'),
    );

    await tester.enterText(_input('estimate'), 'a while');
    await tester.pump();
    expect(changes, isEmpty, reason: 'an estimate is an ISO-8601 duration');
    expect(
      _textField(tester, 'estimate').decoration?.errorText,
      startsWith('Not kept: '),
    );

    await tester.enterText(_input('estimate'), 'PT2H');
    await tester.pump();
    expect(changes.single.estimate, 'PT2H');
    expect(_textField(tester, 'estimate').decoration?.errorText, isNull);
  });

  testWidgets('G4: stored types added and removed, computed ones read-only '
      'with their source [1226]', (tester) async {
    final changes = await _pump(
      tester,
      item: _item()..memberships = [TomItemMembership(ref: '#journal-1')],
      typeContext: TomItemTypeContext(
        kindOf: (ref) => ref == '#journal-1' ? TomContainerKind.journal : null,
      ),
    );
    expect(find.byKey(const ValueKey('item-type-todo')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('item-computed-type-journal-entry')),
      findsOneWidget,
    );
    expect(
      find.text('Journal entry: from a membership in a journal'),
      findsOneWidget,
    );
    expect(find.text('Add Reminder'), findsOneWidget);
    expect(find.text('Add Todo'), findsNothing);

    await tester.tap(find.text('Add Reminder'));
    await tester.pumpAndSettle();
    expect(changes.last.itemTypes, ['todo', 'reminder']);
    expect(find.byKey(const ValueKey('item-type-reminder')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('item-remove-type-todo')));
    await tester.pumpAndSettle();
    expect(changes.last.itemTypes, ['reminder']);
    expect(find.text('Add Todo'), findsOneWidget);
  });

  testWidgets('G5: a field the store cannot hold is disabled with the reason; '
      'a todo file holds every field [1226]', (tester) async {
    await _pump(
      tester,
      home: TomItemHomeCapabilities(
        heldFields: TomFieldSet.base,
        kind: TomItemHomeKind.collaboration,
      ),
    );
    // Body is a base field; the extensions are not.
    expect(_textField(tester, 'body').enabled, isTrue);
    expect(find.byKey(const ValueKey('item-reason-people')), findsOneWidget);
    expect(find.byKey(const ValueKey('item-add-people')), findsNothing);
    expect(find.text('Not stored in the collaboration file'), findsWidgets);

    // A narrower store: its fields outside the set disabled, reason given.
    await _pump(
      tester,
      home: TomItemHomeCapabilities(
        heldFields: TomFieldSet(
          TomFieldSet.base.fields.difference({'summary', 'flag', 'body'}),
        ),
        kind: TomItemHomeKind.todoFile,
      ),
    );
    expect(_textField(tester, 'summary').enabled, isFalse);
    expect(_textField(tester, 'body').enabled, isFalse);
    expect(_textField(tester, 'title').enabled, isTrue);
    expect(find.text('Not stored in todo files'), findsWidgets);

    // A todo file holds every field (D2 §2.4 as amended by 02a_woneb1):
    // its store answers the whole set, so nothing is disabled.
    await _pump(
      tester,
      home: TomItemHomeCapabilities.of(
        TomInMemoryItemStore(heldFields: TomFieldSet.all),
        kind: TomItemHomeKind.todoFile,
      ),
    );
    expect(find.text('Not stored in todo files'), findsNothing);
  });

  testWidgets('G6: an extension the item lacks is added [1226]', (
    tester,
  ) async {
    final changes = await _pump(tester);
    expect(find.byKey(const ValueKey('item-field-people')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('item-add-people')));
    await tester.pumpAndSettle();
    await tester.enterText(
      _input('people'),
      'from:\n  address: ann@example.com',
    );
    await tester.pump();
    expect(changes.last.people?.from?.address, 'ann@example.com');
  });

  testWidgets('G7: a read-only home disables everything; a password item '
      'shows no values [1226]', (tester) async {
    await _pump(
      tester,
      home: TomItemHomeCapabilities(
        heldFields: TomFieldSet.all,
        readOnly: true,
      ),
    );
    expect(
      find.text('The item\'s home is read-only: nothing can be changed here.'),
      findsOneWidget,
    );
    expect(_textField(tester, 'title').enabled, isFalse);
    expect(find.text('Add Reminder'), findsNothing);
    expect(find.byKey(const ValueKey('item-add-people')), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.descendant(
              of: find.byKey(const ValueKey('item-add-people')),
              matching: find.byType(TextButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await _pump(tester, conceal: true);
    expect(find.text('A password item: its values are not shown.'), findsOne);
    expect(find.text('Water the roses'), findsNothing);
    expect(find.text('Every evening.'), findsNothing);
    expect(find.text('Hidden'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('G8: graded read nothing is edited, graded none not built; '
      'Save answers the copy, Cancel null [1226]', (tester) async {
    await withAuthGrades(
      {'tom_todo_ui.generic.itemEditor': TomAuthState.read},
      () async {
        await _pump(tester);
        expect(_textField(tester, 'title').enabled, isFalse);
        expect(find.text('Add Reminder'), findsNothing);
      },
    );
    await withAuthGrades(
      {'tom_todo_ui.generic.itemEditor': TomAuthState.none},
      () async {
        await _pump(tester);
        expect(find.byKey(const ValueKey('generic-item-view')), findsNothing);
      },
    );

    TomItem? answered;
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                answered = await showTomGenericItemView(
                  context,
                  item: _item(),
                  home: _document,
                );
                done = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('All fields'), findsOneWidget);
    await tester.enterText(_input('title'), 'Water the lilies');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('generic-item-save')));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(answered?.headline, 'Water the lilies');

    done = false;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('generic-item-cancel')));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(answered, isNull);
  });

  test('G9a: tomAddPerson adds once, by contact, else by address; from is '
      'replaced', () {
    const ada = TomPersonOffer(
      name: 'Ada',
      address: 'ada@example.org',
      contact: 'contacts.webwork.kdbx#urn:uuid:ada',
    );
    const bob = TomPersonOffer(name: 'Bob', address: 'bob@example.org');
    var assignees = tomAddPerson('assignees', null, ada);
    assignees = tomAddPerson('assignees', assignees, ada);
    assignees = tomAddPerson('assignees', assignees, bob);
    assignees = tomAddPerson('assignees', assignees, bob);
    expect(assignees, [
      {
        'address': 'ada@example.org',
        'name': 'Ada',
        'contact': 'contacts.webwork.kdbx#urn:uuid:ada',
      },
      {'address': 'bob@example.org', 'name': 'Bob'},
    ]);
    var people = tomAddPerson('people', null, ada, role: 'cc');
    people = tomAddPerson('people', people, bob, role: 'from');
    people = tomAddPerson('people', people, ada, role: 'from');
    expect(people, {
      'cc': [ada.itemAddress.toMap()],
      'from': ada.itemAddress.toMap(),
    });
  });

  testWidgets('G9: Add person stores the picked contact in its role', (
    tester,
  ) async {
    const offers = [
      TomPersonOffer(
        name: 'Ada Lovelace',
        address: 'ada@example.org',
        contact: '#urn:uuid:ada',
        detail: 'Analytical Engines',
      ),
      TomPersonOffer(name: 'Bob Builder', address: 'bob@example.org'),
    ];
    final changes = await _pump(tester, offers: offers);
    await tester.tap(find.byKey(const ValueKey('item-add-person-assignees')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('tom-person-picker-search')),
        matching: find.byType(TextField),
      ),
      'engines',
    );
    await tester.pump();
    expect(find.text('Bob Builder'), findsNothing);
    await tester.tap(find.text('Ada Lovelace'));
    await tester.pumpAndSettle();
    expect(changes.last.assignees.single.contact, '#urn:uuid:ada');
    expect(_textField(tester, 'assignees').controller!.text, contains('ada@'));

    await tester.tap(find.byKey(const ValueKey('item-add-people')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('item-add-person-people')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-person-picker-role-cc')));
    await tester.pump();
    await tester.tap(find.text('Bob Builder'));
    await tester.pumpAndSettle();
    expect(changes.last.people?.cc.single.address, 'bob@example.org');
  });

  testWidgets('G9b: without offers, or graded none, there is no Add person', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      find.byKey(const ValueKey('item-add-person-assignees')),
      findsNothing,
    );
    await withAuthGrades(
      {'tom_todo_ui.generic.addPersonButton': TomAuthState.none},
      () async {
        await _pump(
          tester,
          offers: const [TomPersonOffer(name: 'Ada', address: 'a@b')],
        );
        expect(find.text('Add person…'), findsNothing);
      },
    );
  });
}
