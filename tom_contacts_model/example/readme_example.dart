// The README example, compiled: read a .vcf export, import it into a list
// matched by UID, store the list in its map form, and write it back as
// vCard 4.0.
import 'package:tom_contacts_model/tom_contacts_model.dart';

void main() {
  const exported =
      'BEGIN:VCARD\r\nVERSION:3.0\r\nUID:ada\r\nFN:Ada Lovelace\r\n'
      'EMAIL;type=INTERNET;type=WORK;type=pref:ada@engines.example\r\n'
      'X-ABUID:4B2A:ABPerson\r\nEND:VCARD\r\n';

  final read = VCardCodec().decode(exported);
  final ada = read.contacts.single;
  print(
    '${ada.displayName} <${ada.email.single.value}> '
    'pref ${ada.email.single.pref}',
  );

  final existing = [const Contact(uid: 'ada', fn: ContactValue('Ada'))];
  final plan = ContactsImportPlan(existing, read);
  print('${plan.added.length} new, ${plan.updated.length} updated');

  final body = const ContactsSectionCodec().encode(plan.apply());
  print((body['contacts']! as List).single);

  print(VCardCodec().encode(plan.apply()).replaceAll('\r\n', ' | '));
}
