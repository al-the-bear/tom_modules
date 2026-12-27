/// webwork 07_woneb10 — the contact view, editor and list, and the `.vcf`
/// import review and export (D41 §3, §4, §7), their texts and grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart';

final _now = DateTime.utc(2026, 12, 27, 10);

const _ada = Contact(
  uid: 'urn:uuid:ada',
  fn: ContactValue('Ada Lovelace'),
  n: ContactValue(ContactName(family: ['Lovelace'], given: ['Ada'])),
  org: ContactValue(ContactOrg('Analytical Engines')),
  email: [
    ContactEntry('ada@example.org', type: ['work'], pref: 1),
    ContactEntry('ada@home.example', type: ['home'], params: {'X-A': 'b'}),
  ],
  tel: [
    ContactEntry('+44 20 7946 0000', type: ['cell']),
  ],
  categories: [
    ContactEntry(['Team', 'Math']),
  ],
  note: ContactValue('Wrote the first program.'),
  extra: [ContactProperty('X-PET', 'Cat')],
);

const _bob = Contact(
  uid: 'urn:uuid:bob',
  fn: ContactValue('Bob Builder'),
  tel: [ContactEntry('555-0100')],
  categories: [
    ContactEntry(['Team']),
  ],
);

Future<void> _pump(WidgetTester tester, Widget Function() build) async {
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: runInScopePath('tom_contacts_ui', build))),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('CU-1: groups with counts, search over names, organisation, email, '
      'phone and note, the export file and its round trip [1227]', () {
    expect(tomContactGroups([_ada, _bob]), {'Math': 1, 'Team': 2});
    for (final q in [
      'lovelace',
      'analytical',
      'home.example',
      '7946',
      'first program',
    ]) {
      expect(tomContactMatches(_ada, q), isTrue, reason: q);
    }
    expect(tomContactMatches(_bob, 'ada'), isFalse);
    expect(tomFilterContacts([_ada, _bob], group: 'Math').map((c) => c.uid), [
      'urn:uuid:ada',
    ]);
    expect(tomFilterContacts([_bob, _ada]).map((c) => c.uid), [
      'urn:uuid:ada',
      'urn:uuid:bob',
    ]);
    expect(tomContactsVcfFileName('Team: core/ops'), 'Team- core-ops.vcf');
    final vcf = tomContactsVcf([_ada, _bob]);
    expect(vcf, contains('VERSION:4.0'));
    final plan = tomPlanVcfImport([_ada], vcf);
    expect(plan.unchanged.map((c) => c.uid), ['urn:uuid:ada']);
    expect(plan.added.map((c) => c.uid), ['urn:uuid:bob']);
  });

  testWidgets('CU-2: the view shows the properties with their types and '
      'preference, unknown ones read-only, and the host\'s actions [1227]', (
    tester,
  ) async {
    final acts = <String>[];
    await _pump(
      tester,
      () => TomContactView(
        contact: _ada,
        onEdit: () => acts.add('edit'),
        onExport: () => acts.add('export'),
        onDelete: () => acts.add('delete'),
      ),
    );
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Analytical Engines'), findsOneWidget);
    expect(find.text('work · preferred'), findsOneWidget);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('cell'), findsOneWidget);
    expect(find.text('Team, Math'), findsOneWidget);
    expect(find.text('X-PET'), findsOneWidget);
    for (final key in ['edit', 'export', 'delete']) {
      await tester.tap(find.byKey(Key('tom-contact-view-$key')));
    }
    expect(acts, ['edit', 'export', 'delete']);
  });

  Future<List<Contact?>> pumpEditor(
    WidgetTester tester,
    Contact? contact,
  ) async {
    final answers = <Contact?>[];
    await _pump(
      tester,
      () => TomContactEditor(contact: contact, now: _now, onDone: answers.add),
    );
    return answers;
  }

  testWidgets('CU-3: a new contact: its UID minted, its name, an email with '
      'its type and preference, a group, REV written [1227]', (tester) async {
    final answers = await pumpEditor(tester, null);
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(const Key('tom-contact-editor-save')),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
      reason: 'nothing names the contact yet',
    );
    await tester.enterText(
      find.byKey(const Key('tom-contact-editor-fn')),
      'Grace Hopper',
    );
    await tester.tap(
      find.byKey(const ValueKey('tom-contact-editor-add-email')),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('tom-contact-editor-email-0-value')),
      'grace@navy.example',
    );
    await tester.enterText(
      find.byKey(const ValueKey('tom-contact-editor-email-0-type')),
      'work, internet',
    );
    await tester.tap(
      find.byKey(const ValueKey('tom-contact-editor-email-0-pref')),
    );
    await tester.enterText(
      find.byKey(const Key('tom-contact-editor-groups')),
      'Navy, Team',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('tom-contact-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-contact-editor-save')));
    final c = answers.single!;
    expect(c.uid, startsWith('urn:uuid:'));
    expect(c.fn?.value, 'Grace Hopper');
    expect(c.email.single.value, 'grace@navy.example');
    expect(c.email.single.type, ['work', 'internet']);
    expect(c.email.single.pref, 1);
    expect(c.groups, ['Navy', 'Team']);
    expect(c.rev?.value, formatContactTimestamp(_now));
  });

  testWidgets('CU-4: editing keeps what it does not show — parameters, '
      'unknown properties, the structured name\'s other parts [1227]', (
    tester,
  ) async {
    final answers = await pumpEditor(tester, _ada);
    expect(find.text('X-PET'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('tom-contact-editor-title')),
      'Countess',
    );
    await tester.tap(
      find.byKey(const ValueKey('tom-contact-editor-tel-0-remove')),
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('tom-contact-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-contact-editor-save')));
    final c = answers.single!;
    expect(c.uid, _ada.uid);
    expect(c.title?.value, 'Countess');
    expect(c.tel, isEmpty);
    expect(c.email[1].params, {'X-A': 'b'});
    expect(c.extra, _ada.extra);
    expect(
      c.categories,
      _ada.categories,
      reason: 'groups unchanged: kept as written',
    );
    expect(c.n?.value.family, ['Lovelace']);
  });

  testWidgets('CU-5: the list counts, filters by group and search, selects '
      'and exports what it shows [1227]', (tester) async {
    String? group;
    final selected = <String>[];
    final exported = <List<String>>[];
    Widget build() => TomContactList(
      contacts: const [_ada, _bob],
      group: group,
      onGroup: (g) => group = g,
      onSelect: (c) => selected.add(c.uid),
      onExport: (shown) => exported.add([for (final c in shown) c.uid]),
      onNew: () {},
      onImport: () {},
    );
    await _pump(tester, build);
    expect(find.text('2 contacts'), findsOneWidget);
    expect(find.text('Math (1)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tom-contact-list-group-Math')));
    expect(group, 'Math');
    await _pump(tester, build);
    expect(find.text('1 contact'), findsOneWidget);
    await tester.tap(find.text('Ada Lovelace'));
    await tester.tap(find.byKey(const Key('tom-contact-list-export')));
    expect(selected, ['urn:uuid:ada']);
    expect(exported, [
      ['urn:uuid:ada'],
    ]);
    await _pump(
      tester,
      () => TomContactList(contacts: const [_ada, _bob], query: 'builder'),
    );
    expect(find.text('Bob Builder'), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsNothing);
  });

  testWidgets('CU-6: the import review counts what is new, updated, '
      'unchanged and not readable, and applies [1227]', (tester) async {
    final changed = _ada.copyWith(title: const ContactValue('Countess'));
    final plan = tomPlanVcfImport(
      [_ada, _bob],
      '${tomContactsVcf([changed, _bob])}BEGIN:VCARD\r\nVERSION:4.0\r\nFN:New One\r\nEND:VCARD\r\n',
    );
    final answers = <bool>[];
    await _pump(
      tester,
      () => TomVcfImportReview(plan: plan, onDone: answers.add),
    );
    expect(find.text('1 new contact'), findsOneWidget);
    expect(find.text('1 contact updated'), findsOneWidget);
    expect(find.text('1 contact unchanged'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-vcf-import-apply')));
    expect(answers, [true]);
  });

  testWidgets('CU-7: graded none, Delete, Import and the import\'s Apply are '
      'not offered [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_contacts_ui.contactCard.deleteIconButton': TomAuthState.none,
        'tom_contacts_ui.contactList.importIconButton': TomAuthState.none,
        'tom_contacts_ui.vcfImport.applyButton': TomAuthState.none,
      },
      () async {
        await _pump(
          tester,
          () => TomContactView(contact: _ada, onEdit: () {}, onDelete: () {}),
        );
        expect(find.byIcon(Icons.delete_outline), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
        await _pump(
          tester,
          () => TomContactList(contacts: const [_ada], onImport: () {}),
        );
        expect(find.byIcon(Icons.file_download_outlined), findsNothing);
        await _pump(
          tester,
          () => TomVcfImportReview(
            plan: tomPlanVcfImport(const [], tomContactsVcf([_bob])),
            onDone: (_) {},
          ),
        );
        expect(find.text('Import'), findsNothing);
      },
    );
  });

  testWidgets('CU-8: graded none, the editor offers no Save and no added '
      'entry [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_contacts_ui.contactForm.saveButton': TomAuthState.none,
        'tom_contacts_ui.contactForm.addEntryButton': TomAuthState.none,
      },
      () async {
        await pumpEditor(tester, _ada);
        expect(find.text('Save'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tom-contact-editor-add-email')),
            matching: find.byType(TextButton),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const Key('tom-contact-editor-cancel')),
          findsOneWidget,
        );
      },
    );
  });
}
