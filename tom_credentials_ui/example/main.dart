// tom_credentials_ui: asking for a document's key and for an access token,
// the same way in every Tom application. The dialogs read their words under
// the scope they are shown from; an application mounts the package's texts
// under `tomCredentialsUiScope` (see the README).
import 'package:material_ui/material_ui.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';

void main() => runApp(const MaterialApp(home: ExamplePage()));

class ExamplePage extends StatelessWidget {
  const ExamplePage({super.key});

  Future<void> _openEncrypted(BuildContext context) async {
    final request = await tomCredentialsUiScope.runInScope(
      () => showTomKeyDialog(
        context,
        locator: '/documents/plans.webwork.kdbx',
        reason: 'The document is encrypted.',
      ),
    );
    if (request == null) return; // cancelled
    // Open the file with request.material; keep it when request.remember.
  }

  Future<void> _addToken(BuildContext context) async {
    final token = await tomCredentialsUiScope.runInScope(
      () => showTomTokenDialog(context, host: 'github.com'),
    );
    if (token == null) return; // cancelled
    // Keep the token in the application's secret store.
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          onPressed: () => _openEncrypted(context),
          child: const Text('Open plans.webwork.kdbx'),
        ),
        TextButton(
          onPressed: () => _addToken(context),
          child: const Text('Add a GitHub token'),
        ),
      ],
    ),
  );
}
