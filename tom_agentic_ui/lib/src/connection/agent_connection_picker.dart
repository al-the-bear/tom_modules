// Section references: TomSpecs Editor specification

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../agentic_ui_scope.dart';
import 'agent_connection_controller.dart';

/// The *port · workspace · status* server picker (§6, Q4).
///
/// Lists every live VS Code bridge the [controller] discovered, highlights the
/// bound one, and binds the tapped server (persisting the choice). A header row
/// carries the rescan affordance and reflects scan/error/empty states.
///
/// Its words are `tom_agentic_ui`'s texts (section `connection`), read under
/// the scope the picker is constructed in; its grade is the element
/// `connection.agentConnectionPanel` there: `none` draws nothing, below
/// `full` binding is disabled with the not-permitted text while the servers
/// stay listed. The rescan (`connection.rescanIconButton`, tagged `external`)
/// and the bind button (`connection.bindButton`) have elements of their own.
/// A host whose own grade for the picker is lower (a view the user may only
/// read) says so with [readOnly]: the picker's grade is then at most `read`.
class AgentConnectionPicker extends TomStatelessWidget {
  AgentConnectionPicker({
    super.key,
    required this.controller,
    this.readOnly = false,
    this.readOnlyTooltip,
  });

  final AgentConnectionController controller;

  /// Whether the user may only read the picker: its grade is narrowed to
  /// `read`, so nothing is bound, while the servers stay listed and a rescan
  /// (which only reads) still runs.
  final bool readOnly;

  /// The text of the bind buttons a grade below `full` or [readOnly]
  /// disables. Null: the package's not-permitted text.
  final String? readOnlyTooltip;

  /// The first and last port of the bridge range the scan probes.
  static const int _firstPort = 19900;
  static const int _lastPort = 19909;

  /// The scope the picker reads its texts and grades under.
  final TomScope _scope = tomAgenticUiScopeFor(TomScope.current);

  late final TomTexts _texts = TomTexts(_scope);

  @override
  Widget buildContent(BuildContext context) {
    final panel = _texts.grade('connection.agentConnectionPanel');
    final grade = readOnly ? panel.narrow(TomAuthState.read) : panel;
    if (!grade.isVisible) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _scope.runInScope(() {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(theme),
            const Divider(height: 1),
            Expanded(child: _body(theme, grade)),
          ],
        );
      }),
    );
  }

  Widget _header(ThemeData theme) {
    final bound = controller.bound;
    final boundChoice = controller.boundChoice;
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final Widget subtitle;
    if (bound != null) {
      subtitle = TomText(
        tomId: 'connection.boundText',
        params: {'workspace': bound.workspace, 'port': bound.port},
        style: subtitleStyle,
        overflow: TextOverflow.ellipsis,
      );
    } else if (boundChoice != null) {
      subtitle = TomText(
        tomId: 'connection.boundOfflineText',
        params: {'port': boundChoice.port},
        style: subtitleStyle,
        overflow: TextOverflow.ellipsis,
      );
    } else {
      subtitle = TomText(
        tomId: 'connection.unboundText',
        style: subtitleStyle,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            Icons.cable,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TomText(
                  tomId: 'connection.titleText',
                  style: theme.textTheme.labelLarge,
                ),
                subtitle,
              ],
            ),
          ),
          if (controller.scanning)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TomIconButton(
              tomId: 'connection.rescanIconButton',
              params: const {'first': _firstPort, 'last': _lastPort},
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: controller.scan,
            ),
        ],
      ),
    );
  }

  Widget _body(ThemeData theme, TomAuthState panel) {
    final muted = theme.colorScheme.onSurfaceVariant;
    if (controller.error != null) {
      final color = theme.colorScheme.error;
      return _centered(
        Icons.error_outline,
        TomText(
          tomId: 'connection.scanFailedText',
          params: {'error': '${controller.error}'},
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: color),
        ),
        color,
      );
    }
    if (controller.scanning && controller.servers.isEmpty) {
      return _centered(
        Icons.search,
        TomText(
          tomId: 'connection.scanningText',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        muted,
      );
    }
    if (controller.servers.isEmpty) {
      return _centered(
        Icons.search_off,
        TomText(
          tomId: 'connection.noServerText',
          params: const {'first': _firstPort, 'last': _lastPort},
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        muted,
      );
    }
    final bind = _texts.grade('connection.bindButton').narrow(panel);
    final notPermitted = bind.isInteractive
        ? null
        : readOnlyTooltip ?? _texts.text('common.notPermittedText.label');
    return ListView.separated(
      itemCount: controller.servers.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) => _scope.runInScope(
        () => _ServerTile(
          server: controller.servers[i],
          bind: bind,
          notPermitted: notPermitted,
          onBind: () => controller.bind(controller.servers[i]),
        ),
      ),
    );
  }

  Widget _centered(IconData icon, Widget text, Color color) {
    // Scrollable so the empty/scanning/error states never overflow the short
    // bottom panel (§5) — the picker can be hosted in a region only a few dozen
    // pixels tall.
    return SingleChildScrollView(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 8),
              text,
            ],
          ),
        ),
      ),
    );
  }
}

/// One row in the picker: *port · workspace · status*, bound rows accented.
class _ServerTile extends TomStatelessWidget {
  _ServerTile({
    required this.server,
    required this.bind,
    required this.notPermitted,
    required this.onBind,
  });

  final BridgeServer server;

  /// The bind button's grade (narrowed by the picker's).
  final TomAuthState bind;

  /// The not-permitted text, while binding is not permitted.
  final String? notPermitted;

  final VoidCallback onBind;

  @override
  Widget buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final isBound = server.status == BridgeServerStatus.bound;
    final subtitleStyle = TextStyle(
      fontSize: 11,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final params = {'host': server.host, 'port': server.port};
    return ListTile(
      dense: true,
      selected: isBound,
      leading: Icon(
        isBound ? Icons.check_circle : Icons.dns_outlined,
        size: 18,
        color: isBound
            ? Colors.green.shade400
            : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        server.workspace,
        style: const TextStyle(fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: isBound
          ? TomText(
              tomId: 'connection.boundServerText',
              params: params,
              style: subtitleStyle,
            )
          : TomText(
              tomId: 'connection.availableServerText',
              params: params,
              style: subtitleStyle,
            ),
      trailing: isBound
          ? TomText(
              tomId: 'connection.boundMarkText',
              style: TextStyle(fontSize: 11, color: Colors.green.shade400),
            )
          : tomAgenticLockedTip(
              notPermitted,
              TomTextButton(
                tomId: 'connection.bindButton',
                onPressed: bind.isInteractive ? onBind : null,
              ),
            ),
      onTap: bind.isInteractive ? onBind : null,
    );
  }
}
