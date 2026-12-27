/// `.vcf` import and export (webwork D41 §4) as widgets over the model's
/// codec: the review an import shows before it applies — what is new,
/// updated, unchanged and not readable — and the file an export writes, a
/// contact, a selection or a group as vCard 4.0 cards.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'contacts_scope.dart';

/// The `.vcf` text of [contacts]: vCard 4.0 cards, every property and
/// parameter they hold.
String tomContactsVcf(Iterable<Contact> contacts) =>
    VCardCodec().encode(contacts);

/// The file name an export suggests: the [name] (a contact's, a group's)
/// made safe for a file system, `.vcf` added.
String tomContactsVcfFileName(String name) {
  final safe = name
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')
      .replaceAll(RegExp(r'\s+'), ' ');
  return '${safe.isEmpty ? 'contacts' : safe}.vcf';
}

/// The import plan of [vcf] (one or many cards) into [existing]: matched by
/// `UID`.
ContactsImportPlan tomPlanVcfImport(List<Contact> existing, String vcf) =>
    ContactsImportPlan(existing, VCardCodec().decode(vcf));

/// Shows the import review of [plan]; answers whether to apply it. A plan
/// that changes nothing offers only Close.
Future<bool> showTomVcfImportReview(
  BuildContext context, {
  required ContactsImportPlan plan,
}) async {
  final uiScope = tomContactsUiScopeFor(TomScope.current);
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => uiScope.runInScope(
      () => TomVcfImportReview(
        plan: plan,
        onDone: (apply) => Navigator.of(context).pop(apply),
      ),
    ),
  );
  return answer ?? false;
}

/// The review of an import.
class TomVcfImportReview extends TomStatelessWidget {
  TomVcfImportReview({super.key, required this.plan, required this.onDone});

  final ContactsImportPlan plan;
  final ValueChanged<bool> onDone;

  @override
  Widget buildContent(BuildContext context) {
    final texts = TomTexts(tomContactsUiScopeFor(TomScope.current));
    final theme = Theme.of(context);
    Widget names(List<String> list, String key) => list.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 6),
            child: Text(
              list.join(', '),
              key: Key('tom-vcf-import-$key'),
              style: theme.textTheme.bodySmall,
            ),
          );
    return TomAlertDialog(
      key: const Key('tom-vcf-import-review'),
      tomId: 'vcfImport.reviewDialog',
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(texts.count('vcfImport.addedMessage', plan.added.length)),
            names([for (final c in plan.added) c.displayName], 'added'),
            Text(texts.count('vcfImport.updatedMessage', plan.updated.length)),
            names([
              for (final u in plan.updated) u.after.displayName,
            ], 'updated'),
            Text(
              texts.count('vcfImport.unchangedMessage', plan.unchanged.length),
            ),
            Text(
              texts.count('vcfImport.problemsMessage', plan.problems.length),
            ),
            names([for (final p in plan.problems) p.detail], 'problems'),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          key: const Key('tom-vcf-import-cancel'),
          tomId: 'vcfImport.cancelButton',
          onPressed: () => onDone(false),
        ),
        if (plan.changesAnything)
          TomFilledButton(
            key: const Key('tom-vcf-import-apply'),
            tomId: 'vcfImport.applyButton',
            onPressed: () => onDone(true),
          ),
      ],
    );
  }
}
