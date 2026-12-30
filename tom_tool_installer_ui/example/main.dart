// tom_tool_installer_ui: the install help for LibreOffice. tom_tool_installer
// detects what this machine has and which install routes can run here; the
// help says what is missing and why, offers the routes, and asks before any
// of them runs.
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:tom_tool_installer/io.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

void main() => runApp(const MaterialApp(home: InstallPage()));

class InstallPage extends StatefulWidget {
  const InstallPage({super.key});

  @override
  State<InstallPage> createState() => _InstallPageState();
}

class _InstallPageState extends State<InstallPage> {
  final _platform = TomToolPlatform.fromName(Platform.operatingSystem);
  LibreOfficeInstallation? _installation;

  @override
  void initState() {
    super.initState();
    _detect();
  }

  Future<void> _detect() async {
    final found = await TomLibreOfficeDetector().detect();
    if (mounted) setState(() => _installation = found);
  }

  @override
  Widget build(BuildContext context) {
    final installation = _installation;
    if (installation == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Scaffold(
      body: TomLibreOfficeInstallHelp(
        installation: installation,
        platform: _platform,
        // A route whose package manager is missing here is shown, not run;
        // an operating system the installer does not know gets no routes.
        routeAvailability: switch (_platform) {
          final platform? => installRouteAvailability(
            TomLibreOfficeTool.standard.routes(platform),
            platform: platform,
          ),
          null => null,
        },
        onOpenDownloadPage: (url) {
          // Open url in the browser (package url_launcher, say).
        },
        onOpenTerms: (url) {
          // The same, for the terms the confirmation links.
        },
        onCheckAgain: _detect,
      ),
    );
  }
}
